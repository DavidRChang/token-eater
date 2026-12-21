class_name GeminiCliUsage
extends Node
## Gemini CLI（Google 的 coding agent，指令 gemini）用量：PLAN 3.3「Gemini CLI tracker」的資料來源（Phase 4）。
## 2026-12-10：先把讀檔＋測試做好，還沒接進 Accounts／選 AI 的畫面／CoopHen（DESIGN §試玩版：Gemini CLI 等 12/14 之後再做）。
## 接的時候：CoopHen._ready、Main._new_usage 各多一個 service == "gemini" 的分支 new 這個、start(目錄)；訊號跟
## CodexUsage／GrokUsage／AntigravityUsage 一樣（tokens / reply / state_changed / limits_changed），CoopHen 不用管是哪家。
## 只讀 Gemini CLI 自己寫在本機的對話紀錄 <gemini 目錄>/tmp/<專案 hash>/chats/session-*.json：不打任何 Google 端點，
## 不碰 oauth_creds.json、google_accounts.json、settings.json、.env（只開 tmp/*/chats/ 底下 session- 開頭、.json 結尾的檔）。
## <gemini 目錄> = 家目錄底下的 .gemini（Windows 的 USERPROFILE、macOS／Linux 的 HOME）；測試、別的資料夾：start(目錄) 直接給。
## 檔的樣子（Gemini CLI 的 ChatRecordingService）：整個檔一個 JSON，有新訊息就整個重寫（不是往後接）：
##   {sessionId, projectHash, startTime, lastUpdated, messages: [{id, timestamp, type: user / gemini / info / error / warning,
##     content, toolCalls?, thoughts?, model?, tokens?: {input, output, cached, thoughts, tool, total}}]}
##   input = 送進去的 prompt（含 cached 那段快取讀到的），total = Gemini API 的 totalTokenCount（input + output + thoughts + tool）。
## 硬幣 = 每則訊息 tokens 的 total（沒寫 total 就 input + output + thoughts + tool 自己加；cached 已經在 input 裡，不再加）；
## billable = total − cached（沒吃到快取的那段，給統計看，不變硬幣）。
## 一則訊息只算一次：記住每則（sessionId|id）每種數字算到多少，之後同一則變大只補差額、變小不倒扣（非單調保護）；
## 檔被重寫、訊息被拿掉（/clear、壓縮對話、session 從頭來）也不會變負的。好幾個專案、好幾個 session 的檔各算各的再加總；
## 同一個 sessionId 出現在兩個檔（複製、搬家）照 sessionId|id 去重，不重算。
## 開場時已經有的檔、已經有的訊息一律當基準（之前用掉的不變硬幣）；之後才出現的檔裡，比開場早的訊息（resume 帶過來的）也不算。
## 讀到一半的檔（Gemini 正在寫、JSON 不完整）、壞掉的檔：這輪跳過、不記修改時間，下一輪再讀；不會讓別的檔停。
## 在忙／閒著（看每個檔最後一則）：user（等 Gemini 回）、或 gemini 帶 toolCalls（工具跑完還會接著回）→ 在忙；其他 → 閒著。
##   在忙卻 BUSY_STALE_SEC 都沒寫：當作 Gemini 被關掉了。沒有「?」（核准對話框不寫進紀錄）。好幾個 session 任一個在忙就是在忙。
## 額度：Gemini CLI 不把額度 % 寫在本機 → 不發 limits_changed（同用 API key 的 Codex：CoopHen 照吃的枚數變胖）。

signal tokens(n: int)                 # 新用掉的 token（每則訊息 total 的增量）
signal reply                          # 一則回覆落地（有新 token 的那則；在 tokens 前面發）：雞的燈泡／噗
signal state_changed(s: String)       # busy / idle（ClaudeStatus 同名狀態，雞的 set_claude_state 直接吃）
signal limits_changed(short: Dictionary, long: Dictionary, reached: bool)   # 介面同別家；Gemini CLI 沒有本機額度 %，不會發

const POLL_SEC := 0.5
const SCAN_SEC := 3.0            # 列 tmp/*/chats：新開的 session、新的專案
const HOT_SEC := 2.0             # 修改時間只到秒：這麼久內寫過的檔每輪都讀（同一秒內重寫、大小剛好一樣也讀得到）
const BUSY_STALE_SEC := 900.0    # 在忙、可是這麼久都沒寫：當作 Gemini 被關掉了
const NEW_SLACK_SEC := 5.0       # 訊息比開場早這麼一點也算新的（時鐘、寫檔延遲）
const MAX_FILE := 64 << 20       # 比這大的檔不讀（不是正常的對話紀錄）
const FILE_PREFIX := "session-"
const FILE_SUFFIX := ".json"
const KINDS := ["input", "output", "cached", "thoughts", "tool"]   # tokens 裡照原樣加總的幾種（total、billable 另算）

var home := ""
var available := false           # tmp 資料夾在不在
var state := "idle"
var last_active := 0.0           # 最後一次讀到新 token 的 unix 秒（0 = 開場後還沒有）
var totals := {}                 # 開場後累計：input / output / cached / thoughts / tool / total / billable
var last_delta := 0              # 上一次 poll_now 新吃到的 token（total 口徑）
var last_billable_delta := 0     # 同上，billable 口徑
var now_offset := 0.0            # 測試用：時鐘往後撥幾秒（在忙放太久、HOT_SEC）
var _tmp := ""
var _t0 := 0.0                   # 啟動的 unix 秒
var _files := {}                 # path -> {mt, size, primed（成功讀過一次）, fresh（開場後才出現）, sid, busy, bad_mt, bad_size}
var _seen := {}                  # "sessionId|訊息 id" -> {input, output, cached, thoughts, tool, total, billable}：每種算到的最大值
var _poll := 0.0
var _scan := 0.0
var _started := false


## <gemini 目錄>：家目錄底下的 .gemini（同 Gemini CLI 的 ~/.gemini）。
static func default_home() -> String:
	var user := OS.get_environment("USERPROFILE") if OS.get_name() == "Windows" else OS.get_environment("HOME")
	return user.path_join(".gemini") if user != "" else ""


## 這台電腦有沒有用過 Gemini CLI（有 <gemini 目錄>/tmp）：之後設定頁那排、Gemini 那隻要不要開。
static func detected(h := "") -> bool:
	if h == "":
		h = default_home()
	return h != "" and DirAccess.dir_exists_absolute(norm_home(h).path_join("tmp"))


## Windows 的路徑：統一成正斜線、去掉結尾的斜線（同 CodexUsage.norm_home；\\wsl$\… 開頭的兩個斜線留著）。
static func norm_home(p: String) -> String:
	return CodexUsage.norm_home(p)


func start(gemini_home: String) -> void:
	home = norm_home(gemini_home)
	_tmp = home.path_join("tmp")
	_t0 = _now()
	_started = true
	_reset_totals()
	available = DirAccess.dir_exists_absolute(_tmp)
	if not available:
		print("[gemini] 沒有 %s：等 Gemini CLI 第一次寫紀錄" % _tmp)
		return
	for path in _walk():
		_files[path] = _new_file(false)
		_read_file(path, true)   # 開場：已經有的訊息全部當基準，不變硬幣
	state = _aggregate()
	print("[gemini] 看 %s：%d 個 session" % [_tmp, _files.size()])
	if state != "idle":
		state_changed.emit.call_deferred(state)


func _process(delta: float) -> void:
	if not _started:
		return
	_poll += delta
	_scan += delta
	if _poll < POLL_SEC:
		return
	_poll = 0.0
	if not available:
		available = DirAccess.dir_exists_absolute(_tmp)
		if not available:
			return
		_scan = SCAN_SEC   # 資料夾剛出現：馬上掃
	if _scan >= SCAN_SEC:
		_scan = 0.0
		scan_now()
	poll_now()


## 列 tmp/*/chats/session-*.json：新出現的檔登記起來（開場後才出現 = fresh，開場後的訊息從頭算）。測試直接叫。
func scan_now() -> void:
	if not available:
		available = DirAccess.dir_exists_absolute(_tmp)
		if not available:
			return
	for path in _walk():
		if not _files.has(path):
			_files[path] = _new_file(true)
			print("[gemini] 新的 session：%s" % path.get_file())


## 讀變了的檔、算新的 token、更新在忙／閒著（測試直接叫）。
func poll_now() -> void:
	last_delta = 0
	last_billable_delta = 0
	var now := _now()
	for path in _files.keys():
		var f: Dictionary = _files[path]
		var size := _size(path)
		if size < 0:
			_files.erase(path)   # 檔不見了（刪掉、搬走）：算過的訊息還記在 _seen，搬回來也不重算
			continue
		var mt := FileAccess.get_modified_time(path)
		var hot := now - float(mt) <= HOT_SEC
		if not hot and mt == int(f.mt) and size == int(f.size):
			continue   # 沒變
		if not hot and mt == int(f.bad_mt) and size == int(f.bad_size):
			continue   # 上次就讀不懂、之後沒再寫：不每輪重讀
		_read_file(path, false)
	_set_state(_aggregate())


## 好幾個 session 加起來的樣子（給之後的設定頁、除錯看）。
func snapshot() -> Dictionary:
	return {"state": state, "sessions": _files.size(), "last_active": last_active, "totals": totals.duplicate()}


# ---------------------------------------------------------------- 讀檔

func _new_file(fresh: bool) -> Dictionary:
	return {"mt": -1, "size": -1, "primed": false, "fresh": fresh, "sid": "", "busy": false, "bad_mt": -1, "bad_size": -1}


## 讀一個檔、算新的 token。prime = 開場那次：已經有的全部當基準。讀不懂（寫到一半、壞掉）：記下那時的修改時間、大小，這輪跳過。
func _read_file(path: String, prime: bool) -> void:
	var f: Dictionary = _files[path]
	var mt := FileAccess.get_modified_time(path)
	var size := _size(path)
	var o = _parse(path, size)
	if not (o is Dictionary):
		f.bad_mt = mt
		f.bad_size = size
		return
	f.mt = mt
	f.size = size
	f.bad_mt = -1
	f.bad_size = -1
	var sid = o.get("sessionId")
	f.sid = sid if sid is String and sid != "" else path   # 沒有 sessionId：用路徑當 session（去重只在同一個檔裡）
	var msgs = o.get("messages")
	if not (msgs is Array):
		msgs = []
	var counted_before: bool = f.primed
	f.primed = true
	for i in msgs.size():
		var m = msgs[i]
		if not (m is Dictionary):
			continue
		var t = m.get("tokens")
		if not (t is Dictionary):
			continue
		var key := "%s|%s" % [f.sid, _msg_id(m, i)]
		var now_v := token_values(t)
		if not _seen.has(key):
			if prime or not _counts_new(m, counted_before, bool(f.fresh)):
				_seen[key] = now_v   # 基準：開場前的、resume 帶過來的舊訊息
				continue
			_seen[key] = {}
		_add(key, now_v)
	f.busy = _is_busy(msgs)


## 一則還沒看過的訊息算不算：這個檔讀過了 → 算（開場後才寫的）；第一次讀（開場後才出現的檔）→ 訊息時間比開場晚才算，
## 沒寫時間的照「檔是不是開場後才出現」。
func _counts_new(m: Dictionary, file_primed: bool, fresh: bool) -> bool:
	if file_primed:
		return true
	var ts := iso_unix(m.get("timestamp"))
	if ts > 0.0:
		return ts >= _t0 - NEW_SLACK_SEC
	return fresh


## 這則訊息的數字跟上次算到的比：每種只補變大的差額（變小不倒扣），total 的差額 → reply + tokens。
func _add(key: String, v: Dictionary) -> void:
	var prev: Dictionary = _seen[key]
	var grown := {}
	for k in v:
		var d := maxi(int(v[k]) - int(prev.get(k, 0)), 0)
		grown[k] = d
		prev[k] = maxi(int(prev.get(k, 0)), int(v[k]))
	for k in grown:
		totals[k] = int(totals.get(k, 0)) + int(grown[k])
	var eaten := int(grown.get("total", 0))
	last_billable_delta += int(grown.get("billable", 0))
	if eaten <= 0:
		return
	last_delta += eaten
	last_active = _now()
	reply.emit()
	tokens.emit(eaten)


## tokens 那塊 → {input, output, cached, thoughts, tool, total, billable}（缺的、null、字串、負的都當 0）。
## total：有寫就用；沒寫就 input + output + thoughts + tool（cached 已經在 input 裡）。billable = total − cached。
static func token_values(t: Dictionary) -> Dictionary:
	var v := {}
	for k in KINDS:
		v[k] = _num(t.get(k))
	var total := _num(t.get("total"))
	if total <= 0:
		total = int(v.input) + int(v.output) + int(v.thoughts) + int(v.tool)
	v["total"] = total
	v["billable"] = maxi(total - int(v.cached), 0)
	return v


## 最後一則是 user（等 Gemini 回）、或 gemini 帶 toolCalls（工具跑完還會接著回）→ 在忙。
static func _is_busy(msgs: Array) -> bool:
	for i in range(msgs.size() - 1, -1, -1):
		var m = msgs[i]
		if not (m is Dictionary):
			continue
		var kind = m.get("type")
		if not (kind is String):
			return false   # 寫壞的（type 是數字、null）：當這一輪停了（不同型別比 == 不冒險）
		if kind == "user":
			return true
		if kind == "gemini":
			var calls = m.get("toolCalls")
			return calls is Array and not calls.is_empty()
		return false   # info / error / warning（取消、出錯）：這一輪停了
	return false


## 訊息 id：Gemini CLI 一定有 id；沒有就用時間，再沒有用第幾則。
static func _msg_id(m: Dictionary, i: int) -> String:
	var id = m.get("id")
	if id is String and id != "":
		return id
	if id is float or id is int:
		return str(int(id))
	var ts = m.get("timestamp")
	return "@%s" % ts if ts is String and ts != "" else "#%d" % i


## ISO 時間（2026-12-10T10:00:00.123Z）→ unix 秒；讀不懂回 0。
static func iso_unix(s) -> float:
	if not (s is String) or s.length() < 19:
		return 0.0
	var head: String = s.substr(0, 19)
	if head[10] != "T" and head[10] != " ":
		return 0.0
	return float(Time.get_unix_time_from_datetime_string(head))


static func _num(v) -> int:
	if v is float or v is int:
		return maxi(int(v), 0)
	return 0


## 讀整個檔、parse（用 JSON 物件：讀不懂只回 null，不印錯）。太大、空的、不是 JSON 都回 null。
static func _parse(path: String, size: int) -> Variant:
	if size <= 0 or size > MAX_FILE:
		return null
	var text := FileAccess.get_file_as_string(path)
	if text.strip_edges() == "":
		return null
	var j := JSON.new()
	if j.parse(text) != OK:
		return null
	return j.data


func _aggregate() -> String:
	var now := _now()
	for path in _files:
		var f: Dictionary = _files[path]
		if bool(f.busy) and now - float(f.mt) <= BUSY_STALE_SEC:
			return "busy"
	return "idle"


func _set_state(s: String) -> void:
	if s == state:
		return
	state = s
	state_changed.emit(s)


func _reset_totals() -> void:
	totals = {"input": 0, "output": 0, "cached": 0, "thoughts": 0, "tool": 0, "total": 0, "billable": 0}


func _now() -> float:
	return Time.get_unix_time_from_system() + now_offset


# ---------------------------------------------------------------- 找檔

## tmp/<專案 hash>/chats/session-*.json（只看這一層：logs.json、checkpoint-*.json、shell_history 都不碰）。
func _walk() -> Array:
	var out: Array = []
	var top := DirAccess.open(_tmp)
	if top == null:
		return out
	for proj in top.get_directories():
		var chats := _tmp.path_join(proj).path_join("chats")
		var da := DirAccess.open(chats)
		if da == null:
			continue
		for n in da.get_files():
			if n.begins_with(FILE_PREFIX) and n.ends_with(FILE_SUFFIX):
				out.append(chats.path_join(n))
	return out


static func _size(path: String) -> int:
	var fa := FileAccess.open(path, FileAccess.READ)
	if fa == null:
		return -1
	var n := fa.get_length()
	fa.close()
	return n
