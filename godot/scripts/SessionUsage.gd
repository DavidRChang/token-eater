class_name SessionUsage
extends Node
## 實驗（2026-09-21，David：用 B 試試看）：讀 Claude 官方的 session（5 小時）使用 % 與重置時間。
## 來源是 Claude Code `/usage` 背後那支未公開端點：拿 ~/.claude/.credentials.json 的 OAuth access token
## GET api.anthropic.com/api/oauth/usage，回 five_hour.utilization（0–100）與 resets_at（ISO 時間）。
## 未公開 = 隨時可能壞：任何失敗都只發 unavailable，Main 退回原本的計數／肥度行為。
## token 只讀不寫、不 refresh（refresh 會輪替 refresh token，把 Claude Code 自己登出）；過期就等 Claude Code 自己換新，
## 每輪重讀憑證檔。token 不印、不落地。config.json 的 session_usage.enabled 開關，poll_sec 輪詢間隔。
## 沒抓到（憑證還沒好、token 剛好在換、網路沒醒、逾時）不等整整 poll_sec：RETRY_SEC 起逐次加倍重試、封頂 poll_sec，
## 抓到就回正常輪詢——不然啟動第一次失手，底欄會退回引擎計數、倒數卡「讀取中」一分鐘（2026-09-22 David 回報）。
## macOS（2026-11-21 David：要看官方 %、問玩家要權限）：Claude Code 在 Mac 把憑證放鑰匙圈、沒有 .credentials.json →
## 檔案不在就跑 /usr/bin/security 讀「Claude Code-credentials」那筆（內容同檔案的 JSON），授權視窗是 macOS 自己跳的。
## 放 Thread 跑：視窗開著時 security 會一直等，不能卡住遊戲。讀到的 claudeAiOauth 只留記憶體，過期或 401 才重讀——
## 玩家只按「允許」（沒按「永遠允許」）也不會每分鐘問一次；按「拒絕」就這次執行不再問（重開遊戲再問）。
## 多帳號（2026-11-25 David，Accounts.gd）：root = 另一個 Claude 設定資料夾（CLAUDE_CONFIG_DIR 那種），讀那裡的 .credentials.json；
## Mac 上不是預設資料夾的那筆鑰匙圈名字多一段「-<資料夾路徑 sha256 前 8 碼>」（多帳號工具的做法，還沒在 Mac 上對過）。
## 第一次開要快（2026-12-04 上架計畫：10 秒內醒來、零設定）：
##   憑證不能用（沒檔、沒 token、過期、401）不必等退避：每 CRED_CHECK_SEC 秒看一次憑證檔的修改時間（只 stat、不讀內容），
##   玩家剛登入、Claude Code 剛換新 token 那一刻就重抓（真的連網還是守 MIN_GAP_SEC）。
##   連不上（請求根本沒出這台電腦：沒網路、DNS）重試間隔封頂 NET_RETRY_MAX：開機自動啟動時網路晚幾秒才好，不要一等一分鐘。
##   伺服器有回但不是 200（429、5xx）照原本的退避，不多打。每次讀不到發 hint（原因），待機畫面那句提示照它換（WakeHint）。

signal updated(pct: float, resets_at: float)   # pct 0–100；resets_at = unix 秒（沒有回 0）
signal weekly_updated(key: String, pct: float, resets_at: float)   # key = WEEKLY_ALL（seven_day）或 WEEKLY_FABLE（limits[] 的 weekly_scoped、scope.model.display_name = Fable）
signal unavailable(reason: String)
signal plan_known(plan: String)   # 憑證裡的方案（subscriptionType + rateLimitTier，小寫，例如 "max default_claude_max_5x"）；變了才發。免費重置券對方案用（ResetTicket.from_offers）
signal hint(kind: String)   # 這輪讀不到的原因（跟 unavailable 一起發）："no_login" / "expired" / "offline" / "server" / "denied"（見 WakeHint）

const URL := "https://api.anthropic.com/api/oauth/usage"
const WEEKLY_ALL := "all"
const WEEKLY_FABLE := "fable"
const WEEKLY_KEYS := [WEEKLY_ALL, WEEKLY_FABLE]   # 底欄由上到下的順序
const WEEKLY_MODEL := "Fable"   # scope.model.id 是 null，只能比 display_name
const MIN_GAP_SEC := 10.0   # refresh_now 的節流（重置那一刻 Main 會催，不要連打）
const RETRY_SEC := 3.0      # 沒抓到的第一次重試間隔；之後加倍到 poll 為止
const KEYCHAIN_SERVICE := "Claude Code-credentials"
const KEYCHAIN_NOT_FOUND := 44   # security 找不到那筆的離開碼（還沒登入）：照常重試；其他非 0（拒絕、取消）就不再問
const CRED_CHECK_SEC := 1.0      # 憑證不能用時多久看一次憑證檔的修改時間（只 stat；沒變不讀、不連網）
const NET_RETRY_MAX := 10.0      # 連不上（沒網路、DNS：請求沒出這台電腦）時重試間隔的上限
const NO_SEND_RESULTS := [HTTPRequest.RESULT_CANT_RESOLVE, HTTPRequest.RESULT_CANT_CONNECT]   # 這兩種 = 請求沒送到伺服器

var _http: HTTPRequest
var _timer: Timer            # one_shot：每輪結束依成敗重新上發條（_arm）
var _cred_timer: Timer       # 憑證不能用時每 CRED_CHECK_SEC 秒看一次憑證檔變了沒（_check_cred）；讀到 % 就停
var _cred_mtime := -1        # 上次讀憑證檔時它的修改時間（-1 = 那時沒有檔）
var _last_send_msec := -1000000   # 上次真的連 Anthropic 的時刻（憑證檔一變就重抓也守 MIN_GAP_SEC）
var _poll := 60.0
var _retry := RETRY_SEC
var _last_request_msec := -1000000   # 上次「嘗試」的時刻（讀不到 token 也算，refresh_now 才不會每幀重讀憑證檔）
var _keychain_job: Thread            # macOS：正在跑 security（可能在等玩家按授權視窗）
var _keychain_oauth = null           # macOS：上次從鑰匙圈讀到的 claudeAiOauth（只放記憶體）；過期或 401 就丟掉重讀
var _keychain_denied := false        # 玩家拒絕過：這次執行不再跳視窗
var _plan := ""                      # 上次發的 plan_known
var root := ""                       # Claude 設定資料夾；"" = 預設（$CLAUDE_CONFIG_DIR 或 ~/.claude）。多帳號的其他帳號才設（Accounts）


func start(poll: float) -> void:
	_poll = maxf(poll, MIN_GAP_SEC)
	_http = HTTPRequest.new()
	_http.timeout = 15.0
	_http.request_completed.connect(_on_done)
	add_child(_http)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_fetch)
	add_child(_timer)
	_cred_timer = Timer.new()
	_cred_timer.wait_time = CRED_CHECK_SEC
	_cred_timer.timeout.connect(_check_cred)
	add_child(_cred_timer)
	_fetch()


func _arm(sec: float) -> void:
	_timer.start(sec)


## 這輪失敗：發 unavailable（＋原因 hint），短間隔再試（逐次加倍、封頂 poll；連不上封頂 NET_RETRY_MAX）。
## 憑證不能用（no_login / expired）另外每秒看憑證檔：玩家登入、Claude Code 換新 token 就馬上重抓。
func _fail(reason: String, kind := "") -> void:
	unavailable.emit(reason)
	if kind != "":
		hint.emit(kind)
	_arm(_retry)
	_retry = minf(_retry * 2.0, NET_RETRY_MAX if kind == "offline" else _poll)
	if kind == "no_login" or kind == "expired":
		_cred_timer.start()


## 憑證檔的修改時間（-1 = 沒有檔）：只 stat，不開檔。
static func _cred_stamp(path: String) -> int:
	return int(FileAccess.get_modified_time(path)) if FileAccess.file_exists(path) else -1


## 每 CRED_CHECK_SEC 秒（憑證不能用時才跑）：憑證檔出現了或改過了 → 馬上重抓（不等退避）。上次真的連網不到 MIN_GAP_SEC 就下一秒再看。
func _check_cred() -> void:
	if _cred_stamp(_my_cred_path()) == _cred_mtime:
		return
	if Time.get_ticks_msec() - _last_send_msec < int(MIN_GAP_SEC * 1000.0):
		return
	print("[session] 憑證檔改過了（登入了？Claude Code 換新 token？）：馬上重抓")
	_fetch()


## 立刻再問一次（過了重置時間時用）；MIN_GAP_SEC 內問過就不理。
func refresh_now() -> void:
	if _http != null and Time.get_ticks_msec() - _last_request_msec >= int(MIN_GAP_SEC * 1000.0):
		_fetch()


## 這個帳號的憑證檔：多帳號的其他資料夾讀自己的，預設帳號照 credentials_path()。
func _my_cred_path() -> String:
	return root.path_join(".credentials.json") if root != "" else credentials_path()


static func credentials_path() -> String:
	return TokenEngine.claude_projects_dir().get_base_dir().path_join(".credentials.json")


func _fetch() -> void:
	if _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		_arm(RETRY_SEC)   # 上一輪還沒回來（refresh_now 撞上）：等它，別讓計時器就此停掉
		return
	if _keychain_job != null:
		return   # 鑰匙圈還在等玩家按：讀完 _process 會自己接著送／上發條
	_last_request_msec = Time.get_ticks_msec()
	var path := _my_cred_path()
	_cred_timer.stop()   # 這就要重讀了；還是不能用的話 _fail 會再開
	_cred_mtime = _cred_stamp(path)
	if FileAccess.file_exists(path):
		_send(_token_from(PyCompat.read_json(path)))
	elif OS.get_name() == "macOS":
		_fetch_keychain()
	else:
		_fail("找不到憑證檔", "no_login")


func _send(token: String) -> void:
	if token == "":
		return   # _token_from 已 _fail
	_last_send_msec = Time.get_ticks_msec()
	var err := _http.request(URL, [
		"Authorization: Bearer " + token,
		"anthropic-beta: oauth-2025-04-20",
		"User-Agent: claude-code/2.0.0"])
	if err != OK:
		_fail("request 失敗（%d）" % err, "offline")


## 憑證 JSON（檔案或鑰匙圈，格式一樣）-> access token；不能用就 _fail 回 ""。
func _token_from(d) -> String:
	var oauth = d.get("claudeAiOauth") if d is Dictionary else null
	if not (oauth is Dictionary) or str(oauth.get("accessToken", "")) == "":
		_fail("憑證沒有 OAuth token", "no_login")
		return ""
	var sub = oauth.get("subscriptionType")
	var tier = oauth.get("rateLimitTier")
	var plan := ("%s %s" % [sub if sub is String else "", tier if tier is String else ""]).strip_edges().to_lower()
	if plan != _plan:
		_plan = plan
		plan_known.emit(plan)
	if _expired(oauth):
		_fail("token 過期，等 Claude Code 換新", "expired")
		return ""
	return str(oauth["accessToken"])


static func _expired(oauth: Dictionary) -> bool:
	var expires = oauth.get("expiresAt")   # epoch 毫秒
	return (expires is float or expires is int) and float(expires) / 1000.0 <= Time.get_unix_time_from_system()


## macOS：記憶體裡的還能用就直接送；不然開 Thread 跑 security（macOS 可能跳授權視窗）。
func _fetch_keychain() -> void:
	if _keychain_denied:
		_fail("鑰匙圈不給讀（重開遊戲再問一次）", "denied")
		return
	if _keychain_oauth is Dictionary and not _expired(_keychain_oauth):
		_send(_token_from({"claudeAiOauth": _keychain_oauth}))
		return
	_keychain_oauth = null
	_keychain_job = Thread.new()
	_keychain_job.start(_read_keychain.bind(keychain_service(root)))
	set_process(true)


## 鑰匙圈那筆的名字：預設資料夾「Claude Code-credentials」；其他設定資料夾後面多「-」＋路徑 sha256 的前 8 碼。
static func keychain_service(dir: String) -> String:
	if dir == "" or Accounts.same_dir(dir, TokenEngine.claude_dir()):
		return KEYCHAIN_SERVICE
	return "%s-%s" % [KEYCHAIN_SERVICE, dir.sha256_text().substr(0, 8)]


## Thread 裡跑：[離開碼, stdout]。-w 只印密碼本體（就是憑證 JSON）；stderr 不收，免得混進 JSON。
static func _read_keychain(service: String) -> Array:
	var out := []
	var code := OS.execute("/usr/bin/security", ["find-generic-password", "-s", service, "-w"], out, false)
	return [code, String(out[0]) if not out.is_empty() else ""]


## 只有等鑰匙圈時才需要每幀看 Thread；沒事就關掉自己（不用 _ready 關：它可能比 start 晚到，把剛開的又關掉）。
func _process(_delta: float) -> void:
	if _keychain_job == null:
		set_process(false)
		return
	if _keychain_job.is_alive():
		return
	var res: Array = _keychain_job.wait_to_finish()
	_keychain_job = null
	set_process(false)
	var code: int = res[0]
	if code == KEYCHAIN_NOT_FOUND:
		_fail("鑰匙圈裡沒有 Claude Code 的憑證（還沒登入？）", "no_login")
		return
	if code != 0:
		_keychain_denied = true
		_fail("鑰匙圈不給讀（security 離開碼 %d）" % code, "denied")
		return
	var d = JSON.parse_string(String(res[1]).strip_edges())
	_keychain_oauth = d.get("claudeAiOauth") if d is Dictionary else null
	_send(_token_from(d))


func _on_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if code == 401:
		_keychain_oauth = null   # Claude Code 可能已經換新 token：下一輪重讀鑰匙圈
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		var kind := "expired" if code == 401 else ("offline" if result in NO_SEND_RESULTS else "server")
		_fail("HTTP %d（result %d）" % [code, result], kind)
		return
	var d = JSON.parse_string(body.get_string_from_utf8())
	_emit_weekly(d)
	var five = d.get("five_hour") if d is Dictionary else null
	var parsed := _parse(five.get("utilization"), five.get("resets_at")) if five is Dictionary else []
	if parsed.is_empty():
		_fail("回應沒有 five_hour.utilization", "server")
		return
	_retry = RETRY_SEC
	_cred_timer.stop()
	_arm(_poll)
	updated.emit(parsed[0], parsed[1])

## 全模型 weekly = seven_day（格式同 five_hour）；Fable 專屬 = limits[] 裡的 weekly_scoped 那筆。沒有就不發（底欄那格留著上次的值）。
func _emit_weekly(d) -> void:
	if not (d is Dictionary):
		return
	var seven = d.get("seven_day")
	if seven is Dictionary:
		_emit_one(WEEKLY_ALL, seven.get("utilization"), seven.get("resets_at"))
	var limits = d.get("limits")
	if not (limits is Array):
		return
	for l in limits:
		if not (l is Dictionary) or l.get("kind") != "weekly_scoped":
			continue
		var scope = l.get("scope")
		var model = scope.get("model") if scope is Dictionary else null
		if model is Dictionary and model.get("display_name") == WEEKLY_MODEL:
			_emit_one(WEEKLY_FABLE, l.get("percent"), l.get("resets_at"))
			return


func _emit_one(key: String, pct, resets_at) -> void:
	var parsed := _parse(pct, resets_at)
	if not parsed.is_empty():
		weekly_updated.emit(key, parsed[0], parsed[1])


## 一筆額度 -> [pct 0–100, resets_at unix 秒（沒有 = 0）]；pct 不是數字回 []。
static func _parse(pct, resets_at) -> Array:
	if not (pct is float or pct is int):
		return []
	var ts_us := PyCompat.parse_ts_us(resets_at)
	return [float(pct), 0.0 if ts_us < 0 else PyCompat.us_to_float(ts_us)]
