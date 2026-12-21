class_name GameConfig
extends RefCounted
## 讀 repo 根的 config.json、依 mtime 熱重載（DESIGN v1.3）。
## 派生值（每計數 token、消風門檻、權重、切段分界）以內部整數單位（token × 10）只在 reload 時算一次。
## hen.*、counter.deflate_sec 由 AppConfig 讀給前端；這裡只驗證存在且 > 0。
## 讀取失敗沿用舊值；首次載入失敗 valid = false、error 說明原因。

const REQUIRED := ["poll_interval_sec", "rescan_interval_sec", "token_weights", "fatness_levels",
	"egg.interval_min",
	"counter.tokens_per_count", "counter.deflate_counts", "counter.weighted", "counter.deflate_sec",
	"hen.eat_base_sec", "hen.burst_drain_sec",
	"sessions.active_window_sec", "events.rotate_bytes", "events.heartbeat_sec"]
const POSITIVE := ["egg.interval_min", "counter.tokens_per_count", "counter.deflate_counts",
	"hen.eat_base_sec", "hen.burst_drain_sec", "events.heartbeat_sec"]

var path: String
var valid := false
var error := ""
var _mtime := -1

var per_count := 0         # 每格計數的 token（內部單位）
var deflate_counts := 0    # 滿幾格消風
var X := 0                 # 消風門檻 = per_count × deflate_counts（內部單位）
var weighted := false      # 計數用加權 token？
var weights10 := {}        # 欄位 -> 權重 × 10
var interval_sec := 3600.0 # 生蛋間隔
var burst_drain_sec := 5.0
var fatness_levels: Array = []
var boundaries10: Array = []   # 切段分界（肥度分界 + X），升冪
var active_window_sec := 60.0
var poll_interval_sec := 2.0
var rescan_interval_sec := 30.0
var rotate_bytes := 1048576
var heartbeat_sec := 30.0


func _init(p: String) -> void:
	path = p
	reload()


## 檔案 mtime 變了就重讀；成功回 true。失敗沿用舊值。
func reload() -> bool:
	if not FileAccess.file_exists(path):
		if not valid:
			error = "找不到 %s" % path
		return false
	var mtime := FileAccess.get_modified_time(path)
	if mtime == _mtime:
		return false
	_mtime = mtime
	var parsed = _strip_comments(PyCompat.read_json(path))
	var err := _validate(parsed)
	if err != "":
		if valid:
			print("[config] 讀取失敗，沿用舊設定: %s" % err)
		else:
			error = "config.json 無法讀取: %s" % err
		return false
	valid = true
	error = ""
	_derive(parsed)
	return true


## config.json 慣例：任何物件裡的 "//" 鍵是註解，解析後一次剝掉，之後的程式不必認識它。
static func _strip_comments(v):
	if v is Dictionary:
		var out := {}
		for k in v:
			if k != "//":
				out[k] = _strip_comments(v[k])
		return out
	if v is Array:
		return v.map(_strip_comments)
	return v


static func _lookup(d, dotted: String):
	var cur = d
	for k in dotted.split("."):
		if not (cur is Dictionary) or not cur.has(k):
			return null
		cur = cur[k]
	return cur


static func _validate(d) -> String:
	if not (d is Dictionary):
		return "不是 JSON 物件"
	for key in REQUIRED:
		if _lookup(d, key) == null:
			return "缺少 %s" % key
	for key in POSITIVE:
		var v = _lookup(d, key)
		if not (v is float or v is int) or v <= 0:
			return "%s 必須 > 0" % key
	if not (d["token_weights"] is Dictionary) or not (d["fatness_levels"] is Array):
		return "token_weights / fatness_levels 型別錯誤"
	if not (d["counter"]["weighted"] is bool):
		return "counter.weighted 必須是 true / false"
	return ""


func _derive(d: Dictionary) -> void:
	per_count = PyCompat.to10(float(d["counter"]["tokens_per_count"]))
	deflate_counts = int(d["counter"]["deflate_counts"])
	X = per_count * deflate_counts
	weighted = bool(d["counter"]["weighted"])
	weights10 = {}
	for k in d["token_weights"]:
		weights10[k] = PyCompat.to10(float(d["token_weights"][k]))
	interval_sec = float(d["egg"]["interval_min"]) * 60.0
	burst_drain_sec = float(d["hen"]["burst_drain_sec"])
	fatness_levels = d["fatness_levels"]
	# 切段用的分界點：肥度分界 + X，升冪、去重、排除 0
	var marks := {}
	for lv in fatness_levels:
		marks[PyCompat.round_half_even(float(lv["min_ratio"]) * X)] = true
	marks[X] = true
	boundaries10 = []
	for m in marks:
		if m > 0 and m <= X:
			boundaries10.append(m)
	boundaries10.sort()
	active_window_sec = float(d["sessions"]["active_window_sec"])
	poll_interval_sec = float(d["poll_interval_sec"])
	rescan_interval_sec = float(d["rescan_interval_sec"])
	rotate_bytes = int(d["events"]["rotate_bytes"])
	heartbeat_sec = float(d["events"]["heartbeat_sec"])
