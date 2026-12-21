class_name GameState
extends RefCounted
## 遊戲狀態（DESIGN v1.3）：肥度計數週期、蛋計時器、統計。
## *_tokens 在記憶體中為整數（token × 10），存檔時換算回 token。
## 原子寫入：先寫 .tmp，舊檔轉 .bak，再改名。
## 舊版（v1.2 以前）欄位 coins_total / coin_remainder / feed_pending 載入時忽略。

const SCALE := PyCompat.SCALE
const STATS_KEEP_HOURS := 24 * 14   # 統計保留 14 天

var path: String                 # 空字串 = 不落地（--replay）
var cycle_tokens := 0            # 本輪消風週期累積（滿 X 扣 X，跨 session 保留）；計數 = cycle_tokens / per_count
var lifetime_tokens := 0         # 歷史加權總累計
var lifetime_raw_tokens := 0     # 歷史原始 token 總量（不加權，曬圖用）
var counts_total := 0            # 歷史計數總格數
var deflate_total := 0           # 消風次數
var eggs_total := 0
var egg_pending := false         # 窩裡有一顆沒開殼的蛋（寫死最多一顆；JSON 鍵仍叫 eggs_pending，值 0/1）
var egg_timer_sec := 0.0         # 距下一顆蛋的累計在線秒數（跨次啟動累積）
var egg_item := ""               # 窩裡那顆蛋裝的獎品 id（2026-11-18 起生蛋那刻就決定：本機擲骰或 Steam 發的；開殼只是揭曉）
var egg_iid := ""                # 那件在 Steam 收藏庫的 instance id（64 位元，存字串；本機蛋 = 空字串）
var playtime_sec := 0.0          # 累計在線秒數（統計）
var hourly := {}                 # "YYYY-MM-DDTHH" -> tokens10
var hourly_max_sessions := {}    # "YYYY-MM-DDTHH" -> 該小時最大同時活躍數


func _init(p: String = "") -> void:
	path = p


func to_json() -> Dictionary:
	var h := {}
	for k in hourly:
		h[k] = hourly[k] / float(SCALE)
	return {
		"cycle_tokens": cycle_tokens / float(SCALE),
		"lifetime_tokens": lifetime_tokens / float(SCALE),
		"lifetime_raw_tokens": lifetime_raw_tokens,
		"counts_total": counts_total,
		"deflate_total": deflate_total,
		"eggs_total": eggs_total,
		"eggs_pending": int(egg_pending),
		"egg_timer_sec": egg_timer_sec,
		"egg_item": egg_item,
		"egg_iid": egg_iid,
		"playtime_sec": playtime_sec,
		"hourly": h,
		"hourly_max_sessions": hourly_max_sessions,
	}


func _from_json(raw: Dictionary) -> void:
	cycle_tokens = PyCompat.to10(float(raw.get("cycle_tokens", 0)))
	lifetime_tokens = PyCompat.to10(float(raw.get("lifetime_tokens", 0)))
	lifetime_raw_tokens = int(raw.get("lifetime_raw_tokens", 0))
	counts_total = int(raw.get("counts_total", raw.get("coins_total", 0)))
	deflate_total = int(raw.get("deflate_total", 0))
	eggs_total = int(raw.get("eggs_total", 0))
	egg_pending = int(raw.get("eggs_pending", 0)) > 0
	egg_timer_sec = float(raw.get("egg_timer_sec", 0.0))
	egg_item = String(raw.get("egg_item", "")) if egg_pending else ""
	egg_iid = String(raw.get("egg_iid", "")) if egg_pending else ""
	playtime_sec = float(raw.get("playtime_sec", 0.0))
	hourly = {}
	var h = raw.get("hourly", {})
	if h is Dictionary:
		for k in h:
			# 舊 Godot 版曾寫成 "YYYY-MM-DD HH"（空白），統一成 "T"
			hourly[String(k).replace(" ", "T")] = PyCompat.to10(float(h[k]))
	hourly_max_sessions = {}
	var hs = raw.get("hourly_max_sessions", {})
	if hs is Dictionary:
		for k in hs:
			hourly_max_sessions[String(k).replace(" ", "T")] = int(hs[k])


## 讀 state.json，壞了退回 .bak；兩者皆不可讀則從零開始（舊檔保留原地）。
func load() -> void:
	if path.is_empty():
		return
	for p in [path, path + ".bak"]:
		if not FileAccess.file_exists(p):
			continue
		var parsed = SaveSeal.unwrap(PyCompat.read_json(p), p)   # 打包版：封條不對 = 讀不到
		if parsed is Dictionary:
			if p != path:
				print("[state] %s 損毀，已從 %s 還原" % [path.get_file(), p.get_file()])
			_from_json(parsed)
			return
		print("[state] %s 讀取失敗" % p.get_file())
	if FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak"):
		print("[state] [!] 存檔與備份皆無法讀取，從零開始（舊檔保留原地，可手動搶救）")


func save() -> void:
	if path.is_empty():
		return
	PyCompat.write_json_atomic(path, SaveSeal.wrap(to_json()))


## 以紀錄的 timestamp 分桶（本機時區）；session 數記「最大同時活躍」。
func add_hourly(tokens10: int, sessions: int, ts: float) -> void:
	var key := hour_key(ts)
	hourly[key] = hourly.get(key, 0) + tokens10
	hourly_max_sessions[key] = maxi(hourly_max_sessions.get(key, 0), sessions)
	if hourly.size() > STATS_KEEP_HOURS:
		var keys := hourly.keys()
		keys.sort()
		for i in keys.size() - STATS_KEEP_HOURS:
			hourly.erase(keys[i])
			hourly_max_sessions.erase(keys[i])


static func hour_key(ts: float) -> String:
	var bias_sec: int = Time.get_time_zone_from_system().get("bias", 0) * 60
	return Time.get_datetime_string_from_unix_time(int(floor(ts)) + bias_sec, false).substr(0, 13)   # "YYYY-MM-DDTHH"

