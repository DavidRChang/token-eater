class_name AntigravityUsage
extends Node
## Antigravity（Google 的 agent IDE）用量：一個 Antigravity 資料夾一隻雞（2026-12-06 Boss 交接單 2026-12-06-antigravity-tracker.md；
## 羽毛天藍青 = Accounts.FEATHERS.antigravity）。訊號同 GrokUsage／CodexUsage，CoopHen、Main 不用管是哪家。
## 讀 Antigravity 自己寫在本機的對話紀錄；另外只問本機 hub（127.0.0.1）兩個唯讀的 RPC（額度 %、對話清單，見下面）：不打別的端點、不碰登入檔。
## <antigravity 目錄> = $ANTIGRAVITY_HOME，沒有就 ~/.gemini/antigravity（Windows 看 USERPROFILE）。有 brain/ 才算裝了。
## 格式（Boss 2026-12-06 實機看過；我 2026-12-06 對過 David 電腦上 11 份紀錄的欄位名，沒看內容）：
##   brain/<對話 id>/.system_generated/logs/transcript.jsonl：一步一行，step_index 從 0 往上加（只增不減、不重複）。
##     旁邊的 transcript_full.jsonl 是完整版，不看。子代理自己一個對話 id、自己一份（第一行是 SYSTEM_MESSAGE），
##     母對話的 PLANNER_RESPONSE 不含子代理的 token → 每份都算、加起來剛好，不會重算。
##   每行 {step_index, source, type, status, created_at, …}，用到的 type：
##     USER_INPUT（玩家打字）→ 在忙；SYSTEM_MESSAGE（子代理、背景工作叫醒它）→ 在忙；GENERIC（工具的結果，DONE／RUNNING／ERROR）→ 在忙（模型接著回）；
##     PLANNER_RESPONSE（模型一次回覆）：input_tokens（沒快取的輸入）＋ cache_read_tokens（快取的輸入）＋ output_tokens = 這次用掉的 token
##       → 回覆落地（燈泡／噗）＋ 硬幣。有 tool_calls（非空陣列）= 還要跑工具 → 在忙；沒有 tool_calls = 這一輪的最後回覆 → 閒著。
## 在問你（「?」，2026-12-07 Option A，同 Claude Code 只認明確互動，不猜、不誤跳）：
##   - tool_calls 裡有 ask_question、或 write_file／edit_file 的 args.ArtifactMetadata 有 RequestFeedback: true（「Proceed」那種）→ 馬上「?」。
##   - GENERIC 的 status 有 WAIT／PENDING → 馬上「?」。
##   - 一則回覆好幾個工具一起跑：每個工具剛好一行 GENERIC（2026-12-07 數過 David 電腦上 25 份：523 則裡 522 則對得上，另一則接著 SYSTEM_MESSAGE）
##     → 記還有幾個沒結果（pending）；update_focus 先做完那行不把「?」蓋回在忙，最後一個有結果才算。
##   - run_command（含 BypassSandbox）先算在忙；超過 WaitMsBeforeAsync + 2 秒還沒有 GENERIC 才當卡在允許視窗「?」（跑得久或在 Auto 模式下不會誤跳）；最後回覆沒有 tool_calls 一律回閒著。
## 子代理（小夥伴，2026-12-12；subagents(n)，同 ClaudeSource／TokenEngine，Main／CoopHen 接到 Chicks.set_count）：
##   invoke_subagent、swarm 的 add 開出來的子代理自己一個對話 id，紀錄的第一行是 SYSTEM_MESSAGE（玩家開的對話第一行是 USER_INPUT）。
##   2026-12-12 對過 David 電腦上 148 份：母對話的 invoke_subagent／swarm 結果裡寫的 conversationId 141 個，剛好就是第一行 SYSTEM_MESSAGE 的那 141 份，
##   另外 7 份都是 USER_INPUT 開頭 → 只認第一行，不猜「好幾個對話一起忙」（玩家自己開兩個對話不是子代理）。
##   n = 現在沒閒著的子代理對話數（_conv_state 不是 idle：做完最後回覆、BUSY_STALE_SEC 沒動靜都算停了）。
##   swarm 的工人做完一段會叫 swarm_wait（馬上回「Waiting for a message…」，之後不再寫，等 SYSTEM_MESSAGE 叫醒）：
##   最後那則回覆有 swarm_wait、工具結果都回來了 = 在待命，不算（不然做完的工人要等 BUSY_STALE_SEC 才走）。
## run_workflow 開出來的工人（image-generator、research…，2026-12-17 David：一個對話跑 workflow 開 4 個工人，牌子跳「4× FEAST!」）：
##   它們的紀錄第一行是 USER_INPUT（source USER_EXPLICIT），跟玩家自己開的對話一模一樣；母對話的 id 也不寫在紀錄裡。
##   2026-12-17 對過 David 電腦上 703 份（只看欄位、工具名，沒看內容）：第一行 USER_INPUT 的 447 份裡只有 11 份是玩家自己開的，
##   其餘 436 份是 workflow 工人（Antigravity 自己的清單裡 agent_name = image-generator／research／self；parent、nesting_depth 都是空的，不能靠）。
##   認法兩種一起用（任何一種說是就是，認定了不再變回來）：
##   (1) 本機 hub（同額度那個，唯讀）：POST …/GetAllCascadeTrajectories，body {} → {trajectorySummaries: {<對話 id>: {trajectoryMetadata: {…}}}}
##       （實測 25 個對話 42 KB、0.03 秒；只列 hub 現在載入的，在跑的都在）。工人的 trajectoryMetadata 有 agentScript.name、
##       sourceMetadata.tool.conversationId（母對話）、rootConversationId ≠ 自己；玩家開的三個都沒有（rootConversationId = 自己）。
##       只在「有沒閒著、還沒問過的 USER_INPUT 對話」時才問（問到就記在 s.hub，不再問）；只問額度那邊通的那份 hub（_hub_ok），
##       不通就不問。回來的內容（有對話標題）不印、不存。
##       開場後才出現的對話在 hub 回話前先不算 session（最多 META_HOLD_SEC）：大餐牌子一變多就馬上跳，晚半秒認出來就閃一下。
##   (2) 紀錄裡的工具（hub 沒開、問不到時）：PLANNER_RESPONSE 的 tool_calls 有 generate_image／finish（SUB_TOOLS：玩家開的對話沒有這兩個工具，
##       436 份工人裡 435 份至少叫過一個、11 份玩家的都沒有）→ 一看到就 s.sub = 1。只靠這個的話，research 那種工人做完前看不出來（它最後才叫 finish）。
##   finish = 工人交差：那一則之後就算做完（閒著）。不然有些工人 finish 的結果後面不再寫最後回覆，要等 BUSY_STALE_SEC 小夥伴才走。
## 開場時已經有的不算硬幣：每份從檔尾開始，最近動過的看最後一段定狀態、記下看過的最大 step_index。
## 檔案變小（被改寫）：從頭再讀，step_index 看過的不重算。
## 額度 %（2026-12-08 David：要真的 5 小時 % 跟 Weekly，玩家裝好遊戲就有、不用多做什麼；原本 Boss 定的「不探本機 port」David 拍板改掉。
##   之前等的官方 CLI `agy -p /usage` 根本不存在：Antigravity 44.9.1 只帶 bin/agentapi，三個對話指令、沒有額度）。對話紀錄裡沒有 %，所以：
##   Antigravity 開著時，它的本機程式（language_server，它自己叫 hub）在 <antigravity 目錄>/daemon/hub_*.json 寫
##   {pid, httpPort, httpsPort, lsVersion, csrfToken}——Antigravity 自己的視窗、agentapi 都靠這份找它。我們照樣問它一句（唯讀）：
##     POST http://127.0.0.1:<httpPort>/exa.language_server_pb.LanguageServerService/RetrieveUserQuotaSummary，body {}，
##     header X-Codeium-Csrf-Token（Connect 協定的 JSON）
##   → {response: {groups: [{displayName, description, buckets: [{bucketId, displayName, window: "5h"／"weekly", remainingFraction, resetTime}]}]}}
##   （2026-12-08 David 電腦上 Antigravity 44.9.1、lsVersion 2.38.0 實測：「Gemini Models」一組、「Claude and GPT models」一組，各有 5h、weekly；
##   就是 Antigravity 視窗上的「Five Hour Limit Remaining」「Weekly Limit Remaining」）。
##   同一個服務的 ClaimBankedQuotaReset 會用掉玩家存著的重置：絕不叫。只連 127.0.0.1；token 只放 header、不印；回來的內容不印；
##   不碰登入檔、antigravity_state.pbtxt。每個 Antigravity 資料夾有自己的 daemon/ → 每隻雞問到的就是那個登入的 %。
##   兩組挑哪組：跟最近一則回覆的 model 同一家（gemini／claude／gpt 對組的名字、說明）；對不到 → 用得最兇那組（pick_group）。
##   hub 檔常留著死掉的（Antigravity 幾乎每開一次留一份：David 電腦上 3 天 11 份、活的 1 份；pid 也不能信：Godot 在 Windows 看不到
##   別人的 pid、號碼又會被別的程式用掉）→ 上次通的那份先試，再照修改時間新到舊，一輪最多 HUB_MAX_TRIES 份；每 USAGE_POLL_SEC 問一次。
##   Godot 在 Windows 連沒人聽的本機 port 不會馬上被拒、是等到逾時（2026-12-08 實測）：死掉的跟卡住的分不出來、一份要等 HUB_TIMEOUT_SEC
##   → 沒回話的那份記下來，HUB_SKIP_SEC 內（檔案沒變的話）不再試，下一輪往更舊的找（不然活的那份排在 4 份死的後面就永遠問不到）；
##   上次還通的那份第一次沒回先不記（電腦剛醒、hub 一時忙），再不回才記。有回話但看不懂（沒登入、斷網）的不記，下一輪照問。
##   Antigravity 沒開（都不通）：留著上次的（重置時間過了當 0%），下一輪再找。
##   limits_changed(short = 5 小時, long = 每週, reached)，格式同 CodexUsage.limits()。
## 從沒問到過（遊戲開著時 Antigravity 都沒開、舊版沒有這個 RPC）：不發 limits_changed，雞照吃的枚數變胖、
## 滿 counter.deflate_counts 消風（AppConfig.token_cycle，CoopHen／Main 管）。

signal tokens(n: int)                 # 新用掉的 token
signal reply                          # 一則回覆落地（在 tokens 前面發）：雞的燈泡／噗
signal state_changed(s: String)       # busy / waiting / idle（ClaudeStatus 同名狀態）
signal sessions_changed(n: int)       # 同時在忙／在問你的對話有幾個（玩家自己開的；子代理不算；變了才發，2026-12-17 大餐牌子）
signal subagents(n: int)              # 在跑的子代理有幾個（0..Chicks.MAX，變了才發）：一個一隻小夥伴
signal limits_changed(short: Dictionary, long: Dictionary, reached: bool)   # 同 CodexUsage：{pct（用了幾 %，0–100）, resets_at（unix 秒，0 = 不知道）, minutes}；沒有那個額度 = {}

const POLL_SEC := 0.5
const SCAN_SEC := 2.0            # 看 brain/ 的修改時間（變了 = 有新對話，才列）、熱的對話的修改時間
const FULL_SCAN_SEC := 30.0      # 冷的對話（閒著、HOT_SEC 沒動）的修改時間、brain/ 整個重列：這麼久一次
const HOT_SEC := 600.0           # 這麼久內寫過的對話每輪都開來讀（修改時間只到秒）
const WARM_SEC := 21600.0        # 這麼久內寫過的對話每 SCAN_SEC 還是看修改時間（只 stat、在背景）：喝完咖啡回來接著聊，2 秒內就跟上，不用等 FULL_SCAN_SEC
const BUSY_STALE_SEC := 600.0    # 在忙、可是這麼久沒寫任何東西：當作停掉了（取消、關掉 Antigravity）
const WAIT_STALE_SEC := 7200.0   # 在問你、這麼久沒動靜就算了
const MAX_READ := 32 << 20       # 一次最多讀這麼多
const STATE_TAIL := 65536        # 開場：最近動過的對話看最後這麼多定狀態（一行最長約 10 KB）
const TRANSCRIPT := ".system_generated/logs/transcript.jsonl"
const ASK_TOOL := "ask_question"
const CMD_TOOL := "run_command"
const PARK_TOOL := "swarm_wait"      # swarm 工人待命：等別人叫它
const ASYNC_TOOLS := ["schedule"]   # 沒有子對話檔、會在背景等通知再靠 SYSTEM_MESSAGE 叫醒的工具（invoke_subagent／run_workflow 已有子對話在 _convs 裡維持 busy）
const HEAD_MAX := 262144         # 看第一行是不是 SYSTEM_MESSAGE 最多讀這麼多（實測第一行最長 4 KB）
const FINISH_TOOL := "finish"        # workflow 工人交差：做完了
const SUB_TOOLS := ["generate_image", "finish"]   # 只有 workflow／image-generator 工人有的工具：叫過就是子代理
const FEEDBACK_TOOLS := ["write_file", "edit_file"]   # args.ArtifactMetadata.RequestFeedback = true：等你按「Proceed」
const PERM_DEFAULT_WAIT_MS := 10000.0   # run_command 沒寫 WaitMsBeforeAsync 時當這麼久
const PERM_CMD_PAD_SEC := 2.0        # run_command（含 BypassSandbox）超過 WaitMsBeforeAsync + 這麼久還沒回 GENERIC（連 RUNNING 都沒寫）→ 卡在允許視窗

# ---- 額度 %（本機 Antigravity hub）
const USAGE_POLL_SEC := 60.0     # 多久問一次
const EARLY_POLL_SEC := 12.0     # open-source edition (v0.3.1): no % yet -> ask again this soon, for the first EARLY_POLLS rounds
const EARLY_POLLS := 8
const HUB_TIMEOUT_SEC := 5.0     # 一份 hub 這麼久沒回：當不通，試下一份（真的 hub 實測 0.03–0.6 秒就回）
const HUB_MAX_TRIES := 4         # 一輪最多試幾份 hub 檔（死掉的每份要等滿 HUB_TIMEOUT_SEC；不卡畫面、只是慢）
const HUB_SKIP_SEC := 600.0      # 沒回話的 hub 檔這麼久內不再試（檔案變了就馬上再試）
const HUB_RPC := "/exa.language_server_pb.LanguageServerService/RetrieveUserQuotaSummary"
const HUB_MAX_BODY := 262144     # 回覆最多收這麼多（實測 1.5 KB）
const TRAJ_RPC := "/exa.language_server_pb.LanguageServerService/GetAllCascadeTrajectories"   # 唯讀：hub 載入的對話清單（認 workflow 工人）
const TRAJ_MAX_BODY := 8 << 20   # 清單最多收這麼多（實測 25 個對話 42 KB）
const META_MIN_SEC := 1.0        # 兩次問清單至少隔這麼久
const META_FAIL_SEC := 30.0      # 問不到（hub 關了、看不懂）：這麼久後再試
const META_RETRY_SEC := 2.0      # 清單裡還沒有這個對話（剛開）：這麼久後再問；出現超過 META_SETTLE_SEC 的改 META_FAIL_SEC
const META_SETTLE_SEC := 10.0
const META_HOLD_SEC := 3.0       # 開場後才出現的對話，hub 還沒說它是誰之前最多這麼久先不算 session
const FAMILIES := ["gemini", "claude", "gpt"]   # model 名字裡認得的家（挑額度組用）
const SHORT_MIN := 300           # 5 小時那個額度（分鐘；同 CodexUsage 的 window_minutes）
const LONG_MIN := 10080          # 每週那個
const NO_LIMITS := {"short": {}, "long": {}, "reached": false}

var home := ""
var available := false           # brain/ 在不在
var state := "idle"
var hub_timeout := HUB_TIMEOUT_SEC   # 測試縮短（不回話的假 hub 一秒就換下一份）
var _brain := ""
var _convs := {}                 # 對話 id -> {path, off, max_step, state, mt, last, base, pending, wait_kind, model, sub, hub, meta_at, done}
                                 #   sub = 第一行／工具看出來的：-1 還沒看、0 不是子代理、1 是；hub = hub 說的：-1 還沒問到、0 玩家開的、1 子代理／工人
                                 #   meta_at = 什麼時候可以再問 hub；done = 叫過 finish（工具結果回來也不算在忙）
                                 #   base = 開場時太久沒動、沒看檔尾（max_step 不知道）：檔案變小就重新從檔尾開始，不從頭重讀
                                 #   pending = 最後那則回覆的工具還有幾個沒結果；wait_kind = "" / "ask"（明確互動等待中）
                                 #   model = 開場時看到的最後一則回覆的 model（挑額度組用）
var _subs := 0                   # 上次發的子代理數
var _sessions_n := 0             # 上次發的同時開的對話數
var _poll := 0.0
var _scan := 0.0
var _full := 0.0
var _started := false
## 即時的掃描（2026-12-17 perf-lag-fix：David 的 596 個對話每 2 秒在主執行緒 stat 一遍 = 卡 70–90 ms）：
## 每 SCAN_SEC 只看 brain/ 的修改時間跟熱的對話，FULL_SCAN_SEC 才看冷的、整個重列；stat 在 WorkerThreadPool 上跑
## （只拿一份路徑的快照：stat_job），回來在主執行緒讀變了的檔、發訊號（apply_scan）。測試直接叫的 scan_now() 照舊同步、全部看。
var _brain_mt := -1              # brain/ 上次列的時候的修改時間（-1 = 下次一定列）
var _scan_task := -1
var _scan_out := {}              # 背景 stat 的結果（_scan_mutex 保護）
var _scan_mutex := Mutex.new()
var _limits := {}                # 最後一次發的 {short, long, reached}（{} = 還沒有）
var _shown := []                 # 上次發出去的（比對用，_limit_key）
var _usage_wait := 0.0           # 離下次問額度還有幾秒
var _groups: Array = []          # 最後一次問到的額度組（parse_quota_groups）；[] = 還沒問到過
var _model := ""                 # 最近一則回覆的 model（pick_group 挑哪組）
var _http: HTTPRequest
var _queue: Array = []           # 這一輪還要試的 hub 檔
var _asking := ""                # 正在問的 hub 檔（"" = 沒在問：同時只問一份）
var _hub_ok := ""                # 上次問得通的 hub 檔：下一輪先試它
var _skip := {}                  # 沒回話的 hub 檔 -> [當時的修改時間, 不試到什麼時候（unix 秒）]
var _meta_http: HTTPRequest      # 問對話清單用的（跟額度那個分開：一個 HTTPRequest 一次只能問一件事）
var _meta_busy := false
var _meta_next := 0.0            # 這之前不再問清單（unix 秒）
var _said := ""                  # "live"／"none"：「問到了」「問不到」各只印一次（不每分鐘洗版）
var async_start := AppConfig.live_game()   # open-source edition (v0.3.1): start()'s baseline on WorkerThreadPool (tests: synchronous)
var _start_task := -1            # that task (-1 = none / adopted)
var _base: AntigravityUsage      # the detached copy it fills (_collect_start adopts its _convs / _model)
var _early := 0                  # quick quota rounds so far (EARLY_POLLS)


## <antigravity 目錄>：ANTIGRAVITY_HOME，沒有就家目錄底下的 .gemini/antigravity。
static func default_home() -> String:
	var h := OS.get_environment("ANTIGRAVITY_HOME")
	if h != "":
		return h
	var user := OS.get_environment("USERPROFILE") if OS.get_name() == "Windows" else OS.get_environment("HOME")
	return user.path_join(".gemini/antigravity") if user != "" else ""


## 這台電腦有沒有 Antigravity（有 brain/）：設定頁那格、Antigravity 雞要不要開。
static func detected(h := "") -> bool:
	if h == "":
		h = default_home()
	return h != "" and DirAccess.dir_exists_absolute(h.path_join("brain"))


func start(ag_home: String) -> void:
	home = ag_home
	_brain = home.path_join("brain")
	available = detected(home)
	_started = true
	var now := Time.get_unix_time_from_system()
	_brain_mt = _fresh_mt(FileAccess.get_modified_time(_brain), now)   # 先記再列：列的時候才多出來的對話，下一輪看得出 brain/ 變了
	if async_start:   # open-source edition (v0.3.1): hundreds of brain/ folders used to stall the main thread
		_base = AntigravityUsage.new()
		_base._brain = _brain
		_start_task = WorkerThreadPool.add_task(_baseline_into.bind(_base, now), false, "AntigravityUsage.start")
	else:
		_baseline_into(self, now)
		_baseline_done()
	_http = HTTPRequest.new()
	_http.timeout = hub_timeout
	_http.body_size_limit = HUB_MAX_BODY
	_http.request_completed.connect(_on_hub_reply)
	add_child(_http)
	_meta_http = HTTPRequest.new()
	_meta_http.timeout = hub_timeout
	_meta_http.body_size_limit = TRAJ_MAX_BODY
	_meta_http.request_completed.connect(_on_traj_reply)
	add_child(_meta_http)
	usage_poll_now.call_deferred()   # 額度：開場就問一次（訊號接好之後）


## Open-source edition (v0.3.1, David's dogfood: ~10 s freeze when the Antigravity hen spawned): the start-up baseline -
## list brain/, read the tail of every recently-written transcript, find the last model - into u. Tests: on the main
## thread (u = self). The game (async_start): on WorkerThreadPool into a detached copy nothing else touches until
## _collect_start adopts it. _add_conv(..., false, ...) only reads files and emits nothing.
static func _baseline_into(u: AntigravityUsage, now: float) -> void:
	for c in u._walk():
		u._add_conv(String(c.cid), String(c.path), false, now)
	u._model = u._latest_model()
	if u._model == "":
		u._model = u._model_of_newest()


## Baseline in place: emit the state; if the hub answered first, pick the quota group for the model now known.
func _baseline_done() -> void:
	_refresh()
	print("[antigravity] 看 %s：%d 個對話、%s" % [home, _convs.size(), state])
	if not _groups.is_empty():
		_apply_limits(limits_for(_groups, _model))


## Adopt the background baseline once it is done (wait = true: wait for it). true = the baseline is in place.
func _collect_start(wait: bool) -> bool:
	if _start_task < 0:
		return true
	if not wait and not WorkerThreadPool.is_task_completed(_start_task):
		return false
	WorkerThreadPool.wait_for_task_completion(_start_task)
	_start_task = -1
	_convs = _base._convs
	_model = _base._model
	_base.free()
	_base = null
	_baseline_done()
	return true


func _process(delta: float) -> void:
	if not _started:
		return
	_usage_tick(delta)
	if not _collect_start(false):
		return   # baseline still loading in the background: the quota is asked meanwhile
	_collect_scan(false)
	_poll += delta
	_scan += delta
	_full += delta
	if _poll < POLL_SEC:
		return
	_poll = 0.0
	if not available:
		available = detected(home)
		if not available:
			return
	if _scan >= SCAN_SEC and _scan_task < 0:
		_scan = 0.0
		var full := _full >= FULL_SCAN_SEC
		if full:
			_full = 0.0
		_scan_task = WorkerThreadPool.add_task(_bg_scan.bind(live_scan_job(full)), false, "AntigravityUsage.scan")
	poll_now()


func _exit_tree() -> void:
	if _start_task >= 0:   # the start-up baseline too (open-source edition)
		WorkerThreadPool.wait_for_task_completion(_start_task)
		_start_task = -1
	if _base != null:
		_base.free()
		_base = null
	if _scan_task >= 0:   # 背景那輪一定要等完，不留著跑
		WorkerThreadPool.wait_for_task_completion(_scan_task)
		_scan_task = -1


## 這個對話算熱的：沒閒著、HOT_SEC 內寫過／讀到過、或是開場後才出現的（紀錄可能還沒寫出來）。
static func is_hot(s: Dictionary, now: float) -> bool:
	return String(s.state) != "idle" or now - maxf(float(s.mt), float(s.last)) <= HOT_SEC or now - float(s.get("seen", -INF)) <= HOT_SEC


## 背景 stat 要的快照（不可變：背景只讀這份，不碰 _convs）：{brain, brain_mt, full, paths: {cid: [path, mt]}}。
## full = false：只放熱的對話（加上 WARM_SEC 內寫過的）；full = true：全部，而且不管 brain/ 變沒變都重列。
func live_scan_job(full: bool) -> Dictionary:
	var now := Time.get_unix_time_from_system()
	var paths := {}
	for cid in _convs:
		var s: Dictionary = _convs[cid]
		if full or is_hot(s, now) or now - float(s.mt) <= WARM_SEC:
			paths[cid] = [String(s.path), int(s.mt)]
	return {"brain": _brain, "brain_mt": _brain_mt, "full": full, "paths": paths, "now": now}


## 背景執行緒（也可以直接叫：測試、bench）：brain/ 的修改時間變了（或 full）才列對話資料夾；快照裡的每份紀錄看修改時間。
## 回傳 {brain_mt, walked, cids（walked 才有：全部的對話 id）, changed: {cid: 新的修改時間}}。只 stat、不開檔、不碰 _convs。
static func stat_job(job: Dictionary) -> Dictionary:
	var brain := String(job.brain)
	var bmt := FileAccess.get_modified_time(brain)   # 不在了回 0（不印錯）
	var res := {"brain_mt": bmt, "walked": false, "cids": PackedStringArray(), "changed": {}}
	if (bool(job.full) or bmt != int(job.brain_mt)) and DirAccess.dir_exists_absolute(brain):
		res.walked = true
		res.cids = DirAccess.get_directories_at(brain)
	var paths: Dictionary = job.paths
	for cid in paths:
		var mt := FileAccess.get_modified_time(String(paths[cid][0]))   # 紀錄還沒寫出來 = 0，同 _mtime
		if mt != int(paths[cid][1]):
			res.changed[cid] = mt
	return res


func _bg_scan(job: Dictionary) -> void:
	var res := stat_job(job)
	_scan_mutex.lock()
	_scan_out = res
	_scan_mutex.unlock()


## 背景 stat 做完了就收（wait = true：還沒做完就等）。
func _collect_scan(wait: bool) -> void:
	if _scan_task < 0:
		return
	if not wait and not WorkerThreadPool.is_task_completed(_scan_task):
		return
	WorkerThreadPool.wait_for_task_completion(_scan_task)
	_scan_task = -1
	_scan_mutex.lock()
	var res := _scan_out
	_scan_out = {}
	_scan_mutex.unlock()
	apply_scan(res)


## 主執行緒：套用 stat 的結果——新的對話從頭讀、修改時間變了的讀新行、記 brain/ 的修改時間，發訊號（同 scan_now）。
func apply_scan(res: Dictionary) -> void:
	if res.is_empty():
		return
	var now := Time.get_unix_time_from_system()
	if bool(res.walked):
		for cid in res.cids:
			if not _convs.has(cid):
				_add_conv(cid, _brain.path_join(cid).path_join(TRANSCRIPT), true, now)
	var changed: Dictionary = res.changed
	for cid in changed:
		if _convs.has(cid):
			var s: Dictionary = _convs[cid]
			s.mt = int(changed[cid])
			_read_conv(cid)
	_brain_mt = _fresh_mt(int(res.brain_mt), now)
	_refresh()


## 修改時間只到秒：這一秒內才改過的不記（同一秒再多一個對話會看不出來），下次照樣重列。
static func _fresh_mt(mt: int, now: float) -> int:
	return mt if float(mt) < now - 1.0 else -1


## 讀最近動過的對話的新行（測試直接叫）。
func poll_now() -> void:
	_collect_start(true)
	var now := Time.get_unix_time_from_system()
	for cid in _convs:
		var s: Dictionary = _convs[cid]
		if now - float(s.mt) <= HOT_SEC or now - float(s.last) <= HOT_SEC:
			_read_conv(cid)
	_refresh()


## 新開的對話、每份紀錄的修改時間（測試直接叫）。
func scan_now() -> void:
	_collect_start(true)
	for c in _walk():
		if not _convs.has(c.cid):
			_add_conv(String(c.cid), String(c.path), true, Time.get_unix_time_from_system())
	for cid in _convs:
		var s: Dictionary = _convs[cid]
		var mt := _mtime(String(s.path))
		if mt != int(s.mt):
			s.mt = mt
			_read_conv(cid)
	_refresh()


## 讀完一輪：整體狀態、子代理數。
func _refresh(now := -1.0) -> void:
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	_set_state(_aggregate(now))
	var n := subagents_working(now)
	if n != _subs:
		_subs = n
		subagents.emit(n)
	var k := session_count(now)
	if k != _sessions_n:
		_sessions_n = k
		sessions_changed.emit(k)
	_meta_tick(now)


## 同時在忙／在問你的對話有幾個：玩家自己開的才算；子代理／swarm 工人（第一行 SYSTEM_MESSAGE）、workflow 工人（hub 說的、或叫過 SUB_TOOLS）
## 是小夥伴，不算。剛出現、hub 還沒說它是誰的先不算（_held）。
func session_count(now := -1.0) -> int:
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	var n := 0
	for cid in _convs:
		var s: Dictionary = _convs[cid]
		if _conv_state(s, now) != "idle" and String(s.state) != "bg_wait" and not _is_sub(s) and not _held(s, now):
			n += 1
	return n


## 開場後才出現的對話、hub 通著可是還沒說它是誰：最多 META_HOLD_SEC 先不算 session（workflow 工人剛開的那一下不讓大餐牌子閃）。
## hub 不通（_hub_ok 空的）就不等：照紀錄認。
func _held(s: Dictionary, now: float) -> bool:
	return int(s.hub) < 0 and _hub_ok != "" and _meta_http != null and now - float(s.seen) < META_HOLD_SEC


## 現在同時開的對話數（最後一次發的）。
func parallel_sessions() -> int:
	return _sessions_n


## 現在在跑的子代理對話有幾個（0..Chicks.MAX）：第一行是 SYSTEM_MESSAGE、沒閒著、不是在 swarm_wait 待命。now = 測試給的時間。
func subagents_working(now := -1.0) -> int:
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	var n := 0
	for cid in _convs:
		var s: Dictionary = _convs[cid]
		if _conv_state(s, now) == "idle" or (bool(s.park) and int(s.pending) == 0):
			continue
		if _is_sub(s):
			n += 1
	return mini(n, Chicks.MAX)


## 這個對話是不是子代理／workflow 工人：hub 說是（s.hub = 1）、叫過 SUB_TOOLS（_apply_step 記 s.sub = 1）、或第一行是 SYSTEM_MESSAGE。
## 第一行寫好才定案、之後不再讀；還沒寫完先當不是。
func _is_sub(s: Dictionary) -> bool:
	if int(s.hub) == 1:
		return true
	if int(s.sub) < 0:
		var fa := FileAccess.open(String(s.path), FileAccess.READ) if FileAccess.file_exists(String(s.path)) else null
		if fa == null:
			return false
		var buf := fa.get_buffer(mini(fa.get_length(), HEAD_MAX))
		fa.close()
		var end := buf.find(10)
		if end < 0:
			if buf.size() >= HEAD_MAX:
				s.sub = 0   # 第一行超長：不認
			return false
		var d = _parse(buf.slice(0, end).get_string_from_utf8())
		s.sub = 1 if d is Dictionary and String(d.get("type", "")) == "SYSTEM_MESSAGE" else 0
	return int(s.sub) == 1


func _set_state(s: String) -> void:
	if s == state:
		return
	state = s
	state_changed.emit(s)


## 所有對話合起來：有一個在問你就是 waiting，有一個在忙就是 busy。太久沒動靜的不算。
## now = 測試給的時間（-1 = 現在）：不用真的等就測得到 PERM_CMD_PAD_SEC、TEXT_WAIT_STALE_SEC。
func _aggregate(now := -1.0) -> String:
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	var out := "idle"
	for cid in _convs:
		match _conv_state(_convs[cid], now):
			"waiting":
				return "waiting"
			"busy":
				out = "busy"
	return out


## 一個對話現在算什麼：在問你 WAIT_STALE_SEC 沒動靜就算了；在忙 BUSY_STALE_SEC。
static func _conv_state(s: Dictionary, now: float) -> String:
	var st := String(s.state)
	if st == "idle":
		return "idle"
	var age := now - maxf(float(s.mt), float(s.last))
	if st == "waiting":
		return "waiting" if age <= WAIT_STALE_SEC else "idle"
	if String(s.get("wait_kind", "")) == "perm" and int(s.get("pending", 0)) > 0 and age >= float(s.get("wait_delay", PERM_DEFAULT_WAIT_MS / 1000.0 + PERM_CMD_PAD_SEC)):
		return "waiting" if age <= WAIT_STALE_SEC else "idle"
	return "busy" if age <= BUSY_STALE_SEC else "idle"


# ---------------------------------------------------------------- 對話紀錄

## brain/<對話 id>/ 一層資料夾（紀錄還沒寫出來的也列，之後出現了照新的讀）。
func _walk() -> Array:
	var out := []
	if not DirAccess.dir_exists_absolute(_brain):
		return out
	for cid in DirAccess.get_directories_at(_brain):
		out.append({"cid": cid, "path": _brain.path_join(cid).path_join(TRANSCRIPT)})
	return out


static func _mtime(path: String) -> int:
	return FileAccess.get_modified_time(path) if FileAccess.file_exists(path) else 0


## is_new = 開場後才出現的對話：從頭讀（每一步都算）。開場時就有的：從檔尾開始；最近動過的（WAIT_STALE_SEC 內）看最後一段定狀態、記 max_step。
func _add_conv(cid: String, path: String, is_new: bool, now: float) -> void:
	var s := {"path": path, "off": 0, "max_step": -1, "state": "idle", "mt": _mtime(path), "last": 0.0, "base": false,
		"pending": 0, "wait_kind": "", "wait_delay": 0.0, "model": "", "park": false, "bg_running": false, "sub": -1, "hub": -1, "meta_at": 0.0, "done": false,
		"seen": now if is_new else -INF}   # seen = 開場後才出現的時間（is_hot：紀錄還沒寫出來也每輪看）
	_convs[cid] = s
	if is_new:
		_read_conv(cid)
		return
	var fa := FileAccess.open(path, FileAccess.READ) if FileAccess.file_exists(path) else null
	if fa == null:
		return   # 資料夾有了、紀錄還沒寫：之後出現了從頭讀（都是開場後的）
	if now - float(s.mt) <= WAIT_STALE_SEC:
		_baseline(s, fa, now)
	else:
		s.off = fa.get_length()   # 很久沒動：不讀（對話一多，開場不用每份都讀 64 KB）
		s.base = true
	fa.close()


## 從檔尾開始：off = 最後一個換行後面（半行等寫完再讀，照新的算）；看最後 STATE_TAIL 定狀態、記看過的最大 step_index。不發硬幣。
## 這些行什麼時候出現的不知道，當作檔案最後修改的時候（只到秒：取那一秒的尾巴，不超過 now）——開著的允許視窗，
## 最後一筆是同一則回覆的 update_focus 結果（回覆後幾毫秒），所以「已經等你多久」算得準；寧可算短、不亂閃「?」。
func _baseline(s: Dictionary, fa: FileAccess, _now: float) -> void:
	var n := fa.get_length()
	var from := maxi(n - STATE_TAIL - 1, 0)   # 多讀前面一個位元組：看得出第一行是不是完整的
	fa.seek(from)
	var buf := fa.get_buffer(n - from)
	var end := buf.rfind(10)
	s.base = false
	s.max_step = -1
	s.state = "idle"
	s.pending = 0
	s.wait_kind = ""
	s.wait_delay = 0.0
	s.park = false
	s.done = false
	if end < 0:
		s.off = from if from == 0 else n   # 一個換行都沒有：整檔就是寫到一半的第一行（從 0 讀），不然是一行超長的（跳過）
		return
	s.off = from + end + 1
	var start := 0
	if from > 0:
		start = buf.find(10) + 1   # 前面那段是半行
		if start > end:
			return
	for line in buf.slice(start, end).get_string_from_utf8().split("\n", false):
		var d = _parse(line)
		if not (d is Dictionary):
			continue
		_apply_step(s, d)
		if d.get("model") is String and String(d.model) != "":
			s.model = String(d.model)
		var k := _step(d)
		if k > int(s.max_step):
			s.max_step = k


## 讀新的行。檔案變小（被改寫）：從頭再讀，step_index 看過的不重算（開場時沒看檔尾的：重新從檔尾開始）。
func _read_conv(cid: String) -> void:
	var s: Dictionary = _convs[cid]
	if not FileAccess.file_exists(String(s.path)):
		return
	var fa := FileAccess.open(String(s.path), FileAccess.READ)
	if fa == null:
		return
	var n := fa.get_length()
	var now := Time.get_unix_time_from_system()
	if n < int(s.off):
		s.sub = -1   # 被改寫：第一行重看
		if bool(s.base):
			_baseline(s, fa, now)
			fa.close()
			s.last = now
			return
		s.off = 0
	if n == int(s.off):
		fa.close()
		return
	fa.seek(int(s.off))
	var buf := fa.get_buffer(mini(n - int(s.off), MAX_READ))
	fa.close()
	var last := buf.rfind(10)
	if last < 0:
		return   # 半行：等寫完
	s.off = int(s.off) + last + 1
	s.last = now
	for line in buf.slice(0, last + 1).get_string_from_utf8().split("\n", false):
		_line(s, line)


## 一行：先改狀態；新的 PLANNER_RESPONSE（step_index 比看過的大）→ reply 再 tokens。
## 沒有 step_index 的照算（沒辦法去重，格式改了也還有硬幣）。
func _line(s: Dictionary, line: String) -> void:
	var d = _parse(line)
	if not (d is Dictionary):
		return
	_apply_step(s, d)
	var k := _step(d)
	if k >= 0:
		if k <= int(s.max_step):
			return   # 看過了（檔案改寫後重讀）
		s.max_step = k
	if String(d.get("type", "")) != "PLANNER_RESPONSE":
		return
	if d.get("model") is String:
		_set_model(String(d.model))
	var got := planner_tokens(d)
	if got > 0:
		reply.emit()
		tokens.emit(got)


## 一行之後這個對話是什麼狀態（不認得的種類：不變）。只看這一行（沒有 pending）；真的讀紀錄用 _apply_step。
static func next_state(cur: String, d: Dictionary) -> String:
	var s := {"state": cur, "pending": 0, "wait_kind": "", "park": false}
	_apply_step(s, d)
	return String(s.state)


## 一行之後這個對話的 state／pending／wait_kind（不認得的種類：不變）：
##   USER_INPUT／SYSTEM_MESSAGE → 在忙（你回了、子代理叫醒它）。
##   GENERIC：status 有 WAIT／PENDING → 在問你；不然一個工具有結果了（DONE／RUNNING／ERROR…）：還有別的沒結果、而且是在等你 → 照樣等，
##     都有結果了 → 在忙（模型接著回）。
##   PLANNER_RESPONSE 有 tool_calls：記 pending = 幾個；有 ask_question／RequestFeedback → 在問你，其餘在忙。
##     有 SUB_TOOLS（generate_image／finish）→ 這個對話是 workflow 工人（s.sub = 1）；有 finish → 交差了：閒著（done，它的工具結果不再算在忙）。
##   沒有 tool_calls（最後的回覆）：一律閒著（同 Claude Code）。
static func _apply_step(s: Dictionary, d: Dictionary) -> void:
	match String(d.get("type", "")):
		"USER_INPUT", "SYSTEM_MESSAGE":
			s.done = false
			s.park = false
			s.bg_running = false
			s.pending = 0
			s.wait_kind = ""
			s.wait_delay = 0.0
			s.state = "busy"
		"GENERIC":
			if bool(s.get("done", false)):
				s.pending = maxi(int(s.pending) - 1, 0)   # finish 的結果：做完了，不算在忙
				return
			var status := String(d.get("status", "")).to_upper()
			if status.contains("WAIT") or status.contains("PENDING"):
				s.wait_kind = "ask"
				s.wait_delay = 0.0
				s.state = "waiting"
				return
			if status == "RUNNING":
				s.bg_running = true   # 背景指令／工作還在跑：模型接下來若發純文字等通知，不算閒著（不斷連吃）
			s.pending = maxi(int(s.pending) - 1, 0)
			if int(s.pending) > 0 and String(s.wait_kind) == "ask":
				s.state = "waiting"   # update_focus 那種先做完：不把「?」蓋掉
				return
			if int(s.pending) > 0 and String(s.wait_kind) == "perm":
				s.state = "busy"      # update_focus 先做完，run_command 還在等允許：保留 wait_kind / wait_delay
				return
			s.wait_kind = ""
			s.wait_delay = 0.0
			s.state = "busy"
		"PLANNER_RESPONSE":
			var calls = d.get("tool_calls")
			s.park = false
			s.done = false
			if calls is Array and not calls.is_empty():
				s.pending = calls.size()
				for c in calls:
					var cname := String(c.get("name", "")) if c is Dictionary else ""
					if cname == PARK_TOOL:
						s.park = true
					if cname in ASYNC_TOOLS:
						s.bg_running = true
					if cname in SUB_TOOLS:
						s.sub = 1
					if cname == FINISH_TOOL:
						s.done = true
				if bool(s.done):
					s.bg_running = false
					s.wait_kind = ""
					s.wait_delay = 0.0
					s.state = "idle"
					return
				var ask := false
				var perm_delay := -1.0
				for c in calls:
					ask = ask or _is_ask_call(c)
					var cd := _cmd_wait_delay(c)
					if cd > 0.0 and (perm_delay < 0.0 or cd < perm_delay):
						perm_delay = cd
				if ask:
					s.wait_kind = "ask"
					s.wait_delay = 0.0
					s.state = "waiting"
				elif perm_delay > 0.0:
					s.wait_kind = "perm"
					s.wait_delay = perm_delay
					s.state = "busy"
				else:
					s.wait_kind = ""
					s.wait_delay = 0.0
					s.state = "busy"
				return
			s.pending = 0
			s.wait_kind = ""
			s.wait_delay = 0.0
			if bool(s.get("bg_running", false)):
				s.state = "bg_wait"   # 還有背景指令／排程在跑：文字回覆只是暫等通知，維持整體 busy 不斷連吃（不算平行大餐 session）
				return
			s.state = "idle"


## run_command 多久沒收到 GENERIC 就算卡在允許視窗（不是 run_command 回 -1）：
##   所有 run_command（含 BypassSandbox = true）→ WaitMsBeforeAsync 換算秒數（1–10 秒）+ PERM_CMD_PAD_SEC（2 秒）。
##   真的在跑的話到 WaitMsBeforeAsync 一定會做完或進背景、先寫一行 GENERIC；卡在允許視窗的永遠不會進背景。
##   （2026-12-11：BypassSandbox 原本只等 2.5 秒，Auto 模式下跑超過 2.5 秒的網路指令會誤跳「?」。）
static func _cmd_wait_delay(c) -> float:
	if not (c is Dictionary) or String(c.get("name", "")) != CMD_TOOL:
		return -1.0
	var args := _args(c)
	var wms := float(args.get("WaitMsBeforeAsync", PERM_DEFAULT_WAIT_MS))
	return clampf(wms / 1000.0, 1.0, 10.0) + PERM_CMD_PAD_SEC


## 在問你的工具：ask_question；write_file／edit_file 的 args.ArtifactMetadata 有 RequestFeedback: true（dict 或 JSON 字串）。
static func _is_ask_call(c) -> bool:
	if not (c is Dictionary):
		return false
	var name := String(c.get("name", ""))
	if name == ASK_TOOL:
		return true
	return name in FEEDBACK_TOOLS and _requests_feedback(_args(c).get("ArtifactMetadata"))


## 工具的 args（dict；JSON 字串也認得；都不是回 {}）。
static func _args(c: Dictionary) -> Dictionary:
	var a = c.get("args")
	if a is String and a.strip_edges().begins_with("{"):
		a = _parse(a)
	return a if a is Dictionary else {}


static var _re_feedback := RegEx.create_from_string("(?i)\\bRequestFeedback\\b[\"']?\\s*[:=]\\s*[\"']?true\\b")


## ArtifactMetadata 的 RequestFeedback 是不是 true：dict、JSON 字串（transcript.jsonl 的寫法）、或看不懂的字串裡寫著 RequestFeedback: true。
static func _requests_feedback(m) -> bool:
	if m is String:
		var j = _parse(m) if m.strip_edges().begins_with("{") else null
		if not (j is Dictionary):
			return _re_feedback.search(m) != null
		m = j
	return m is Dictionary and _truthy(m.get("RequestFeedback"))


static func _truthy(v) -> bool:
	if v is bool:
		return v
	return v is String and v.strip_edges().to_lower() == "true"


## 一次回覆用掉的 token：沒快取的輸入 + 快取的輸入 + 輸出（同遊戲別家的算法：原始 token，不加權）。
static func planner_tokens(d: Dictionary) -> int:
	return _int(d.get("input_tokens")) + _int(d.get("cache_read_tokens")) + _int(d.get("output_tokens"))


## 一行 JSON；看不懂回 null（不印錯：寫到一半、被改寫切到的行都可能看不懂，跳過就好）。
static func _parse(line: String) -> Variant:
	var j := JSON.new()
	return j.data if j.parse(line) == OK else null


## step_index；沒有回 -1。
static func _step(d: Dictionary) -> int:
	var v = d.get("step_index")
	return int(v) if (v is int or v is float) else -1


static func _int(v) -> int:
	return maxi(int(v), 0) if (v is int or v is float) else 0


# ---------------------------------------------------------------- workflow 工人（本機 hub 的對話清單）

## 有沒閒著、還不知道是誰的 USER_INPUT 對話，而且 hub 通著：問一次清單（_refresh 每輪叫；沒事不問）。
func _meta_tick(now: float) -> void:
	if _meta_http == null or _meta_busy or _hub_ok == "" or now < _meta_next:
		return
	var need := false
	for cid in _convs:
		var s: Dictionary = _convs[cid]
		if int(s.hub) < 0 and int(s.sub) != 1 and now >= float(s.meta_at) and _conv_state(s, now) != "idle":
			need = true
			break
	if not need:
		return
	_meta_next = now + META_MIN_SEC
	var hub := read_hub(_hub_ok)
	if hub.is_empty():
		_meta_next = now + META_FAIL_SEC
		return
	var headers := PackedStringArray(["Content-Type: application/json", "Connect-Protocol-Version: 1", "X-Codeium-Csrf-Token: " + String(hub.token)])
	if _meta_http.request("http://127.0.0.1:%d%s" % [int(hub.port), TRAJ_RPC], headers, HTTPClient.METHOD_POST, "{}") == OK:
		_meta_busy = true
	else:
		_meta_next = now + META_FAIL_SEC


## 清單回來了：裡面有的對話記下是工人還是玩家開的；沒有的（剛開、hub 還沒列）晚點再問。看不懂、不通：META_FAIL_SEC 後再試。內容不印。
func _on_traj_reply(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_meta_busy = false
	var now := Time.get_unix_time_from_system()
	var got := parse_trajectories(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and code == 200 else {}
	if not bool(got.get("ok", false)):
		_meta_next = now + META_FAIL_SEC
		return
	var subs: Dictionary = got.subs
	for cid in _convs:
		var s: Dictionary = _convs[cid]
		if int(s.hub) >= 0:
			continue
		if subs.has(cid):
			s.hub = 1 if bool(subs[cid]) else 0
		else:
			s.meta_at = now + (META_RETRY_SEC if now - float(s.seen) < META_SETTLE_SEC else META_FAIL_SEC)
	_refresh(now)


## GetAllCascadeTrajectories 的回覆 → {ok, subs: {對話 id: 是不是子代理／workflow 工人}}；看不懂（不是 JSON、沒有 trajectorySummaries）→ {ok: false, subs: {}}。
static func parse_trajectories(text: String) -> Dictionary:
	var d = _parse(text)
	if d is Dictionary and d.get("response") is Dictionary:
		d = d.response
	if not (d is Dictionary) or not (d.get("trajectorySummaries") is Dictionary):
		return {"ok": false, "subs": {}}
	var subs := {}
	for cid in d.trajectorySummaries:
		var t = d.trajectorySummaries[cid]
		if t is Dictionary:
			subs[String(cid)] = trajectory_is_sub(String(cid), t)
	return {"ok": true, "subs": subs}


## 清單裡的一個對話是不是別的對話開出來的：trajectoryMetadata 有 agentScript.name（image-generator、research…）、
## sourceMetadata.tool.conversationId（哪個對話的哪個工具開的）、rootConversationId 不是自己；
## 或寫著 agentName／parentConversationId／nestingDepth > 0（Antigravity 自己的清單用的名字，hub 改版放出來也認得）。
static func trajectory_is_sub(cid: String, t: Dictionary) -> bool:
	var m = t.get("trajectoryMetadata")
	if not (m is Dictionary):
		m = {}
	for src in [m, t]:
		if _str(src.get("agentName")) != "" or _str(src.get("parentConversationId")) != "" or _int(src.get("nestingDepth")) > 0:
			return true
	var script = m.get("agentScript")
	if script is Dictionary and _str(script.get("name")) != "":
		return true
	var source = m.get("sourceMetadata")
	if source is Dictionary and source.get("tool") is Dictionary and _str(source.tool.get("conversationId")) != "":
		return true
	var root_id := _str(m.get("rootConversationId"))
	return root_id != "" and root_id != cid


# ---------------------------------------------------------------- 額度 %（本機 Antigravity hub）

## 每幀：時間到就再問一次。
func _usage_tick(delta: float) -> void:
	_usage_wait -= delta
	if _usage_wait <= 0.0:
		usage_poll_now()


## 問一次額度（開場、每 USAGE_POLL_SEC；測試直接叫）：照 hub_files 的順序一份一份試，問到一份就停。上一輪還在問就不再開一輪。
func usage_poll_now() -> void:
	if not _started or _http == null:
		return
	_usage_wait = USAGE_POLL_SEC
	if _groups.is_empty() and _early < EARLY_POLLS:   # open-source edition (v0.3.1): no % yet, ask again soon
		_early += 1
		_usage_wait = EARLY_POLL_SEC
	if _asking != "":
		return
	_queue = hub_files(home, _hub_ok, _skipped())
	_ask_next()


## 額度在不在問（測試用）。
func hub_busy() -> bool:
	return _asking != ""


## 試下一份 hub 檔；都試完了還沒問到 = 這一輪問不到（留著上次的）。
func _ask_next() -> void:
	while not _queue.is_empty():
		var path := String(_queue.pop_front())
		var hub := read_hub(path)
		if hub.is_empty():
			continue
		var headers := PackedStringArray(["Content-Type: application/json", "Connect-Protocol-Version: 1", "X-Codeium-Csrf-Token: " + String(hub.token)])
		if _http.request("http://127.0.0.1:%d%s" % [int(hub.port), HUB_RPC], headers, HTTPClient.METHOD_POST, "{}") == OK:
			_asking = path
			return
	_asking = ""
	_say("none")


## 一份 hub 回話了（或連不上、逾時）：看得懂就換上、這輪結束；看不懂（死掉的 hub、port 換人用了、沒登入）試下一份。內容不印。
func _on_hub_reply(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var path := _asking
	_asking = ""
	var groups := parse_quota_groups(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and code == 200 else []
	if groups.is_empty():
		if path == _hub_ok:
			_hub_ok = ""   # 上次還通：這次先不記，下一輪再不回才記
		elif result != HTTPRequest.RESULT_SUCCESS and FileAccess.file_exists(path):
			_skip[path] = [FileAccess.get_modified_time(path), Time.get_unix_time_from_system() + HUB_SKIP_SEC]
		_ask_next()
		return
	_queue.clear()
	_hub_ok = path
	_say("live")
	_groups = groups
	_apply_limits(limits_for(_groups, _model))


## 現在還不用試的 hub 檔（沒回過話、檔案沒變、還沒過 HUB_SKIP_SEC）；過期的、變了的、不在了的順手拿掉。
func _skipped() -> Array:
	var now := Time.get_unix_time_from_system()
	var out := []
	for p in _skip.keys():
		var d: Array = _skip[p]
		if now >= float(d[1]) or not FileAccess.file_exists(p) or FileAccess.get_modified_time(p) != int(d[0]):
			_skip.erase(p)
		else:
			out.append(p)
	return out


## 「問到了」「問不到」：狀態變了才印一句。
func _say(s: String) -> void:
	if s == _said:
		return
	_said = s
	if s == "live":
		print("[antigravity] 額度：問到本機 Antigravity 的 5 小時、每週 %%（每 %d 秒問一次）" % int(USAGE_POLL_SEC))
	elif _groups.is_empty():
		print("[antigravity] 額度：本機 Antigravity 沒開（或問不到）：雞先照吃的枚數變胖，開了 Antigravity 就換真的 %")
	else:
		print("[antigravity] 額度：本機 Antigravity 問不到了（關掉了？）：留著上次的 %%，每 %d 秒再找" % int(USAGE_POLL_SEC))


## 最近一則回覆換了 model：換了一家（Gemini ↔ Claude／GPT）就換那一組的 %（不用等下一輪問）。
func _set_model(m: String) -> void:
	if m == "" or m == _model:
		return
	var was := model_family(_model)
	_model = m
	if model_family(m) != was and not _groups.is_empty():
		_apply_limits(limits_for(_groups, _model))


## 開場：最近寫過的那個對話的最後一則回覆的 model（"" = 都沒看到）。
func _latest_model() -> String:
	var best := ""
	var at := -1
	for cid in _convs:
		var s: Dictionary = _convs[cid]
		if String(s.model) != "" and int(s.mt) > at:
			at = int(s.mt)
			best = String(s.model)
	return best


## 開場時沒有一個對話最近動過（都沒看檔尾 → 不知道 model）：只為了 model，看最新那份紀錄的最後一段。
## 不然很久沒用的玩家一開遊戲，會被當成「不認得 model」去跟用得最兇那組（可能是他根本沒在用、早就用完的那組）。
func _model_of_newest() -> String:
	var path := ""
	var at := 0
	for cid in _convs:
		var s: Dictionary = _convs[cid]
		if int(s.mt) > at:
			at = int(s.mt)
			path = String(s.path)
	var fa := FileAccess.open(path, FileAccess.READ) if path != "" else null
	if fa == null:
		return ""
	var n := fa.get_length()
	var from := maxi(n - STATE_TAIL, 0)
	fa.seek(from)
	var buf := fa.get_buffer(n - from)
	fa.close()
	var start := buf.find(10) + 1 if from > 0 else 0   # 前面那段是半行
	var out := ""
	for line in buf.slice(start).get_string_from_utf8().split("\n", false):
		var d = _parse(line)
		if d is Dictionary and d.get("model") is String and String(d.model) != "":
			out = String(d.model)
	return out


## <antigravity 目錄>/daemon/hub_*.json，要試的順序：first（上次通的）先，再照修改時間新到舊；skip 裡的不試；最多 HUB_MAX_TRIES 份。
static func hub_files(ag_home: String, first := "", skip: Array = []) -> Array:
	var dir := ag_home.path_join("daemon")
	if ag_home == "" or not DirAccess.dir_exists_absolute(dir):
		return []
	var rows := []
	for f in DirAccess.get_files_at(dir):
		if f.begins_with("hub_") and f.ends_with(".json"):
			var p := dir.path_join(f)
			rows.append([FileAccess.get_modified_time(p), p])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out := []
	if first != "" and FileAccess.file_exists(first) and not skip.has(first):
		out.append(first)
	for r in rows:
		if String(r[1]) != first and not skip.has(String(r[1])):
			out.append(String(r[1]))
	return out.slice(0, HUB_MAX_TRIES)


## 一份 hub 檔 → {port, token}；看不懂、沒有 httpPort／csrfToken、token 有換行（不讓它拼進別的 header）→ {}。
static func read_hub(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d = _parse(FileAccess.get_file_as_string(path))
	if not (d is Dictionary):
		return {}
	var port = d.get("httpPort")
	var tok = d.get("csrfToken")
	if not (port is int or port is float) or int(port) <= 0 or int(port) > 65535:
		return {}
	if not (tok is String) or String(tok).strip_edges() == "" or String(tok).contains("\n") or String(tok).contains("\r"):
		return {}
	return {"port": int(port), "token": String(tok)}


## 額度（同 CodexUsage.limits()）：最後一次發的；重置時間過了的那個當 0%（還沒再問到也知道重置了）。
## 沒問到過 = {short: {}, long: {}, reached: false}。
func limits() -> Dictionary:
	if _limits.is_empty():
		return NO_LIMITS.duplicate(true)
	var now := Time.get_unix_time_from_system()
	var short := _aged(_limits.short, now)
	var long := _aged(_limits.long, now)
	return {"short": short, "long": long, "reached": _reached(short, long)}


static func _aged(w: Dictionary, now: float) -> Dictionary:
	if w.is_empty():
		return {}
	var d := w.duplicate()
	if float(d.resets_at) > 0.0 and now >= float(d.resets_at):
		d.pct = 0.0
		d.resets_at = 0.0
	return d


static func _reached(short: Dictionary, long: Dictionary) -> bool:
	return (not short.is_empty() and float(short.pct) >= 99.95) or (not long.is_empty() and float(long.pct) >= 99.95)


## 換上一組額度；跟上次發出去的不一樣才發 limits_changed（看不懂的不換：一次沒問到不讓雞換回照枚數）。
func _apply_limits(got: Dictionary) -> void:
	if not has_limits(got):
		return
	_limits = got
	var l := limits()
	var key := [_limit_key(l.short), _limit_key(l.long), l.reached]
	if key == _shown:
		return
	_shown = key
	limits_changed.emit(l.short, l.long, l.reached)


## 比對用：% 取到 0.1、重置時間取到分鐘。
static func _limit_key(w: Dictionary) -> Array:
	return [] if w.is_empty() else [snappedf(float(w.pct), 0.1), int(float(w.resets_at) / 60.0), int(w.minutes)]


static func has_limits(l: Dictionary) -> bool:
	return not (l.get("short", {}) as Dictionary).is_empty() or not (l.get("long", {}) as Dictionary).is_empty()


# ---------------------------------------------------------------- 解讀 RetrieveUserQuotaSummary

## hub 的回覆 → 額度組的陣列 [{name, about, short, long}]：name = displayName、about = description＋bucketId（對 model 用），
## short／long 格式同 CodexUsage.limits()：{pct = 用了幾 %（0–100）, resets_at = unix 秒（0 = 不知道）, minutes = 300／10080}。
## 看不懂（不是 JSON、錯誤訊息、沒有 groups、沒有認得的額度）回 []。
## 一格額度：window "5h" → short、"weekly" → long（沒寫 window 看 bucketId 結尾 -5h／-weekly、displayName 的 Five Hour／Weekly）；
## 用了 = (1 − remainingFraction) × 100；沒有 remainingFraction 但有 resetTime = 剩 0（proto3 的 JSON 不寫 0）→ 用完；兩個都沒有：不認。
static func parse_quota_groups(text: String) -> Array:
	var d = _parse(text)
	if d is Dictionary and d.get("response") is Dictionary:
		d = d.response
	if not (d is Dictionary) or not (d.get("groups") is Array):
		return []
	var out := []
	for g in d.groups:
		if not (g is Dictionary) or not (g.get("buckets") is Array):
			continue
		var ids := PackedStringArray()
		var row := {"name": _str(g.get("displayName")), "about": _str(g.get("description")), "short": {}, "long": {}}
		for b in g.buckets:
			if not (b is Dictionary):
				continue
			ids.append(_str(b.get("bucketId")))
			var k := _bucket_window(b)
			if k == "" or not (row[k] as Dictionary).is_empty():
				continue
			row[k] = _bucket_limit(b, SHORT_MIN if k == "short" else LONG_MIN)
		row.about = (String(row.about) + " " + " ".join(ids)).strip_edges()
		if has_limits(row):
			out.append(row)
	return out


static func _bucket_window(b: Dictionary) -> String:
	var w := _str(b.get("window")).to_lower()
	if w != "":
		return "short" if w in ["5h", "five_hour", "5_hour"] else ("long" if w in ["weekly", "week", "7d"] else "")
	var id := _str(b.get("bucketId")).to_lower()
	var name := _str(b.get("displayName")).to_lower()
	if id.ends_with("-5h") or name.contains("five hour") or name.contains("5 hour") or name.contains("5-hour"):
		return "short"
	if id.ends_with("-weekly") or name.contains("weekly"):
		return "long"
	return ""


static func _bucket_limit(b: Dictionary, minutes: int) -> Dictionary:
	var at := 0.0
	var rt := _str(b.get("resetTime"))
	if rt != "" and PyCompat.parse_ts_us(rt) >= 0:
		at = PyCompat.us_to_float(PyCompat.parse_ts_us(rt))
	var f = b.get("remainingFraction")
	var used := 0.0
	if f is int or f is float:
		used = 100.0 * (1.0 - clampf(float(f), 0.0, 1.0))
	elif at > 0.0:
		used = 100.0
	else:
		return {}
	return {"pct": used, "resets_at": at, "minutes": minutes}


static func _str(v) -> String:
	return v if v is String else ""


## model 名字是哪一家（gemini-4-neon-high → gemini；claude-opus-5-5 → claude）；不認得 → ""。
static func model_family(model: String) -> String:
	var m := model.to_lower()
	for f in FAMILIES:
		if m.contains(f):
			return f
	return ""


## 跟 model 同一家的那組（先看組名，再看說明＋bucketId）；不認得的 model、對不到 → 用得最兇的那組（寧可早點看到快滿）。
static func pick_group(groups: Array, model: String) -> Dictionary:
	if groups.is_empty():
		return {}
	var fam := model_family(model)
	if fam != "":
		for key in ["name", "about"]:
			for g in groups:
				if String(g[key]).to_lower().contains(fam):
					return g
	var best: Dictionary = groups[0]
	for g in groups:
		if _most_used(g) > _most_used(best):
			best = g
	return best


static func _most_used(g: Dictionary) -> float:
	var u := -1.0
	for k in ["short", "long"]:
		if not (g[k] as Dictionary).is_empty():
			u = maxf(u, float(g[k].pct))
	return u


## 挑好的那組 → {short, long, reached}（limits_changed 的格式）。
static func limits_for(groups: Array, model: String) -> Dictionary:
	var g := pick_group(groups, model)
	if g.is_empty():
		return NO_LIMITS.duplicate(true)
	var short: Dictionary = g.short
	var long: Dictionary = g.long
	return {"short": short.duplicate(), "long": long.duplicate(), "reached": _reached(short, long)}
