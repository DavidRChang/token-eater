extends SceneTree
## Antigravity 那隻雞（AntigravityUsage、Accounts、沒有 % 的胖瘦）headless 測試：全部在暫存目錄的假 Antigravity 資料夾，
## HOME／USERPROFILE、ANTIGRAVITY_HOME 等都指到假的，不碰玩家的 ~/.gemini/antigravity。
## 格式照 Boss 2026-12-06 交接單（brain/<對話 id>/.system_generated/logs/transcript.jsonl，一步一行）：
##   [1] 每行的狀態、token 加總（靜態）
##   [2] detected、default_home、Accounts.antigravity_dirs／placeholder／list／services（試玩版也有）
##   [3] 開場：之前的不算硬幣、最近在跑的對話定狀態；新的 PLANNER_RESPONSE：reply 再 tokens；整套狀態；step_index 去重；半行
##   [4] 好幾個對話（子代理）一起算：開場後才出現的從頭讀
##   [4b] subagents(n)：子代理對話（第一行 SYSTEM_MESSAGE）在跑才算；做完、swarm_wait 待命、太久沒動靜 → 0；玩家自己開的對話不算；最多 Chicks.MAX
##   [5] 檔案被改寫（變小）：看過的 step 不重算；開場時沒看檔尾的：重新從檔尾開始
##   [6] 在忙太久沒動靜 → 閒著；在問你 2 小時內照舊
##   [7] 沒有 % 的胖瘦：AppConfig.token_cycle、CoopHen 一級一級胖到第 4 級再消風；讀到 % 換 % 管
##   [8] 真的 Main，只用 Antigravity：主視窗那隻跟 Antigravity，硬幣、變胖
## 額度 %（2026-12-08 David：真的 5 小時 %＋Weekly，問本機 Antigravity 的 hub；hub 用假的 FakeHub，HOME 指到暫存，絕不問真的）：
##   [9] parse_quota_groups：真的回覆兩組、剩幾成 → 用了幾 %、沒寫 remainingFraction = 用完、看不懂 → []；pick_group 跟 model 挑組
##   [10] hub_files：daemon/hub_*.json 新到舊、上次通的先、skip 的不試、最多 HUB_MAX_TRIES 份；read_hub 不收壞的（token 有換行也不收）
##   [11] 假 hub：死掉的跳過並記下來、header、沒變不重發、換 model 換組不重問、用完 reached、不回話兩次才記／過期／檔案變了再試、
##        看不懂／403 留著上次的、關掉了、問到一半 free
##   [12] Weekly 細條開關（Codex、Antigravity）：AppConfig 預設與存檔、CoopHen 馬上出來／收起來、別家的開關不管她
##   [13] 真的 Main，只用 Antigravity、有 %：Weekly 那格跟設定頁的開關走（不用重開）、Claude 的免費重置券不插
## 在問你（「?」，2026-12-07 Boss 交接單 2026-12-07-antigravity-waiting-qmark.md）：
##   [14] looks_like_question、哪些工具算在問你／要你允許；ask_question＋update_focus 一起跑、BypassSandbox（字串／bool）滿 WaitMsBeforeAsync + 2 秒才「?」、
##        自動允許的不閃、RequestFeedback（dict／JSON 字串）、GENERIC WAITING_FOR_USER、最後的回覆是問句（15 分鐘後算了）、
##        開場時正卡在允許視窗（檔案 10 秒前寫的）→ 馬上「?」
## workflow 工人（2026-12-17 David：一個對話跑 run_workflow 開 4 個 image-generator，牌子跳「4× FEAST!」）：
##   [15] parse_trajectories／trajectory_is_sub（hub 的對話清單）、SUB_TOOLS（generate_image／finish）、finish = 做完
##   [16] 沒有 hub：4 個 USER_INPUT 開頭的工人叫 generate_image／finish → 0 個 session、4 隻小夥伴，一認出來同一輪就改；
##        2 個玩家自己開的（run_command／read_file）→ 2 個 session；開場時就在跑的工人也認得
##   [17] 假 hub 的清單：research 工人（只叫 read_file）靠 hub 認出來、剛出現先不算 session、玩家開的問一次就不再問、
##        清單裡還沒有的晚點再問、看不懂／hub 關了照紀錄認
##   godot --headless --path godot -s res://tests/test_antigravity.gd
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。

const ENV := ["HOME", "USERPROFILE", "CLAUDE_CONFIG_DIR", "CODEX_HOME", "GROK_HOME", "ANTIGRAVITY_HOME"]
const ShareCard := preload("res://scripts/ShareCard.gd")   # 沒有 class_name（同 test_share_card）

var _fails := 0
var _tmp := ""
var _env := {}
var _tokens: Array = []
var _order: Array = []     # "r"（reply）/ "t"（tokens）的順序
var _states: Array = []


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	_run()


func _run() -> void:
	_tmp = OS.get_user_data_dir().path_join("test_antigravity")
	if DirAccess.dir_exists_absolute(_tmp):
		OS.move_to_trash(_tmp)
	DirAccess.make_dir_recursive_absolute(_tmp)
	for k in ENV:
		_env[k] = OS.get_environment(k)
	var home := _tmp.path_join("home")
	DirAccess.make_dir_recursive_absolute(home)
	OS.set_environment("HOME", home)
	OS.set_environment("USERPROFILE", home)
	OS.set_environment("CLAUDE_CONFIG_DIR", home.path_join(".claude"))
	OS.set_environment("CODEX_HOME", home.path_join(".codex"))
	OS.set_environment("GROK_HOME", home.path_join(".grok"))
	OS.unset_environment("ANTIGRAVITY_HOME")
	var now := Time.get_unix_time_from_system()
	_test_static()
	_test_detect(home)
	await _test_baseline(_tmp.path_join("a"))
	await _test_multi(_tmp.path_join("b"))
	await _test_subagents(_tmp.path_join("s"), now)
	await _test_rewrite(_tmp.path_join("c"))
	await _test_stale(_tmp.path_join("d"), now)
	await _test_fatness()
	await _test_main_only(home)
	_test_parse_quota()
	await _test_hub_files()
	await _test_hub()
	await _test_weekly_toggle()
	await _test_main_weekly(home)
	_test_question_static()
	await _test_waiting(_tmp.path_join("w"))
	_test_workflow_static()
	await _test_workflow_tools(_tmp.path_join("wf"))
	await _test_workflow_hub(_tmp.path_join("wfhub"))
	await _test_bg_running_and_badge(_tmp.path_join("bg"))
	for k in _env:
		if String(_env[k]) == "":
			OS.unset_environment(k)
		else:
			OS.set_environment(k, _env[k])
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


# ---------------------------------------------------------------- helpers

func _mk(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path)


func _put(path: String, text: String) -> void:
	_mk(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _append(path: String, text: String) -> void:
	_mk(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.READ_WRITE) if FileAccess.file_exists(path) else FileAccess.open(path, FileAccess.WRITE)
	f.seek_end()
	f.store_string(text)
	f.close()


static func _log_of(home: String, cid: String) -> String:
	return home.path_join("brain").path_join(cid).path_join(AntigravityUsage.TRANSCRIPT)


## 一行（欄位順序同 Antigravity：step_index 第一個，緊湊 JSON）。
static func _line(step: int, source: String, type: String, extra := {}, status := "DONE") -> String:
	var d := {"step_index": step, "source": source, "type": type, "status": status, "created_at": "2026-12-06T15:31:51Z"}
	d.merge(extra, true)
	return JSON.stringify(d) + "\n"


static func _user(step: int) -> String:
	return _line(step, "USER_EXPLICIT", "USER_INPUT", {"content": "hi"})


static func _sys(step: int) -> String:
	return _line(step, "SYSTEM", "SYSTEM_MESSAGE", {"content": "wake"})


static func _gen(step: int, status := "DONE") -> String:
	return _line(step, "MODEL", "GENERIC", {"content": "tool output"}, status)


## PLANNER_RESPONSE：tools 空 = 最後的回覆（content、沒有 tool_calls）。
static func _plan(step: int, uncached: int, cached: int, out: int, tools := []) -> String:
	var e := {"model": "gemini-4-neon-high", "input_tokens": uncached, "cache_read_tokens": cached, "output_tokens": out}
	if tools.is_empty():
		e["content"] = "done"
	else:
		e["tool_calls"] = tools.map(func(n): return {"name": n, "args": {"x": 1}})
	return _line(step, "MODEL", "PLANNER_RESPONSE", e)


## PLANNER_RESPONSE 帶指定的 tool_calls（[_call(...)]）。
static func _plan_calls(step: int, calls: Array) -> String:
	return _line(step, "MODEL", "PLANNER_RESPONSE", {"input_tokens": 100, "cache_read_tokens": 0, "output_tokens": 10, "tool_calls": calls})


## 最後的回覆（沒有 tool_calls）、內容 content。
static func _final(step: int, content: String) -> String:
	return _line(step, "MODEL", "PLANNER_RESPONSE", {"input_tokens": 100, "cache_read_tokens": 0, "output_tokens": 10, "content": content})


static func _call(name: String, args: Variant = {}) -> Dictionary:   # args：dict，或測試 JSON 字串
	return {"name": name, "args": args}


func _watch(u: AntigravityUsage) -> void:
	_tokens.clear()
	_order.clear()
	_states.clear()
	u.tokens.connect(func(n: int) -> void:
		_tokens.append(n)
		_order.append("t"))
	u.reply.connect(func() -> void: _order.append("r"))
	u.state_changed.connect(func(s: String) -> void: _states.append(s))


func _new_usage(home: String) -> AntigravityUsage:
	var u := AntigravityUsage.new()
	_watch(u)
	root.add_child(u)
	u.start(home)
	return u


static func _sum(a: Array) -> int:
	var s := 0
	for x in a:
		s += int(x)
	return s


# ---------------------------------------------------------------- [1]

func _test_static() -> void:
	print("[1] line → state, tokens")
	var p := func(s: String) -> Dictionary: return JSON.parse_string(s)
	_check(AntigravityUsage.next_state("idle", p.call(_user(0))) == "busy", "USER_INPUT → 在忙")
	_check(AntigravityUsage.next_state("idle", p.call(_sys(0))) == "busy", "SYSTEM_MESSAGE → 在忙")
	_check(AntigravityUsage.next_state("idle", p.call(_gen(4, "RUNNING"))) == "busy", "GENERIC（RUNNING／DONE／ERROR）→ 在忙")
	_check(AntigravityUsage.next_state("idle", p.call(_plan(3, 1, 1, 1, ["run_command"]))) == "busy", "有 tool_calls → 在忙")
	_check(AntigravityUsage.next_state("busy", p.call(_plan(3, 1, 1, 1, ["read_file", "ask_question"]))) == "waiting", "tool_calls 裡有 ask_question → 在問你")
	_check(AntigravityUsage.next_state("busy", p.call(_plan(12, 1, 1, 1))) == "idle", "沒有 tool_calls（最後的回覆）→ 閒著")
	_check(AntigravityUsage.next_state("busy", {"type": "PLANNER_RESPONSE", "tool_calls": []}) == "idle", "tool_calls 是空的 → 閒著")
	_check(AntigravityUsage.next_state("waiting", {"type": "SOMETHING_NEW"}) == "waiting", "不認得的種類：不變")
	_check(AntigravityUsage.planner_tokens(p.call(_plan(3, 2411, 12636, 151, ["run_command"]))) == 15198, "token = input + cache_read + output（2411 + 12636 + 151）")
	_check(AntigravityUsage.planner_tokens({"input_tokens": 5}) == 5, "少欄位當 0")


# ---------------------------------------------------------------- [2]

func _test_detect(home: String) -> void:
	print("[2] detected, default_home, Accounts")
	var def := home.path_join(".gemini/antigravity")
	_check(AntigravityUsage.default_home() == def, "沒有 ANTIGRAVITY_HOME：家目錄的 .gemini/antigravity（%s）" % AntigravityUsage.default_home())
	OS.set_environment("ANTIGRAVITY_HOME", home.path_join("custom_ag"))
	_check(AntigravityUsage.default_home() == home.path_join("custom_ag"), "ANTIGRAVITY_HOME 優先")
	OS.unset_environment("ANTIGRAVITY_HOME")
	_check(not AntigravityUsage.detected(def), "沒有資料夾：沒有 Antigravity")
	_mk(def)
	_check(not AntigravityUsage.detected(def), "資料夾在、沒有 brain/：還不算")
	_mk(def.path_join("brain"))
	_check(AntigravityUsage.detected(def) and AntigravityUsage.detected(), "有 brain/：有 Antigravity（不給路徑 = 看預設的）")
	var gem := home.path_join(".gemini")
	for n in ["antigravity-work", "antigravity_2", "antigravity3"]:
		_mk(gem.path_join(n).path_join("brain"))
	_mk(gem.path_join("antigravity-empty"))           # 沒有 brain/
	_mk(gem.path_join("antigravityx/brain"))          # 名字不對
	_mk(home.path_join(".antigravity-work/brain"))    # 不在 .gemini 裡面
	var names := Array(Accounts.antigravity_dirs(def, home)).map(func(d): return String(d).get_file())
	_check(names == ["antigravity", "antigravity-work", "antigravity3", "antigravity_2"], "預設在前、.gemini 底下 antigravity-*／_*／<數字> 有 brain/ 的才算（%s）" % str(names))
	names = Array(Accounts.antigravity_dirs(gem.path_join("antigravity-work"), home, true)).map(func(d): return String(d).get_file())
	_check(names == ["antigravity-work"], "--antigravity-dir：只看那個資料夾、不掃 .gemini（%s）" % str(names))
	var cfg := AppConfig.new()
	_check(Accounts.default_dir(cfg, "antigravity") == def and cfg.antigravity_home() == def, "預設資料夾 = ~/.gemini/antigravity")
	cfg.antigravity_dir = home.path_join("fake_ag")
	_check(Accounts.default_dir(cfg, "antigravity") == home.path_join("fake_ag"), "--antigravity-dir 蓋過預設的")
	cfg.antigravity_dir = ""
	_check(Accounts.placeholder(cfg, "antigravity", 0).dir == def, "佔位的第一隻看預設資料夾")
	var p2 := Accounts.placeholder(cfg, "antigravity", 1)
	_check(String(p2.dir).replace("\\", "/").ends_with(".gemini/antigravity2") and p2.label == "Antigravity", "佔位的第二隻看 ~/.gemini/antigravity2（%s）" % p2.dir)
	_check(String(Accounts.placeholder(cfg, "codex", 1).dir).ends_with(".codex2"), "別家的佔位照舊（.codex2）")
	var got := Accounts.list(cfg, home, home.path_join(".claude"), home.path_join(".codex"), home.path_join(".grok"), def)
	var labels := got.map(func(a): return String(a.label))
	_check(labels == ["Claude", "Antigravity A", "Antigravity B", "Antigravity C", "Antigravity D"], "list：Antigravity 排最後、四個帶字母（%s）" % str(labels))
	_check(Accounts.feather("antigravity", 0).to_html(false) == "38bdf8" and Accounts.feather("antigravity", 1).to_html(false) == "2dd4bf", "羽毛：天藍（A）、青綠（B）")
	_check(Accounts.SOON.is_empty() and "antigravity" in Accounts.SERVICES and Accounts.NAMES.antigravity == "Antigravity", "不再是「快來了」")
	_check(AgentPicker.NAMES.has("antigravity") and ShareCard.AGENTS.has("antigravity"), "選擇畫面、分享卡都有 Antigravity")
	AppConfig._demo_arg = false
	_check(Accounts.services() == ["claude", "codex", "grok", "antigravity"], "正式版四家")
	AppConfig._demo_arg = true
	_check(Accounts.services() == ["claude", "codex", "antigravity"], "試玩版：沒有 Grok，Antigravity 有")
	labels = Accounts.list(cfg, home, home.path_join(".claude"), home.path_join(".codex"), home.path_join(".grok"), def).map(func(a): return String(a.service))
	_check(labels.count("antigravity") == 4, "試玩版也找 Antigravity 帳號")
	AppConfig._demo_arg = null


# ---------------------------------------------------------------- [3]

func _test_baseline(home: String) -> void:
	print("[3] start baseline, coins, states, dedup, half lines")
	var a := _log_of(home, "conv-a")
	var b := _log_of(home, "conv-b")
	_put(a, _user(0) + _plan(1, 50000, 400000, 2000, ["run_command"]))   # 開場時在跑工具
	_put(b, _user(0) + _plan(1, 3000, 9000, 300))                         # 開場時已經回完
	var u := _new_usage(home)
	await process_frame
	_check(_tokens.is_empty() and _order.is_empty(), "開場前的回覆不變硬幣、不噗")
	_check(u.state == "busy" and _states == ["busy"], "開場時有一個對話在跑工具：在忙（%s）" % u.state)
	_check(int(u._convs["conv-a"].max_step) == 1 and int(u._convs["conv-b"].max_step) == 1, "記下看過的最大 step_index")
	_check(u.limits() == {"short": {}, "long": {}, "reached": false}, "limits()：沒有額度")

	_append(a, _gen(2) + _plan(3, 2411, 12636, 151, ["run_command"]))
	u.poll_now()
	_check(_tokens == [15198], "新的 PLANNER_RESPONSE → 硬幣 = 2411 + 12636 + 151（%s）" % str(_tokens))
	_check(_order == ["r", "t"], "先 reply 再 tokens（%s）" % str(_order))
	_check(u.state == "busy", "有 tool_calls：在忙")
	_append(a, _gen(4) + _plan(5, 100, 1000, 10, ["ask_question"]))
	u.poll_now()
	_check(u.state == "waiting", "ask_question：在問你（「?」）")
	_check(_tokens.size() == 2 and int(_tokens[1]) == 1110, "問你的那則也算硬幣")
	_append(a, _user(6))
	u.poll_now()
	_check(u.state == "busy", "你回答了（USER_INPUT）：在忙")
	_append(a, _plan(7, 1000, 2000, 300))
	u.poll_now()
	_check(u.state == "idle", "最後的回覆（沒有 tool_calls）：兩個對話都閒著")
	_append(a, _sys(8))
	u.poll_now()
	_check(u.state == "busy", "SYSTEM_MESSAGE（子代理做完叫醒它）：在忙")
	_append(a, _gen(9, "ERROR"))
	u.poll_now()
	_check(u.state == "busy", "GENERIC ERROR：還在忙（模型接著回）")
	_append(a, _plan(10, 500, 500, 0))
	u.poll_now()
	_check(u.state == "idle" and _states.slice(-2) == ["busy", "idle"], "又回完：閒著（%s）" % str(_states))
	var n := _tokens.size()
	_append(a, _plan(3, 2411, 12636, 151, ["run_command"]))   # 同一個 step 又出現一次
	u.poll_now()
	_check(_tokens.size() == n, "看過的 step_index 不重算")
	var half := _plan(11, 7000, 0, 0)
	_append(a, half.substr(0, 30))
	u.poll_now()
	_check(_tokens.size() == n, "半行：先不算")
	_append(a, half.substr(30))
	u.poll_now()
	_check(_tokens.size() == n + 1 and int(_tokens[-1]) == 7000, "補完那行才算")
	_append(a, _plan(12, 0, 0, 0))
	u.poll_now()
	_check(_tokens.size() == n + 1 and _order.count("r") == n + 1, "0 token 的回覆：不噗、不給硬幣")
	_append(a, "not json at all\n" + _plan(13, 10, 0, 0))
	u.poll_now()
	_check(int(_tokens[-1]) == 10, "看不懂的行跳過，下一行照算")
	u.free()


# ---------------------------------------------------------------- [4]

func _test_multi(home: String) -> void:
	print("[4] several conversations (subagents) count together")
	_mk(home.path_join("brain"))
	var u := _new_usage(home)
	await process_frame
	_check(u.available and u._convs.is_empty() and u.state == "idle", "brain/ 是空的：閒著")
	_mk(home.path_join("brain/conv-new"))   # 資料夾先出現、紀錄還沒寫
	u.scan_now()
	_check(u._convs.has("conv-new") and _tokens.is_empty(), "還沒有紀錄的對話也記著")
	_put(_log_of(home, "conv-new"), _user(0) + _plan(1, 1000, 20000, 500, ["invoke_subagent"]))
	u.scan_now()
	u.poll_now()
	_check(_tokens == [21500] and u.state == "busy", "開場後才寫的紀錄：從頭讀（%s）" % str(_tokens))
	_put(_log_of(home, "conv-sub"), _sys(0) + _plan(1, 5000, 5000, 0, ["read_file"]) + _gen(2))
	u.scan_now()
	_check(_tokens == [21500, 10000], "子代理自己一份：一起算（%s）" % str(_tokens))
	_append(_log_of(home, "conv-sub"), _plan(3, 2000, 0, 0))
	u.poll_now()
	_check(u.state == "busy", "子代理回完、母對話還在等它：在忙")
	_append(_log_of(home, "conv-new"), _sys(2) + _plan(3, 1000, 1000, 1000))
	u.poll_now()
	_check(u.state == "idle", "母對話也回完：閒著")
	_check(_sum(_tokens) == 21500 + 10000 + 2000 + 3000, "兩份加起來，沒有重算（%d）" % _sum(_tokens))
	u.free()


# ---------------------------------------------------------------- [4b]

func _test_subagents(home: String, now: float) -> void:
	print("[4b] subagents(n): orbiting babies for Antigravity")
	var st := {"state": "idle", "pending": 0, "wait_kind": "", "wait_delay": 0.0, "park": false}
	AntigravityUsage._apply_step(st, {"type": "PLANNER_RESPONSE", "tool_calls": [{"name": "post_message"}, {"name": "swarm_wait"}]})
	_check(st.park and st.pending == 2, "swarm_wait：記待命，結果還沒回來")
	AntigravityUsage._apply_step(st, {"type": "GENERIC", "status": "DONE"})
	AntigravityUsage._apply_step(st, {"type": "GENERIC", "status": "DONE"})
	_check(st.park and st.pending == 0 and st.state == "busy", "結果都回來了：待命中")
	AntigravityUsage._apply_step(st, {"type": "SYSTEM_MESSAGE"})
	_check(not st.park and st.state == "busy", "被叫醒：不待命了")
	# 開場時就在跑的：一個母對話、一個在跑的子代理、一個早就做完的子代理
	_put(_log_of(home, "main"), _user(0) + _plan(1, 1, 1, 1, ["invoke_subagent"]) + _gen(2))
	_put(_log_of(home, "sub-old"), _sys(0) + _plan(1, 1, 1, 1))
	_put(_log_of(home, "sub-a"), _sys(0) + _plan(1, 1, 1, 1, ["read_file"]))
	var u := AntigravityUsage.new()
	_watch(u)
	var subs: Array = []
	u.subagents.connect(func(n: int) -> void: subs.append(n))
	root.add_child(u)
	u.start(home)
	await process_frame
	_check(u.has_signal("subagents") and subs == [1] and u.subagents_working() == 1, "開場：一個子代理在跑 → 1（%s）" % str(subs))
	# 玩家自己再開一個對話一起忙：不是子代理
	_put(_log_of(home, "main2"), _user(0) + _plan(1, 1, 1, 1, ["run_command"]))
	u.scan_now()
	_check(subs == [1], "玩家自己開的第二個對話在忙：不算（%s）" % str(subs))
	# 再開兩個子代理（開場後才出現）
	_put(_log_of(home, "sub-b"), _sys(0))
	_put(_log_of(home, "sub-c"), _sys(0) + _plan(1, 1, 1, 1, ["write_file"]) + _gen(2))
	u.scan_now()
	_check(subs == [1, 3], "又開兩個子代理 → 3（%s）" % str(subs))
	u.poll_now()
	_check(subs == [1, 3], "沒變不重發")
	# 一個做完（最後回覆）
	_append(_log_of(home, "sub-a"), _gen(2) + _plan(3, 1, 1, 1))
	u.poll_now()
	_check(subs == [1, 3, 2], "一個做完 → 2（%s）" % str(subs))
	# swarm 工人：回報後 swarm_wait 待命 → 不算；被叫醒再算
	_append(_log_of(home, "sub-b"), _plan(1, 1, 1, 1, ["post_message", "swarm_wait"]))
	u.poll_now()
	_check(subs == [1, 3, 2], "swarm_wait 結果還沒回：還在跑")
	_append(_log_of(home, "sub-b"), _gen(2) + _gen(3))
	u.poll_now()
	_check(subs == [1, 3, 2, 1], "swarm_wait 待命 → 1（%s）" % str(subs))
	_append(_log_of(home, "sub-b"), _sys(4))
	u.poll_now()
	_check(subs == [1, 3, 2, 1, 2], "被叫醒 → 2（%s）" % str(subs))
	# 太久沒動靜：當作停了
	for cid in ["sub-b", "sub-c"]:
		var c: Dictionary = u._convs[cid]
		c.mt = now - AntigravityUsage.BUSY_STALE_SEC - 60.0
		c.last = c.mt
	u._refresh()
	_check(subs == [1, 3, 2, 1, 2, 0] and u.state == "busy", "子代理超過 %d 秒沒寫 → 0，母對話照舊在忙（%s）" % [int(AntigravityUsage.BUSY_STALE_SEC), str(subs)])
	# 一次很多個：最多 Chicks.MAX
	for i in Chicks.MAX + 2:
		_put(_log_of(home, "swarm-%d" % i), _sys(0) + _plan(1, 1, 1, 1, ["read_file"]))
	u.scan_now()
	_check(subs.back() == Chicks.MAX, "%d 個一起跑：最多 %d（%s）" % [Chicks.MAX + 2, Chicks.MAX, str(subs)])
	for i in Chicks.MAX + 2:
		_append(_log_of(home, "swarm-%d" % i), _gen(2) + _plan(3, 1, 1, 1))
	_append(_log_of(home, "main"), _sys(3) + _plan(4, 1, 1, 1))
	_append(_log_of(home, "main2"), _gen(2) + _plan(3, 1, 1, 1))
	_append(_log_of(home, "sub-b"), _plan(5, 1, 1, 1))   # scan_now 看到真的修改時間，這兩個又算在跑：也做完
	_append(_log_of(home, "sub-c"), _plan(3, 1, 1, 1))
	u.poll_now()
	_check(subs.back() == 0 and u.state == "idle", "全部做完 → 0、閒著（%s）" % str(subs))
	u.free()
	# 側邊視窗：CoopHen 把 subagents 接到小夥伴
	var chome := _tmp.path_join("s_coop")
	_put(_log_of(chome, "main"), _user(0) + _plan(1, 1, 1, 1, ["invoke_subagent"]))
	var coop := CoopHen.new()
	coop.setup(AppConfig.load_default(), {"id": "antigravity|subs", "service": "antigravity", "dir": chome, "letter": "A", "order": 0, "label": "Antigravity"})
	root.add_child(coop)
	for i in 3:
		await process_frame
	var cu: AntigravityUsage = coop.usage
	_check(coop._chicks._want == 0, "側邊視窗：沒有子代理、沒有小夥伴")
	_put(_log_of(chome, "kid-1"), _sys(0) + _plan(1, 1, 1, 1, ["read_file"]))
	_put(_log_of(chome, "kid-2"), _sys(0) + _plan(1, 1, 1, 1, ["read_file"]))
	cu.scan_now()
	_check(coop._chicks._want == 2, "側邊視窗：兩個子代理 → 兩隻小夥伴（%d）" % coop._chicks._want)
	var came: bool = await _until(func(): return coop._chicks.count() == 2, 3.0)
	_check(came, "小夥伴跑進來了（%d）" % coop._chicks.count())
	_append(_log_of(chome, "kid-1"), _gen(2) + _plan(3, 1, 1, 1))
	_append(_log_of(chome, "kid-2"), _gen(2) + _plan(3, 1, 1, 1))
	cu.poll_now()
	_check(coop._chicks._want == 0, "子代理做完 → 小夥伴回家（%d）" % coop._chicks._want)
	coop.queue_free()
	await process_frame


# ---------------------------------------------------------------- [5]

func _test_rewrite(home: String) -> void:
	print("[5] rewritten (shorter) transcript")
	var e := _log_of(home, "conv-e")
	_put(e, _user(0) + _plan(1, 9000, 9000, 9000, ["run_command"]) + _gen(2) + _plan(3, 1, 1, 1))
	var u := _new_usage(home)
	await process_frame
	_append(e, _user(4) + _plan(5, 100, 0, 0, ["run_command"]))
	u.poll_now()
	_check(_tokens == [100], "開場後的一則（%s）" % str(_tokens))
	_put(e, _plan(5, 100, 0, 0, ["run_command"]) + _plan(6, 200, 0, 0))   # 檔案被改寫、變短：留最後一則＋新的一則
	u.poll_now()
	_check(_tokens == [100, 200], "變短：從頭再讀，看過的 step 5 不重算、只算 step 6（%s）" % str(_tokens))
	_check(u.state == "idle", "重讀後狀態照最後一行")
	# 開場時很久沒動、沒看檔尾的（base）：變短了不知道看過哪些 → 重新從檔尾開始，不發硬幣
	var s: Dictionary = u._convs["conv-e"]
	s.base = true
	s.max_step = -1
	s.off = 1 << 20
	_put(e, _user(0) + _plan(1, 5000, 0, 0, ["run_command"]))
	u.poll_now()
	_check(_tokens.size() == 2, "沒看過檔尾的變短了：不從頭重算（%s）" % str(_tokens))
	_check(not bool(s.base) and int(s.max_step) == 1 and u.state == "busy", "重新從檔尾開始：記下 step 1、在忙")
	_append(e, _plan(2, 300, 0, 0))
	u.poll_now()
	_check(_tokens == [100, 200, 300], "之後新的照算（%s）" % str(_tokens))
	u.free()


# ---------------------------------------------------------------- [6]

func _test_stale(home: String, now: float) -> void:
	print("[6] stale busy / waiting")
	_put(_log_of(home, "conv-f"), _user(0) + _plan(1, 1, 1, 1, ["read_file"]))
	_put(_log_of(home, "conv-g"), _user(0) + _plan(1, 1, 1, 1, ["ask_question"]))
	var u := _new_usage(home)
	await process_frame
	_check(u.state == "waiting", "開場：一個在問你、一個在忙 → 在問你優先")
	u._convs["conv-g"].state = "idle"
	u.poll_now()
	_check(u.state == "busy", "沒在問你了：在忙")
	var f: Dictionary = u._convs["conv-f"]
	f.mt = now - AntigravityUsage.BUSY_STALE_SEC - 60.0
	f.last = f.mt
	u.poll_now()
	_check(u.state == "idle", "在忙、超過 %d 秒沒寫：當作停了 → 閒著" % int(AntigravityUsage.BUSY_STALE_SEC))
	var g: Dictionary = u._convs["conv-g"]
	g.state = "waiting"
	g.mt = now - AntigravityUsage.BUSY_STALE_SEC - 60.0
	g.last = g.mt
	u.poll_now()
	_check(u.state == "waiting", "在問你：%d 秒內照樣等" % int(AntigravityUsage.WAIT_STALE_SEC))
	g.mt = now - AntigravityUsage.WAIT_STALE_SEC - 60.0
	g.last = g.mt
	u.poll_now()
	_check(u.state == "idle", "在問你超過 2 小時沒動靜：算了")
	u.free()


# ---------------------------------------------------------------- [7]

func _test_fatness() -> void:
	print("[7] token-only fatness (no %)")
	var cfg := AppConfig.new()
	cfg.deflate_counts = 1000
	_check(cfg.token_cycle(0, 249).level == 1 and cfg.token_cycle(0, 250).level == 2, "250 枚（25%）：第 2 級")
	_check(cfg.token_cycle(0, 500).level == 3 and cfg.token_cycle(0, 800).level == 4, "500 枚第 3 級、800 枚第 4 級")
	var c := cfg.token_cycle(990, 1010)
	_check(c.deflates == 1 and c.count == 10 and c.level == 1, "跨過 1000：消風一次、這一輪第 10 枚、第 1 級（%s）" % str(c))
	c = cfg.token_cycle(0, 2500)
	_check(c.deflates == 2 and c.count == 500 and c.level == 3, "一口氣 2500 枚：跨過兩次、這一輪 500 枚第 3 級")
	_check(cfg.token_cycle(1000, 1100).deflates == 0, "剛好在 1000 之後：不再消風")
	AppConfig._data_arg = _tmp.path_join("cfg")
	_mk(AppConfig._data_arg)
	_check(AppConfig.load_default().deflate_counts == 1000, "config.json counter.deflate_counts 讀得到")
	AppConfig._data_arg = null

	var home := _tmp.path_join("coop")
	_mk(home.path_join("brain"))
	cfg = AppConfig.load_default()
	var coop := CoopHen.new()
	coop.setup(cfg, {"id": "antigravity|test", "service": "antigravity", "dir": home, "letter": "A", "order": 0, "label": "Antigravity"})
	root.add_child(coop)
	for i in 3:
		await process_frame
	_check(coop.usage is AntigravityUsage, "Antigravity 的雞：資料來源 AntigravityUsage")
	_check(coop.feather().to_html(false) == "38bdf8", "羽毛天藍")
	var tpc := cfg.tokens_per_count
	coop._on_tokens(tpc * 100)
	_check(coop.hen.visible and coop.hen.level == 1, "100 枚：醒了、還是第 1 級")
	coop._on_tokens(tpc * 160)
	_check(coop.hen.level == 2, "260 枚：第 2 級（%d）" % coop.hen.level)
	coop._on_tokens(tpc * 300)
	_check(coop.hen.level == 3, "560 枚：第 3 級（%d）" % coop.hen.level)
	coop._on_tokens(tpc * 300)
	_check(coop.hen.level == 4, "860 枚：第 4 級（%d）" % coop.hen.level)
	var deflates: int = coop.hen._pending_deflates
	coop._on_tokens(tpc * 145)
	_check(coop.hen.level == 1 and coop.hen._pending_deflates > deflates, "1005 枚：消風、回到第 1 級")
	var bar: UsageBar = coop._usage_bar
	_check(bar.custom_text == "AG · 50k", "血條寫這一輪吃了多少 token（Compact Coop E：%s）" % bar.custom_text)
	_check(bar.custom_color == CoopHen.AG_COLOR and bar.is_meter() and is_equal_approx(bar._target, 0.5), "天藍血條填到這一輪的 0.5%%（%.2f）" % bar._target)
	coop._on_tokens(tpc / 2)
	coop._on_tokens(tpc / 2)
	_check(coop._count_total == 1006, "零頭留著、湊滿一枚")
	coop._on_limits({}, {"pct": 10.0, "resets_at": 0.0, "minutes": 10080}, false)
	_check(coop._meter and coop.hen.level == 1, "讀到真的 %%：換 %% 管（10%% 第 1 級）")
	_check(bar.custom_text == "" and bar.custom_color.a == 0.0 and bar._label() == "Antigravity: 0%", "讀到 %%：天藍、「AG · …」拿掉，從空的填到 10%%（%s）" % bar._label())
	coop._on_tokens(tpc * 900)
	_check(coop.hen.level == 1, "有 % 之後：枚數不再管胖瘦")
	coop.queue_free()
	await process_frame


# ---------------------------------------------------------------- [8]

func _until(cond: Callable, sec: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await process_frame
	return cond.call()


func _test_main_only(home: String) -> void:
	print("[8] Main: Antigravity only")
	var ag := home.path_join(".gemini/antigravity")   # [2] 建好 brain/ 了
	var log := _log_of(ag, "conv-main")
	_put(log, _user(0) + _plan(1, 9000, 90000, 1000))   # 開場前的：不算
	AppConfig._data_arg = _tmp.path_join("data_ag")
	_mk(AppConfig._data_arg)
	var f := FileAccess.open(AppConfig._data_arg.path_join("window.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"agents": {"claude": false, "antigravity": true}, "hen_count": {"antigravity": 1}, "agents_picked": true}))
	f.close()
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(main)
	await create_timer(0.3).timeout
	current_scene = main   # 真的在玩
	main._sync_coops()
	_check(main._alt is AntigravityUsage and main._main_acct.service == "antigravity", "Claude 關掉：主視窗那隻跟 Antigravity")
	_check(main._coops.is_empty(), "只有她一隻")
	_check(main._usage_bar.title == "Antigravity", "血條名字「Antigravity」（%s）" % main._usage_bar.title)
	_check(main._session_wait != null and not main.hen.visible, "還沒動靜：蓋被子等")
	var rows: Array = main._hen_rows()
	_check(rows.size() == 4 and rows[3].id == "agent:antigravity" and rows[3].on and not rows[3].get("soon", false), "設定頁第四格 Antigravity：能勾、勾著")
	var tpc: int = main.cfg.tokens_per_count
	_append(log, _user(2) + _plan(3, 0, tpc * 300, 0, ["run_command"]))
	var ate: bool = await _until(func(): return main._count_total >= 300, 3.0)
	_check(ate and main.hen.visible and main._session_wait == null, "Antigravity 回了一則 300 枚：起床、記到 %d 枚" % main._count_total)
	_check(main.hen.level == 2, "沒有 %%：300 枚（30%%）第 2 級（%d）" % main.hen.level)
	_check(not main._session_live, "沒有額度 %：血條照枚數")
	_append(log, _plan(4, 0, tpc * 750, 0))
	ate = await _until(func(): return main._count_total >= 1050, 3.0)
	_check(ate and main.hen.level == 1, "1050 枚：跨過 1000 消風、回第 1 級（%d）" % main.hen.level)
	_check(main._usage_bar.custom_text == "AG · 500k" and main._usage_bar.custom_color == CoopHen.AG_COLOR, "底欄天藍、寫這一輪吃了多少 token（%s）" % main._usage_bar.custom_text)
	_put(_log_of(String(main._main_acct.dir), "kid-main"), _sys(0) + _plan(1, 1, 1, 1, ["read_file"]))
	main._alt.scan_now()
	_check(main._chicks._want == 1, "主視窗：Antigravity 的子代理 → 一隻小夥伴（%d）" % main._chicks._want)
	_append(_log_of(String(main._main_acct.dir), "kid-main"), _gen(2) + _plan(3, 1, 1, 1))
	main._alt.poll_now()
	_check(main._chicks._want == 0, "主視窗：子代理做完 → 小夥伴回家（%d）" % main._chicks._want)
	main._on_deflated()
	_check(main._count_total == 1050, "消風演完不把總數歸零（這一輪由 _show_tokens 取）")
	main._tip.visible = true
	main._update_session_label()
	_check(main._session_label.visible and main._session_label.text == "Antigravity · 500,000 / 10.0M (50/1000)", "氣泡寫完整的數字（%s）" % main._session_label.text)
	main._tip.visible = false
	var data: Dictionary = main._share_data()
	_check(data.agent == "antigravity" and int(data.tokens) >= tpc * 1050, "分享卡：餵食 Antigravity、今天吃掉 %d" % int(data.tokens))
	main.engine.stop()
	current_scene = null
	main.queue_free()
	await process_frame
	AppConfig._data_arg = null


# ---------------------------------------------------------------- [9]

## 2026-12-08 David 電腦上 Antigravity 44.9.1 回的 RetrieveUserQuotaSummary（說明的字換成假的，欄位、數字照實）。
const REAL_SUMMARY := "{\"response\":{\"groups\":[{\"displayName\":\"Gemini Models\",\"description\":\"Models within this group: Gemini 4 Neon, Gemini 4 Hydrogen\",\"buckets\":[{\"bucketId\":\"gemini-weekly\",\"displayName\":\"Weekly Limit Remaining\",\"description\":\"weekly text\",\"window\":\"weekly\",\"remainingFraction\":0.11225368,\"resetTime\":\"2026-12-13T15:20:49Z\"},{\"bucketId\":\"gemini-5h\",\"displayName\":\"Five Hour Limit Remaining\",\"description\":\"5h text\",\"window\":\"5h\",\"remainingFraction\":0.97394764,\"resetTime\":\"2026-12-09T06:44:12Z\"}]},{\"displayName\":\"Claude and GPT models\",\"description\":\"Models within this group: Claude Opus 5.5, Claude Sonnet 5.5\",\"buckets\":[{\"bucketId\":\"3p-weekly\",\"displayName\":\"Weekly Limit Remaining\",\"window\":\"weekly\",\"remainingFraction\":1},{\"bucketId\":\"3p-5h\",\"displayName\":\"Five Hour Limit Remaining\",\"window\":\"5h\",\"remainingFraction\":1}]}],\"description\":\"top text\"}}"


## 一個額度：用了 pct %、resets_at 差不到 1 秒（at = 0 = 不知道）、minutes。
static func _lim(w, pct: float, at: float, minutes: int) -> bool:
	return w is Dictionary and not w.is_empty() and absf(float(w.pct) - pct) < 0.01 and absf(float(w.resets_at) - at) < 1.0 and int(w.minutes) == minutes


static func _iso(t: float) -> String:
	return Time.get_datetime_string_from_unix_time(int(t)) + "Z"


static func _at(iso: String) -> float:
	return PyCompat.us_to_float(PyCompat.parse_ts_us(iso))


## 假的 hub 回覆（真的格式）：Gemini 那組剩 g5／gw、Claude and GPT 那組剩 p5／pw（剩幾成；< 0 = 不寫 remainingFraction＝剩 0）；
## 重置 = now + 2:44／+ 6 天 16 小時（剩滿的那格不寫 resetTime，同真的）。
static func _summary(now: float, g5: float, gw: float, p5 := 1.0, pw := 1.0) -> String:
	var b := func(id: String, win: String, left: float, at: float) -> Dictionary:
		var d := {"bucketId": id, "displayName": "Five Hour Limit Remaining" if win == "5h" else "Weekly Limit Remaining", "window": win}
		if left >= 0.0:
			d["remainingFraction"] = left
		if left < 1.0:
			d["resetTime"] = _iso(at)
		return d
	var short_at := now + 9840.0
	var long_at := now + 576000.0
	return JSON.stringify({"response": {"groups": [
		{"displayName": "Gemini Models", "description": "Models within this group: Gemini 4 Neon", "buckets": [b.call("gemini-weekly", "weekly", gw, long_at), b.call("gemini-5h", "5h", g5, short_at)]},
		{"displayName": "Claude and GPT models", "description": "Models within this group: Claude Opus 5.5", "buckets": [b.call("3p-weekly", "weekly", pw, long_at), b.call("3p-5h", "5h", p5, short_at)]}]}})


func _test_parse_quota() -> void:
	print("[9] parse_quota_groups、pick_group（RetrieveUserQuotaSummary 的回覆）")
	var g := AntigravityUsage.parse_quota_groups(REAL_SUMMARY)
	_check(g.size() == 2 and g[0].name == "Gemini Models" and g[1].name == "Claude and GPT models", "真的回覆：兩組（%d）" % g.size())
	_check(_lim(g[0].short, 2.605236, _at("2026-12-09T06:44:12Z"), 300) and _lim(g[0].long, 88.774632, _at("2026-12-13T15:20:49Z"), 10080),
		"Gemini：5 小時剩 97.4%% → 用了 2.6%%、每週剩 11.2%% → 用了 88.8%%，重置時間照 resetTime（%s）" % str([g[0].short, g[0].long]))
	_check(_lim(g[1].short, 0.0, 0.0, 300) and _lim(g[1].long, 0.0, 0.0, 10080), "Claude and GPT：剩滿（1）、沒有 resetTime → 0%、重置不知道")
	_check(String(g[0].about).contains("gemini-5h") and String(g[1].about).contains("3p-weekly"), "about 帶 bucketId（說明沒寫家名也對得到）")
	var l := AntigravityUsage.limits_for(g, "gemini-4-neon-high")
	_check(is_equal_approx(float(l.long.pct), float(g[0].long.pct)) and not l.reached, "model gemini-… → Gemini 那組")
	for m in ["claude-opus-5-5", "claude-sonnet-5-5", "gpt-oss-120b"]:
		l = AntigravityUsage.limits_for(g, m)
		_check(float(l.short.pct) == 0.0 and float(l.long.pct) == 0.0, "model %s → Claude and GPT 那組" % m)
	for m in ["", "MODEL_PLACEHOLDER_M26", "some-new-model"]:
		l = AntigravityUsage.limits_for(g, m)
		_check(absf(float(l.long.pct) - 88.774632) < 0.01, "model「%s」認不得 → 用得最兇那組（Gemini 每週 88.8%%）" % m)
	_check(AntigravityUsage.model_family("gemini-4-hydrogen-tiered-high") == "gemini" and AntigravityUsage.model_family("Claude-Opus") == "claude"
		and AntigravityUsage.model_family("MODEL_X") == "", "model_family")
	var now := 1800000000.0
	g = AntigravityUsage.parse_quota_groups(_summary(now, -1.0, 0.5))
	l = AntigravityUsage.limits_for(g, "gemini-4-neon-high")
	_check(l.reached and _lim(l.short, 100.0, now + 9840.0, 300) and _lim(l.long, 50.0, now + 576000.0, 10080),
		"沒寫 remainingFraction、有 resetTime（proto3 不寫 0）→ 用完 100%%、reached（%s）" % str(l))
	g = AntigravityUsage.parse_quota_groups("{\"groups\":[{\"displayName\":\"Pool\",\"buckets\":[{\"bucketId\":\"pool-5h\",\"remainingFraction\":0.25},"
		+ "{\"displayName\":\"Weekly Limit Remaining\",\"remainingFraction\":0.5},{\"window\":\"daily\",\"remainingFraction\":0.1},{\"window\":\"5h\"}]}]}")
	_check(g.size() == 1 and _lim(g[0].short, 75.0, 0.0, 300) and _lim(g[0].long, 50.0, 0.0, 10080),
		"沒包 response、沒寫 window：看 bucketId -5h、displayName Weekly；daily 不認；兩個都沒寫的那格不認（%s）" % str(g))
	_check(AntigravityUsage.limits_for(g, "claude-x").long.pct == 50.0, "只有一組：照用")
	for junk in ["", "not json", "{\"code\":\"unauthenticated\",\"message\":\"sign in\"}", "{\"response\":{}}", "[]",
			"{\"response\":{\"groups\":[{\"displayName\":\"x\",\"buckets\":[{\"window\":\"5h\"}]}]}}", "<html>404</html>"]:
		_check(AntigravityUsage.parse_quota_groups(junk).is_empty(), "看不懂「%s」→ []（雞照舊）" % junk.left(32))
	_check(AntigravityUsage.limits_for([], "gemini") == AntigravityUsage.NO_LIMITS, "沒有組：NO_LIMITS")


# ---------------------------------------------------------------- [10]

func _write_hub(path: String, d: Dictionary) -> void:
	_put(path, JSON.stringify(d))


func _test_hub_files() -> void:
	print("[10] hub_files（daemon/hub_*.json 新到舊、上次通的先）、read_hub")
	var home := _tmp.path_join("hubs")
	_check(AntigravityUsage.hub_files(home).is_empty() and AntigravityUsage.hub_files("").is_empty(), "沒有 daemon/：[]")
	var dm := home.path_join("daemon")
	var hub := {"pid": 1, "httpsPort": 50001, "httpPort": 50002, "lsVersion": "2.38.0", "csrfToken": "tok"}
	_write_hub(dm.path_join("hub_old.json"), hub)
	await create_timer(1.1).timeout   # 修改時間只到秒
	_write_hub(dm.path_join("hub_new.json"), hub)
	_put(dm.path_join("other.json"), "{}")
	_put(dm.path_join("hub_x.txt"), "{}")
	var f := AntigravityUsage.hub_files(home)
	_check(f.size() == 2 and String(f[0]).ends_with("hub_new.json") and String(f[1]).ends_with("hub_old.json"), "新的先；別的檔不算（%s）" % str(f.map(func(p): return String(p).get_file())))
	f = AntigravityUsage.hub_files(home, dm.path_join("hub_old.json"))
	_check(f.size() == 2 and String(f[0]).ends_with("hub_old.json"), "上次通的那份排第一")
	f = AntigravityUsage.hub_files(home, dm.path_join("hub_gone.json"))
	_check(f.size() == 2 and String(f[0]).ends_with("hub_new.json"), "上次通的那份不在了：照新到舊")
	f = AntigravityUsage.hub_files(home, dm.path_join("hub_new.json"), [dm.path_join("hub_new.json")])
	_check(f.size() == 1 and String(f[0]).ends_with("hub_old.json"), "skip 裡的不試（就算是上次通的）：往更舊的找")
	for i in 5:
		_write_hub(dm.path_join("hub_%d.json" % i), hub)
	_check(AntigravityUsage.hub_files(home).size() == AntigravityUsage.HUB_MAX_TRIES, "一輪最多試 %d 份" % AntigravityUsage.HUB_MAX_TRIES)
	var four: Array = AntigravityUsage.hub_files(home)
	f = AntigravityUsage.hub_files(home, "", four)
	_check(f.size() == 3 and four.all(func(q): return not f.has(q)), "前 4 份都沒回話：下一輪試剩下的 3 份（活的排在後面也找得到）")
	_check(AntigravityUsage.read_hub(dm.path_join("hub_new.json")) == {"port": 50002, "token": "tok"}, "read_hub：httpPort（不是 httpsPort）＋csrfToken")
	var bad := [{"httpPort": 50002}, {"httpPort": 0, "csrfToken": "t"}, {"httpPort": 70000, "csrfToken": "t"}, {"httpPort": "50002", "csrfToken": "t"},
		{"httpPort": 50002, "csrfToken": ""}, {"httpPort": 50002, "csrfToken": "a\r\nX-Evil: 1"}, {"httpPort": 50002, "csrfToken": 5}]
	for d in bad:
		_write_hub(dm.path_join("hub_bad.json"), d)
		_check(AntigravityUsage.read_hub(dm.path_join("hub_bad.json")).is_empty(), "read_hub 不收 %s" % JSON.stringify(d))
	_put(dm.path_join("hub_bad.json"), "{half")
	_check(AntigravityUsage.read_hub(dm.path_join("hub_bad.json")).is_empty() and AntigravityUsage.read_hub(dm.path_join("nope.json")).is_empty(), "壞掉的、不在的：{}")


# ---------------------------------------------------------------- [11]

## 假的 Antigravity hub：127.0.0.1、系統給的 port；收到請求照 mode 回（ok = body、garbage = 不是 JSON、hang = 不回）；token 不對回 403。
## reqs 記每次收到的 [第一行, header（小寫鍵）, body]。
class FakeHub extends Node:
	var server := TCPServer.new()
	var port := 0
	var token := "fake-csrf-123"
	var mode := "ok"
	var body := ""
	var traj := ""            # GetAllCascadeTrajectories 回這個（"" = 回 body，同舊的）
	var reqs: Array = []
	var _open: Array = []     # [StreamPeerTCP, 收到的 bytes]
	var _held: Array = []     # 回完的（Connection: close，讓對方關）、不回的

	func listen() -> bool:
		if server.listen(0, "127.0.0.1") != OK:
			return false
		port = server.get_local_port()
		return true

	## 在 <antigravity 目錄>/daemon/ 寫一份指著這個假 hub 的 hub 檔（tok = "" 用對的 token）。
	func write_hub(ag_home: String, name := "hub_live.json", tok := "") -> String:
		var p := ag_home.path_join("daemon").path_join(name)
		DirAccess.make_dir_recursive_absolute(p.get_base_dir())
		var f := FileAccess.open(p, FileAccess.WRITE)
		f.store_string(JSON.stringify({"pid": 4242, "httpsPort": port + 1, "httpPort": port, "lsVersion": "2.38.0", "csrfToken": tok if tok != "" else token}))
		f.close()
		return p

	func _process(_d: float) -> void:
		while server.is_connection_available():
			_open.append([server.take_connection(), PackedByteArray()])
		for p in _open.duplicate():
			var c: StreamPeerTCP = p[0]
			c.poll()
			if c.get_status() != StreamPeerTCP.STATUS_CONNECTED:
				_open.erase(p)
				continue
			var raw: PackedByteArray = p[1]
			var n := c.get_available_bytes()
			if n > 0:
				raw.append_array(c.get_partial_data(n)[1])
				p[1] = raw
			var text := raw.get_string_from_ascii()
			var end := text.find("\r\n\r\n")
			if end < 0:
				continue
			var lines := text.substr(0, end).split("\r\n")
			var hs := {}
			for l in lines.slice(1):
				var i := l.find(":")
				if i > 0:
					hs[l.substr(0, i).strip_edges().to_lower()] = l.substr(i + 1).strip_edges()
			if raw.size() - (end + 4) < int(hs.get("content-length", "0")):
				continue
			_open.erase(p)
			reqs.append([lines[0], hs, text.substr(end + 4)])
			_held.append(c)
			if mode == "hang":
				continue
			var status := "200 OK"
			var out := body if mode == "ok" else "<html>not a hub</html>"
			if mode == "ok" and traj != "" and String(lines[0]).contains("GetAllCascadeTrajectories"):
				out = traj
			if String(hs.get("x-codeium-csrf-token", "")) != token:
				status = "403 Forbidden"
				out = "{\"code\":\"permission_denied\",\"message\":\"bad csrf\"}"
			var b := out.to_utf8_buffer()
			c.put_data(("HTTP/1.1 %s\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [status, b.size()]).to_ascii_buffer())
			c.put_data(b)

	func close() -> void:
		for c in _held:
			c.disconnect_from_host()
		for p in _open:
			p[0].disconnect_from_host()
		_held.clear()
		_open.clear()
		server.stop()


## 一個沒人在聽的 port（開了馬上關）：死掉的 hub。
static func _dead_port() -> int:
	var s := TCPServer.new()
	s.listen(0, "127.0.0.1")
	var p := s.get_local_port()
	s.stop()
	return p


func _test_hub() -> void:
	print("[11] 問本機 hub（假的）：死掉的跳過、header、換 model 換組、用完、看不懂留著、不回話逾時、關掉了")
	var home := _tmp.path_join("hublive")
	var log := _log_of(home, "conv-q")
	_put(log, _user(0) + _plan(1, 100, 0, 10))   # 開場前最後一則：gemini
	var fake := FakeHub.new()
	root.add_child(fake)
	_check(fake.listen(), "假 hub 開在 127.0.0.1:%d" % fake.port)
	var now := Time.get_unix_time_from_system()
	fake.body = _summary(now, 0.62, 0.86)
	var live := fake.write_hub(home)
	await create_timer(1.1).timeout   # 死掉的那兩份比較新：先試到
	_write_hub(home.path_join("daemon/hub_dead.json"), {"pid": 1, "httpPort": _dead_port(), "csrfToken": "old"})
	_put(home.path_join("daemon/hub_junk.json"), "{half")
	var got: Array = []
	var u := AntigravityUsage.new()
	u.hub_timeout = 1.0
	u.limits_changed.connect(func(s: Dictionary, l: Dictionary, r: bool) -> void: got.append([s, l, r]))
	root.add_child(u)
	u.start(home)
	_check(u._model == "gemini-4-neon-high", "開場：記下最後一則回覆的 model（%s）" % u._model)
	_check(u._model_of_newest() == "gemini-4-neon-high", "很久沒動的對話：照樣從最新那份的檔尾看得到 model")
	var ok: bool = await _until(func(): return not got.is_empty(), 10.0)
	_check(ok and _lim(got[0][0], 38.0, now + 9840.0, 300) and _lim(got[0][1], 14.0, now + 576000.0, 10080) and not got[0][2],
		"死掉的、壞掉的 hub 跳過，問到真的：Gemini 5 小時 38%%、每週 14%%（%s）" % str(got))
	_check(u._hub_ok == live and u._said == "live", "記住通的那份")
	var r: Array = fake.reqs[0] if not fake.reqs.is_empty() else ["", {}, ""]
	var hs: Dictionary = r[1]
	_check(String(r[0]) == "POST %s HTTP/1.1" % AntigravityUsage.HUB_RPC, "POST RetrieveUserQuotaSummary（%s）" % r[0])
	_check(hs.get("x-codeium-csrf-token") == fake.token and String(hs.get("content-type", "")).begins_with("application/json")
		and hs.get("connect-protocol-version") == "1" and String(hs.get("host", "")).begins_with("127.0.0.1") and r[2] == "{}",
		"header：csrf token、JSON、Connect 1、host 127.0.0.1；body {}")
	var n := fake.reqs.size()
	var t0 := Time.get_ticks_msec()
	u.usage_poll_now()
	ok = await _until(func(): return fake.reqs.size() > n and not u.hub_busy(), 5.0)
	_check(ok and fake.reqs.size() == n + 1 and Time.get_ticks_msec() - t0 < 1500 and got.size() == 1, "下一輪：直接問通的那份（%d ms）、內容一樣不重發" % (Time.get_ticks_msec() - t0))
	_append(log, _line(2, "MODEL", "PLANNER_RESPONSE", {"model": "claude-opus-5-5", "input_tokens": 100, "cache_read_tokens": 0, "output_tokens": 10, "content": "ok"}))
	u.poll_now()
	_check(got.size() == 2 and _lim(got[1][0], 0.0, 0.0, 300) and _lim(got[1][1], 0.0, 0.0, 10080) and fake.reqs.size() == n + 1,
		"改用 Claude：馬上換 Claude and GPT 那組（0%%、0%%），不用再問（%s）" % str(got.back()))
	fake.body = _summary(now, 0.62, 0.86, -1.0, 0.5)
	u.usage_poll_now()
	ok = await _until(func(): return got.size() >= 3, 5.0)
	_check(ok and got[2][2] and _lim(got[2][0], 100.0, now + 9840.0, 300) and _lim(got[2][1], 50.0, now + 576000.0, 10080),
		"Claude 那組 5 小時用完：100%、reached（雞去睡到重置）")
	# 上次還通的那份不回話：第一次先不記（電腦剛醒、hub 一時忙），再不回才記下來、之後不再白等
	var dead := home.path_join("daemon/hub_dead.json")
	_check(u._skip.has(dead) and not u._skip.has(home.path_join("daemon/hub_junk.json")), "死掉的那份（等到逾時）記下來了；壞掉的檔本來就不問")
	fake.mode = "hang"
	t0 = Time.get_ticks_msec()
	u.usage_poll_now()
	ok = await _until(func(): return not u.hub_busy(), 8.0)
	_check(ok and got.size() == 3 and u._hub_ok == "" and not u._skip.has(live) and Time.get_ticks_msec() - t0 < 3000,
		"上次還通的 hub 不回話：%.0f 秒逾時、留著上次的 %%、先不記（%d ms，死掉的那份沒再試）" % [u.hub_timeout, Time.get_ticks_msec() - t0])
	u.usage_poll_now()
	ok = await _until(func(): return not u.hub_busy(), 8.0)
	_check(ok and u._skip.has(live), "再不回：記下來")
	n = fake.reqs.size()
	u.usage_poll_now()
	_check(not u.hub_busy() and fake.reqs.size() == n and u._said == "none", "記下來的不再試（不白等）、印一次問不到")
	var mt := FileAccess.get_modified_time(live)
	u._skip[live] = [mt, now - 1.0]
	_check(not u._skipped().has(live) and not u._skip.has(live), "過了 HUB_SKIP_SEC：再給一次機會")
	u._skip[live] = [mt - 5, now + 600.0]
	_check(not u._skipped().has(live) and not u._skip.has(live), "hub 檔變了（Antigravity 重開）：馬上再試")
	u._skip[live] = [mt, now + 600.0]
	_check(u._skipped().has(live) and u._skipped().has(dead), "沒變、沒過期：不試（死掉的那份也還記著）")
	u._skip.erase(live)
	fake.mode = "ok"
	u.usage_poll_now()
	ok = await _until(func(): return u._hub_ok == live and not u.hub_busy(), 5.0)
	_check(ok and u._said == "live" and got.size() == 3, "hub 回來了：又問得到（內容一樣不重發）")
	n = fake.reqs.size()
	fake.mode = "garbage"
	u.usage_poll_now()
	ok = await _until(func(): return fake.reqs.size() > n and not u.hub_busy(), 8.0)
	_check(ok and got.size() == 3 and u.limits().reached and u._hub_ok == "" and not u._skip.has(live), "有回話但不是 JSON：不發、留著上次的、不記（下一輪照問）")
	fake.mode = "ok"
	fake.write_hub(home, "hub_live.json", "wrong-token")
	n = fake.reqs.size()
	u.usage_poll_now()
	ok = await _until(func(): return fake.reqs.size() > n and not u.hub_busy(), 8.0)
	_check(ok and got.size() == 3 and u.limits().reached and not u._skip.has(live), "token 不對（403）：當不通、留著上次的")
	fake.write_hub(home)
	fake.close()
	u.usage_poll_now()
	ok = await _until(func(): return not u.hub_busy(), 8.0)
	_check(ok and got.size() == 3 and u.limits().reached and u._said == "none", "Antigravity 關了：留著上次的 %、印一次")
	_check(fake.reqs.all(func(q): return not String(q[0]).contains("Claim")), "從來沒叫 ClaimBankedQuotaReset（會用掉玩家存的重置）")
	u.free()
	fake.listen()
	fake.mode = "hang"
	fake.write_hub(home)
	var v := AntigravityUsage.new()
	root.add_child(v)
	v.start(home)
	await _until(func(): return v.hub_busy(), 3.0)
	v.free()
	await process_frame
	_check(true, "問到一半關掉（free）：不當")
	fake.close()
	fake.free()


# ---------------------------------------------------------------- [12]

func _test_weekly_toggle() -> void:
	print("[12] Weekly 細條開關（Codex、Antigravity）：AppConfig、CoopHen")
	var fresh := AppConfig.new()
	_check(fresh.weekly_enabled("codex") and fresh.weekly_enabled("antigravity") and not fresh.weekly_enabled("claude") and fresh.weekly_enabled("grok"),
		"預設：Codex、Antigravity 開（零設定），Claude 的 Weekly 照舊關，Grok 一律出")
	_check(not fresh.any_weekly(), "Codex／Antigravity 開著不算 Claude 的 weekly（不為了它去問 Claude 的 %）")
	AppConfig._data_arg = _tmp.path_join("cfg_weekly")
	_mk(AppConfig._data_arg)
	var c1 := AppConfig.load_default()
	_check(c1.weekly[AppConfig.WEEKLY_CODEX] and c1.weekly[AppConfig.WEEKLY_ANTIGRAVITY] and not c1.weekly[SessionUsage.WEEKLY_ALL], "新玩家：預設同上")
	c1.weekly[AppConfig.WEEKLY_ANTIGRAVITY] = false
	c1.save_window()
	var saved = PyCompat.read_json(AppConfig._data_arg.path_join("window.json"))
	_check(saved is Dictionary and saved.get("antigravity_weekly") == false and saved.get("codex_weekly") == true and saved.get("weekly_all") == false,
		"寫進 window.json（antigravity_weekly、codex_weekly）")
	var c2 := AppConfig.load_default()
	_check(not c2.weekly_enabled("antigravity") and c2.weekly_enabled("codex"), "讀得回來")
	_put(AppConfig._data_arg.path_join("window.json"), JSON.stringify({"zoom": 1.0, "weekly_all": true}))
	var c3 := AppConfig.load_default()
	_check(c3.weekly_enabled("claude") and c3.weekly_enabled("codex") and c3.weekly_enabled("antigravity"), "舊的 window.json（沒有新的鍵）：Codex、Antigravity 照預設開")
	AppConfig._data_arg = null

	var cfg := AppConfig.new()
	var now := Time.get_unix_time_from_system()
	var ag_home := _tmp.path_join("weekly_ag")
	_mk(ag_home.path_join("brain"))
	var fake := FakeHub.new()
	root.add_child(fake)
	fake.listen()
	fake.body = _summary(now, 0.62, 0.86)   # 5 小時用了 38%、每週 14%
	fake.write_hub(ag_home)
	var coop := CoopHen.new()
	coop.setup(cfg, {"id": "antigravity|weekly", "service": "antigravity", "dir": ag_home, "letter": "A", "order": 0, "label": "Antigravity"})
	root.add_child(coop)
	var ok: bool = await _until(func(): return coop._meter, 3.0)
	_check(ok and coop._weekly_bar.visible and is_equal_approx(coop._usage_bar._target, 38.0), "Antigravity 的雞問到本機 hub：血條 38%、預設出 Weekly 細條")
	var h_on := coop.size.y
	cfg.weekly[AppConfig.WEEKLY_ANTIGRAVITY] = false
	coop.apply_weekly_setting()
	_check(not coop._weekly_bar.visible and coop.size.y < h_on, "關掉：細條馬上收起來、視窗矮一條（%d → %d px）" % [h_on, coop.size.y])
	coop._tip.visible = true
	coop._update_tip()
	_check(not coop._tip_weekly.visible, "氣泡裡 Weekly 那排也收")
	cfg.weekly[AppConfig.WEEKLY_CODEX] = false
	coop.apply_weekly_setting()
	_check(not coop._weekly_bar.visible, "Codex 的開關不管 Antigravity 的雞")
	cfg.weekly[AppConfig.WEEKLY_CODEX] = true
	cfg.weekly[AppConfig.WEEKLY_ANTIGRAVITY] = true
	coop.apply_weekly_setting()
	_check(coop._weekly_bar.visible and coop.size.y == h_on and coop._tip_weekly.visible and coop._tip_weekly.text.contains("14%")
		and is_equal_approx(coop._weekly_bar._target, 14.0), "打開：細條、氣泡那排回來，填到 14%%（%s）" % coop._tip_weekly.text)
	coop.queue_free()
	fake.close()
	fake.queue_free()

	var cx := CoopHen.new()
	cx.setup(cfg, {"id": "codex|weekly", "service": "codex", "dir": _tmp.path_join("weekly_codex"), "letter": "A", "order": 0, "label": "Codex"})
	root.add_child(cx)
	for i in 3:
		await process_frame
	var five := {"pct": 55.0, "resets_at": now + 3600.0, "minutes": 300}
	var week := {"pct": 12.0, "resets_at": now + 86400.0 * 3.0, "minutes": 10080}
	cx._on_limits(five, week, false)
	_check(cx._weekly_bar.visible, "Codex 的雞兩個額度都有：預設出 Weekly 細條")
	var h_cx := cx.size.y
	cfg.weekly[AppConfig.WEEKLY_CODEX] = false
	cx.apply_weekly_setting()
	_check(not cx._weekly_bar.visible and cx.size.y < h_cx, "關掉 Codex Weekly：收起來、視窗矮一條")
	cx._on_limits(five, {"pct": 30.0, "resets_at": now + 86400.0, "minutes": 10080}, false)
	_check(not cx._weekly_bar.visible, "關著時讀到新的 %：照樣不出")
	cfg.weekly[AppConfig.WEEKLY_CODEX] = true
	cx.apply_weekly_setting()
	_check(cx._weekly_bar.visible and cx.size.y == h_cx and is_equal_approx(cx._weekly_bar._target, 30.0), "打開：回來、填到最新的 30%%（%.1f）" % cx._weekly_bar._target)
	cx.queue_free()
	await process_frame


# ---------------------------------------------------------------- [13]

func _test_main_weekly(home: String) -> void:
	print("[13] Main：只用 Antigravity、讀到 %：Weekly 那格跟開關走；Claude 的券不插")
	var ag := home.path_join(".gemini/antigravity")
	var fake := FakeHub.new()
	root.add_child(fake)
	fake.listen()
	fake.body = _summary(Time.get_unix_time_from_system(), 0.62, 0.86)
	var hub := fake.write_hub(ag)
	AppConfig._data_arg = _tmp.path_join("data_ag_weekly")
	_mk(AppConfig._data_arg)
	_put(AppConfig._data_arg.path_join("window.json"), JSON.stringify({"agents": {"claude": false, "antigravity": true}, "agents_picked": true}))
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(main)
	await create_timer(0.3).timeout
	current_scene = main
	main._sync_coops()
	_check(main._alt is AntigravityUsage, "主視窗那隻跟 Antigravity")
	var ok: bool = await _until(func(): return main._session_live, 3.0)
	_check(ok and is_equal_approx(main._session_pct, 38.0), "問到本機 hub：血條跟 5 小時 38%%（%.0f）" % main._session_pct)
	_check(main._box_on(SessionUsage.WEEKLY_ALL) and main._weekly[SessionUsage.WEEKLY_ALL]["box"].visible, "預設開：底欄多 Weekly 那格")
	var strip_on: int = main._bar_strip()
	main._on_weekly_toggled(AppConfig.WEEKLY_ANTIGRAVITY, false)
	_check(not main._box_on(SessionUsage.WEEKLY_ALL) and not main._weekly[SessionUsage.WEEKLY_ALL]["box"].visible and main._bar_strip() < strip_on,
		"設定頁關掉 Antigravity Weekly：那格馬上收、底部那條變矮（%d → %d）" % [strip_on, main._bar_strip()])
	var saved = PyCompat.read_json(AppConfig._data_arg.path_join("window.json"))
	_check(saved is Dictionary and saved.get("antigravity_weekly") == false, "寫進 window.json")
	main._on_weekly_toggled(AppConfig.WEEKLY_CODEX, false)
	main._on_weekly_toggled(AppConfig.WEEKLY_CODEX, true)
	_check(not main._box_on(SessionUsage.WEEKLY_ALL), "切 Codex 的開關：Antigravity 那格不動")
	main._on_weekly_toggled(AppConfig.WEEKLY_ANTIGRAVITY, true)
	_check(main._box_on(SessionUsage.WEEKLY_ALL) and main._weekly[SessionUsage.WEEKLY_ALL]["box"].visible and main._bar_strip() == strip_on, "打開：回來")
	var now := Time.get_unix_time_from_system()
	main._on_offers([{"id": "t-full", "kind": "full", "count": 1, "starts_at": now - 3600.0, "ends_at": now + 86400.0 * 5.0, "plans": []}])
	_check(main._ticket.is_empty() and main._ticket_prop == null, "只用 Antigravity：Claude 的免費重置券不插")
	main.engine.stop()
	current_scene = null
	main.queue_free()
	await process_frame
	AppConfig._data_arg = null
	DirAccess.remove_absolute(hub)
	fake.close()
	fake.queue_free()


# ---------------------------------------------------------------- [14]

const FOCUS := {"name": "update_focus", "args": {"Focus": "pushing"}}
const PUSH := {"name": "run_command", "args": {"BypassSandbox": "true", "CommandLine": "git push", "WaitMsBeforeAsync": "5000", "toolSummary": "push"}}


func _test_question_static() -> void:
	print("[14a] 哪些工具算在問你（Option A：只認明確互動，不猜 BypassSandbox 或文字問號）")
	var ask := func(c) -> bool: return AntigravityUsage._is_ask_call(c)
	_check(ask.call(_call("ask_question", {"Question": "Blue or green?"})), "ask_question → 在問你")
	_check(ask.call(_call("write_file", {"ArtifactMetadata": {"RequestFeedback": true, "Summary": "plan"}})), "write_file ArtifactMetadata dict RequestFeedback true → 在問你")
	_check(ask.call(_call("edit_file", {"ArtifactMetadata": "{\"RequestFeedback\":true,\"Summary\":\"plan\"}"})), "edit_file ArtifactMetadata 是 JSON 字串（transcript.jsonl 的寫法）也認得")
	_check(ask.call(_call("write_file", {"ArtifactMetadata": "{'RequestFeedback': True, 'Summary': 'plan'}"})) and ask.call(_call("write_file", {"ArtifactMetadata": {"RequestFeedback": "true"}})),
		"不是 JSON 的字串（Python 那種）、\"true\" 字串也認得")
	_check(not ask.call(_call("write_file", {"ArtifactMetadata": "{\"RequestFeedback\":false,\"Summary\":\"plan\"}"})) and not ask.call(_call("write_file", {"TargetFile": "a.md"}))
		and not ask.call(_call("read_file", {"ArtifactMetadata": {"RequestFeedback": true}})) and not ask.call(PUSH), "RequestFeedback false、沒寫、別的工具、BypassSandbox：不算")
	var p := func(s: String) -> Dictionary: return JSON.parse_string(s)
	_check(AntigravityUsage.next_state("busy", p.call(_gen(5, "WAITING_FOR_USER"))) == "waiting" and AntigravityUsage.next_state("busy", p.call(_gen(5, "pending_approval"))) == "waiting",
		"next_state：GENERIC status 有 WAIT／PENDING（不分大小寫）→ 在問你")
	_check(AntigravityUsage.next_state("idle", p.call(_plan_calls(3, [FOCUS, PUSH]))) == "busy", "next_state：BypassSandbox run_command 只算在忙（不誤跳「?」）")
	_check(AntigravityUsage.next_state("busy", p.call(_plan_calls(3, [PUSH, _call("ask_question")]))) == "waiting", "next_state：同一則有 ask_question → 馬上在問你")
	_check(AntigravityUsage.next_state("busy", p.call(_final(9, "Want me to push?"))) == "idle" and AntigravityUsage.next_state("busy", p.call(_final(9, "All done."))) == "idle",
		"next_state：最後回覆沒有 tool_calls 一律閒著（同 Claude Code，結尾問號不算「?」）")


func _test_waiting(home: String) -> void:
	print("[14b] 在問你（「?」，Option A）：一起跑的工具不蓋掉、RequestFeedback、WAITING、BypassSandbox 與結尾問號不誤跳")
	var log := _log_of(home, "conv-w")
	_put(log, _user(0))
	var u := _new_usage(home)
	await process_frame
	var s: Dictionary = u._convs["conv-w"]

	# ask_question 跟 update_focus 一起跑
	_append(log, _plan_calls(1, [FOCUS, _call("ask_question", {"Question": "Blue or green?"})]))
	u.poll_now()
	_check(u.state == "waiting" and int(s.pending) == 2 and String(s.wait_kind) == "ask", "ask_question＋update_focus：馬上在問你（pending %d）" % int(s.pending))
	_append(log, _gen(2))
	u.poll_now()
	_check(u.state == "waiting" and int(s.pending) == 1, "update_focus 先做完（GENERIC DONE）：還在問你，不蓋回在忙")
	var now := Time.get_unix_time_from_system()
	_check(u._aggregate(now + 1800.0) == "waiting" and u._aggregate(now + AntigravityUsage.WAIT_STALE_SEC + 60.0) == "idle",
		"ask_question 等你：30 分鐘後還在等，2 小時才算了")
	_append(log, _gen(3))
	u.poll_now()
	_check(u.state == "busy" and int(s.pending) == 0 and String(s.wait_kind) == "", "ask_question 也有結果了：在忙")

	# BypassSandbox "true" 的 run_command（WaitMsBeforeAsync 5 秒）：跟一般 run_command 一樣，WaitMsBeforeAsync 內在忙（Auto 模式跑得久的網路指令不誤跳），
	# 超過 WaitMsBeforeAsync + 2 秒還沒 GENERIC → 「?」；收到 GENERIC 回在忙
	var waits := _states.count("waiting")
	_append(log, _plan_calls(4, [FOCUS, PUSH]) + _gen(5))
	u.poll_now()
	now = Time.get_unix_time_from_system()
	_check(u.state == "busy" and String(s.wait_kind) == "perm" and u._aggregate(now + 1.0) == "busy" and _states.count("waiting") == waits,
		"BypassSandbox run_command 剛發出 1 秒內：先在忙，不亂閃「?」")
	_check(AntigravityUsage._cmd_wait_delay(PUSH) == 7.0 and is_equal_approx(float(s.wait_delay), 7.0), "BypassSandbox run_command：等 WaitMsBeforeAsync 5 秒 + 2 秒（%s）" % str(s.get("wait_delay")))
	_check(u._aggregate(now + 3.0) == "busy" and u._aggregate(now + 6.5) == "busy",
		"BypassSandbox run_command 3 秒、6.5 秒（還在 WaitMsBeforeAsync + 2 秒內）：還在忙，不誤跳「?」")
	_check(u._aggregate(now + 7.5) == "waiting",
		"BypassSandbox run_command 超過 WaitMsBeforeAsync + 2 秒（7.5 秒）沒回 GENERIC：切「?」等允許（即使 update_focus 先做完）")
	_append(log, _gen(6))
	u.poll_now()
	_check(u.state == "busy" and int(s.pending) == 0 and String(s.wait_kind) == "", "指令完成：回在忙")
	# 一般 run_command（沒有 BypassSandbox）：WaitMsBeforeAsync 內在忙；超過 WaitMsBeforeAsync + 2 秒還沒 GENERIC（連 RUNNING 都沒寫）→ 「?」
	_append(log, _plan_calls(60, [_call("run_command", {"CommandLine": "schtasks /create ...", "WaitMsBeforeAsync": 5000})]))
	u.poll_now()
	now = Time.get_unix_time_from_system()
	_check(u._aggregate(now + 5.0) == "busy" and u._aggregate(now + 8.0) == "waiting",
		"一般 run_command（WaitMsBeforeAsync 5s）：5 秒內在忙、超過 7 秒無 GENERIC 切「?」")
	_append(log, _gen(61, "RUNNING"))
	u.poll_now()
	_check(u.state == "busy" and String(s.wait_kind) == "", "進背景（GENERIC RUNNING）：回在忙")

	# write_file／edit_file 要你看過按 Proceed（ArtifactMetadata.RequestFeedback）
	_append(log, _plan_calls(7, [FOCUS, _call("write_file", {"TargetFile": "plan.md", "ArtifactMetadata": {"RequestFeedback": true, "Summary": "plan"}})]))
	u.poll_now()
	_check(u.state == "waiting" and int(s.pending) == 2, "write_file RequestFeedback（dict）：馬上在問你")
	_append(log, _gen(8))
	u.poll_now()
	_check(u.state == "waiting" and int(s.pending) == 1, "update_focus 先做完：RequestFeedback 不被蓋掉")
	_append(log, _gen(9))
	u.poll_now()
	_check(u.state == "busy", "兩個都有結果：在忙")
	_append(log, _plan_calls(10, [_call("edit_file", {"ArtifactMetadata": "{\"RequestFeedback\":true,\"Summary\":\"plan\"}"})]))
	u.poll_now()
	_check(u.state == "waiting", "edit_file RequestFeedback（JSON 字串）：馬上在問你")
	_append(log, _user(11) + _plan_calls(12, [_call("write_file", {"ArtifactMetadata": "{\"RequestFeedback\":false}"})]))
	u.poll_now()
	_check(u.state == "busy", "你回了；RequestFeedback false：在忙")
	_append(log, _gen(13))

	# GENERIC 的 status 寫著在等你
	_append(log, _plan_calls(14, [_call("run_command", {"CommandLine": "rm -rf build"})]) + _gen(15, "WAITING_FOR_USER"))
	u.poll_now()
	_check(u.state == "waiting" and int(s.pending) == 1, "GENERIC WAITING_FOR_USER：馬上在問你")
	_append(log, _gen(16))
	u.poll_now()
	_check(u.state == "busy", "有結果了：在忙")

	# 最後的回覆（不管結尾有沒有 ?）→ 一律閒著（同 Claude Code）
	_append(log, _final(17, "Pushed the branch. Should I also push main to origin?)"))
	u.poll_now()
	_check(u.state == "idle" and String(s.wait_kind) == "", "最後回覆結尾有 ?：閒著（不誤跳「?」）")
	_append(log, _user(18) + _final(19, "要繼續嗎？"))
	u.poll_now()
	_check(u.state == "idle", "中文問號結尾也一樣閒著")
	u.free()

	# 開場時正好停在 ask_question（即使平行工具先回傳）→ 馬上「?」
	var home2 := home.path_join("p")
	var log2 := _log_of(home2, "conv-p")
	_put(log2, _user(0) + _plan_calls(1, [FOCUS, _call("ask_question", {"Question": "A or B?"})]) + _gen(2))
	var v := _new_usage(home2)
	await process_frame
	_check(v.state == "waiting" and _states == ["waiting"], "start()：開場就停在 ask_question（update_focus 已回傳）→ 馬上「?」（%s）" % str(_states))
	v.free()


# ---------------------------------------------------------------- [15]

## hub 清單裡的一個對話（真的格式，2026-12-17 David 電腦上 Antigravity、lsVersion 2.41.1；標題、路徑換成假的）。
## parent = "" → 玩家自己開的（rootConversationId = 自己、INTERACTIVE）；不然是 parent 那個對話的 run_workflow 開的 agent 工人。
static func _traj(cid: String, parent := "", agent := "image-generator") -> Dictionary:
	var m := {"workspaces": [], "createdAt": "2026-12-17T21:30:00Z", "initializationStateId": "init-" + cid, "rootConversationId": cid,
		"workspaceUris": [], "projectId": "p", "interactionMode": "INTERACTION_MODE_INTERACTIVE"}
	if parent != "":
		m.rootConversationId = parent
		m.interactionMode = "INTERACTION_MODE_NON_INTERACTIVE"
		m["agentScript"] = {"name": agent}
		m["sourceMetadata"] = {"tool": {"conversationId": parent, "stepIndex": 41, "toolCall": {"id": "call_1", "name": "run_workflow", "argumentsJson": "{}"}, "title": "t"}, "hideFromConversationList": true}
	return {"summary": "fake title", "stepCount": 4, "trajectoryId": "t-" + cid, "status": "CASCADE_RUN_STATUS_RUNNING", "trajectoryMetadata": m,
		"trajectoryType": "CORTEX_TRAJECTORY_TYPE_CASCADE"}


## 假的清單：{對話 id: 母對話 id（"" = 玩家開的）}。
static func _traj_list(rows: Dictionary) -> String:
	var out := {}
	for cid in rows:
		out[cid] = _traj(cid, String(rows[cid]))
	return JSON.stringify({"trajectorySummaries": out})


func _test_workflow_static() -> void:
	print("[15] workflow 工人：parse_trajectories、trajectory_is_sub、SUB_TOOLS、finish = 做完")
	var got := AntigravityUsage.parse_trajectories(_traj_list({"me": "", "w1": "me", "w2": "me"}))
	_check(got.ok and got.subs == {"me": false, "w1": true, "w2": true}, "真的格式：玩家開的不是、run_workflow 的工人是（%s）" % str(got.subs))
	_check(AntigravityUsage.parse_trajectories("{\"response\":" + _traj_list({"w": "p"}) + "}").subs == {"w": true}, "包一層 response 也認得")
	_check(AntigravityUsage.parse_trajectories("{\"trajectorySummaries\":{}}") == {"ok": true, "subs": {}}, "空的清單：看得懂、沒有對話")
	for junk in ["", "not json", "[]", "{\"code\":\"unauthenticated\"}", "<html>404</html>", "{\"trajectorySummaries\":[]}"]:
		_check(not AntigravityUsage.parse_trajectories(junk).ok, "看不懂「%s」→ ok false" % junk.left(24))
	_check(not AntigravityUsage.parse_trajectories(REAL_SUMMARY).ok, "額度的回覆不是清單")
	var is_sub := func(cid: String, meta: Dictionary, top := {}) -> bool:
		var t := {"trajectoryMetadata": meta}
		t.merge(top)
		return AntigravityUsage.trajectory_is_sub(cid, t)
	_check(not is_sub.call("a", {"rootConversationId": "a"}) and not is_sub.call("a", {}) and not AntigravityUsage.trajectory_is_sub("a", {}), "rootConversationId = 自己、什麼都沒寫：玩家開的")
	_check(is_sub.call("a", {"rootConversationId": "b"}), "rootConversationId 是別人：子代理")
	_check(is_sub.call("a", {"rootConversationId": "a", "agentScript": {"name": "research"}}), "agentScript.name：工人")
	_check(not is_sub.call("a", {"rootConversationId": "a", "agentScript": {}, "sourceMetadata": {"hideFromConversationList": true}}), "agentScript 空的、sourceMetadata 沒有 tool：不算")
	_check(is_sub.call("a", {"sourceMetadata": {"tool": {"conversationId": "b"}}}), "sourceMetadata.tool.conversationId：某個對話的工具開的")
	_check(is_sub.call("a", {"agentName": "image-generator"}) and is_sub.call("a", {"parentConversationId": "b"}) and is_sub.call("a", {"nestingDepth": 1})
		and is_sub.call("a", {}, {"agentName": "x"}) and not is_sub.call("a", {"agentName": "", "parentConversationId": "", "nestingDepth": 0}),
		"agentName／parentConversationId／nestingDepth > 0（放在哪一層都認）；空的、0 不算")
	_check(is_sub.call("a", {"rootConversationId": 5, "agentScript": "x", "sourceMetadata": [1]}) == false, "欄位型別不對：不當、不算")

	var p := func(s: String) -> Dictionary: return JSON.parse_string(s)
	_check("generate_image" in AntigravityUsage.SUB_TOOLS and "finish" in AntigravityUsage.SUB_TOOLS and not ("run_command" in AntigravityUsage.SUB_TOOLS), "SUB_TOOLS = generate_image、finish")
	var st := {"state": "idle", "pending": 0, "wait_kind": "", "wait_delay": 0.0, "park": false, "sub": 0}
	AntigravityUsage._apply_step(st, p.call(_user(0)))
	AntigravityUsage._apply_step(st, p.call(_plan(1, 1, 1, 1, ["update_focus", "read_file", "run_command"])))
	_check(int(st.sub) == 0 and st.state == "busy", "一般工具（read_file、run_command…）：不是工人")
	AntigravityUsage._apply_step(st, p.call(_plan(2, 1, 1, 1, ["generate_image"])))
	_check(int(st.sub) == 1 and st.state == "busy", "叫 generate_image：是工人，還在忙")
	AntigravityUsage._apply_step(st, p.call(_gen(3)))
	_check(st.state == "busy" and int(st.sub) == 1, "圖回來了：在忙；認定了不變回來")
	AntigravityUsage._apply_step(st, p.call(_plan(4, 1, 1, 1, ["finish"])))
	_check(st.state == "idle" and bool(st.done), "叫 finish：交差了 → 閒著")
	AntigravityUsage._apply_step(st, p.call(_gen(5)))
	_check(st.state == "idle" and int(st.pending) == 0, "finish 的結果回來：還是閒著（不用等 BUSY_STALE_SEC）")
	AntigravityUsage._apply_step(st, p.call(_plan(6, 1, 1, 1)))
	_check(st.state == "idle" and not bool(st.done), "後面的最後回覆：閒著")
	AntigravityUsage._apply_step(st, p.call(_plan(7, 1, 1, 1, ["finish"])))
	AntigravityUsage._apply_step(st, p.call(_user(8)))
	_check(st.state == "busy" and not bool(st.done), "finish 之後又有 USER_INPUT：在忙")
	AntigravityUsage._apply_step(st, p.call(_gen(9)))
	_check(st.state == "busy", "之後的 GENERIC 照舊算在忙")
	_check(AntigravityUsage.next_state("busy", p.call(_plan(3, 1, 1, 1, ["finish"]))) == "idle" and AntigravityUsage.next_state("idle", p.call(_plan(3, 1, 1, 1, ["generate_image"]))) == "busy",
		"next_state：finish → 閒著、generate_image → 在忙")


# ---------------------------------------------------------------- [16]

func _test_workflow_tools(home: String) -> void:
	print("[16] workflow 工人（沒有 hub，只看紀錄）：generate_image／finish → 小夥伴，不是 session")
	# 開場時：母對話跑著 run_workflow（它自己最後回覆寫完了：看起來閒著），一個工人已經在畫
	_put(_log_of(home, "parent"), _user(0) + _plan(1, 1, 1, 1, ["update_focus", "run_workflow"]) + _gen(2) + _gen(3, "RUNNING") + _plan(4, 1, 1, 1))
	_put(_log_of(home, "w-0"), _user(0) + _plan(1, 1, 1, 1, ["generate_image"]))
	var u := AntigravityUsage.new()
	_watch(u)
	var subs: Array = []
	var sess: Array = []
	u.subagents.connect(func(n: int) -> void: subs.append(n))
	u.sessions_changed.connect(func(n: int) -> void: sess.append(n))
	root.add_child(u)
	u.set_process(false)
	u.start(home)
	await process_frame
	_check(int(u._convs["w-0"].sub) == 1 and subs == [1] and sess.is_empty() and u.parallel_sessions() == 0 and u.state == "busy",
		"開場時就在畫的工人（第一行 USER_INPUT）：1 隻小夥伴、0 個 session、在忙（%s／%s）" % [subs, sess])
	# 再開 3 個：第一行 USER_INPUT 剛寫、還沒叫工具 → 沒有 hub 分不出來，先當 session
	for i in [1, 2, 3]:
		_put(_log_of(home, "w-%d" % i), _user(0))
	u.scan_now()
	_check(sess == [3] and subs == [1], "還沒叫任何工具（沒有 hub）：分不出來，先當 session（%s）" % [sess])
	# 第一則回覆叫 generate_image：同一輪 poll 就改——subagents、sessions_changed 一起發
	for i in [1, 2, 3]:
		_append(_log_of(home, "w-%d" % i), _plan(1, 1, 1, 1, ["generate_image"]))
	u.poll_now()
	_check(sess == [3, 0] and subs == [1, 4], "一叫 generate_image 那一輪就改：session 3 → 0、小夥伴 1 → 4（%s／%s）" % [sess, subs])
	_check(u.parallel_sessions() == 0 and u.session_count() == 0 and u.subagents_working() == 4, "4 個 workflow 工人：parallel_sessions 0、subagents_working 4（不會「4× FEAST!」）")
	var feast := AgentFeast.new()
	for n in sess:
		feast.set_sessions(n, 0.0)
	# 母對話被叫醒繼續做：1 個 session
	_append(_log_of(home, "parent"), _sys(5) + _plan(6, 1, 1, 1, ["read_file"]))
	u.poll_now()
	_check(sess.back() == 1 and u.parallel_sessions() == 1 and u.subagents_working() == 4, "母對話也在忙：1 個 session＋4 隻小夥伴（%s）" % [sess])
	# 工人交差：finish（有的後面還有一則最後回覆、有的沒有）
	_append(_log_of(home, "w-0"), _gen(2) + _plan(3, 1, 1, 1, ["finish"]))
	_append(_log_of(home, "w-1"), _gen(2) + _plan(3, 1, 1, 1, ["finish"]) + _gen(4))
	_append(_log_of(home, "w-2"), _gen(2) + _plan(3, 1, 1, 1, ["finish"]) + _gen(4) + _plan(5, 1, 1, 1))
	u.poll_now()
	_check(subs.back() == 1 and u.parallel_sessions() == 1, "3 個 finish 了（結果回來、有沒有最後回覆都一樣）：剩 1 隻，session 還是 1（%s）" % [subs])
	_append(_log_of(home, "w-3"), _gen(2) + _plan(3, 1, 1, 1, ["generate_image"]) + _gen(4) + _plan(5, 1, 1, 1))
	_append(_log_of(home, "parent"), _gen(7) + _plan(8, 1, 1, 1))
	u.poll_now()
	_check(subs.back() == 0 and sess.back() == 0 and u.state == "idle", "都做完：0、0、閒著（%s／%s）" % [subs, sess])
	_check(_tokens.size() >= 10, "工人的回覆照樣算硬幣（%d 則）" % _tokens.size())
	u.free()

	# 只叫 finish 的工人（research：前面都是 read_file）：沒有 hub 要到 finish 才認得出來，認出來同一輪就不算 session
	var home2 := home + "_fin"
	_mk(home2.path_join("brain"))
	var v := AntigravityUsage.new()
	var sess2: Array = []
	var subs2: Array = []
	v.sessions_changed.connect(func(n: int) -> void: sess2.append(n))
	v.subagents.connect(func(n: int) -> void: subs2.append(n))
	root.add_child(v)
	v.set_process(false)
	v.start(home2)
	await process_frame
	_put(_log_of(home2, "r-1"), _user(0) + _plan(1, 1, 1, 1, ["read_file"]) + _gen(2) + _plan(3, 1, 1, 1, ["finish"]) + _gen(4))
	v.scan_now()
	_check(sess2.is_empty() and subs2.is_empty() and int(v._convs["r-1"].sub) == 1 and v.state == "idle", "一口氣讀到 finish：從頭到尾不算 session（%s）" % [sess2])
	# 2 個玩家自己開的對話（一般工具）：2 個 session
	_put(_log_of(home2, "me-1"), _user(0) + _plan(1, 1, 1, 1, ["update_focus", "run_command"]))
	_put(_log_of(home2, "me-2"), _user(0) + _plan(1, 1, 1, 1, ["read_file", "write_file"]))
	v.scan_now()
	_check(sess2 == [2] and v.parallel_sessions() == 2 and v.subagents_working() == 0, "2 個玩家自己開的（run_command、read_file…）：2 個 session、0 隻小夥伴（%s）" % [sess2])
	# 被改寫（變短）：第一行、工具重看，還是認得
	_put(_log_of(home2, "w-x"), _user(0) + _plan(1, 1, 1, 1, ["generate_image"]) + _gen(2) + _plan(3, 1, 1, 1, ["read_file"]))
	v.scan_now()
	_check(subs2 == [1] and sess2 == [2], "工人：1 隻（%s）" % [subs2])
	_put(_log_of(home2, "w-x"), _user(0) + _plan(1, 1, 1, 1, ["generate_image"]))
	v.poll_now()
	_check(int(v._convs["w-x"].sub) == 1 and v.subagents_working() == 1 and v.parallel_sessions() == 2, "紀錄被改寫：重讀後還是工人")
	v.free()


# ---------------------------------------------------------------- [17]

func _test_workflow_hub(home: String) -> void:
	print("[17] workflow 工人（假 hub 的對話清單）：只叫 read_file 的工人也認得、剛出現不閃、問到就不再問")
	_put(_log_of(home, "me"), _user(0) + _plan(1, 1, 1, 1, ["update_focus", "run_workflow"]))   # 開場時玩家的對話在忙
	var fake := FakeHub.new()
	root.add_child(fake)
	fake.listen()
	fake.body = _summary(Time.get_unix_time_from_system(), 0.62, 0.86)
	fake.traj = _traj_list({"me": ""})
	var live := fake.write_hub(home)
	var u := AntigravityUsage.new()
	u.hub_timeout = 1.0
	var subs: Array = []
	var sess: Array = []
	u.subagents.connect(func(n: int) -> void: subs.append(n))
	u.sessions_changed.connect(func(n: int) -> void: sess.append(n))
	root.add_child(u)
	u.set_process(false)   # 測試自己叫 poll
	u.start(home)
	_check(sess == [1], "開場：玩家的對話在忙 → 1（hub 還沒通也照算，開場就有的不等）")
	var trajs := func() -> int: return fake.reqs.filter(func(q): return String(q[0]).contains("GetAllCascadeTrajectories")).size()
	var ok: bool = await _until(func(): return u._hub_ok == live, 5.0)
	_check(ok and trajs.call() == 0, "額度那邊問通了才知道哪份 hub 活著；之前不問清單")
	u.poll_now()
	ok = await _until(func(): return int(u._convs["me"].hub) == 0, 5.0)
	var r: Array = fake.reqs.back()
	_check(ok and trajs.call() == 1 and String(r[0]) == "POST %s HTTP/1.1" % AntigravityUsage.TRAJ_RPC and r[1].get("x-codeium-csrf-token") == fake.token and r[2] == "{}",
		"有在忙、還不知道是誰的對話：問一次清單（POST GetAllCascadeTrajectories、body {}、csrf token）")
	_check(sess == [1] and subs.is_empty(), "清單說是玩家開的：照算 1 個 session")
	u._meta_next = 0.0
	for i in 3:
		u.poll_now()
		await process_frame
	_check(trajs.call() == 1 and not u._meta_busy, "問到了就不再問")

	# 4 個 research 工人（只叫 read_file：紀錄上跟玩家的對話一模一樣），清單裡還沒有第 4 個
	fake.traj = _traj_list({"me": "", "r-0": "me", "r-1": "me", "r-2": "me"})
	for i in 4:
		_put(_log_of(home, "r-%d" % i), _user(0) + _plan(1, 1, 1, 1, ["read_file"]))
	u.scan_now()
	_check(sess == [1] and u.session_count() == 1, "剛出現、hub 還沒說它們是誰：先不算 session（牌子不閃）（%s）" % [sess])
	ok = await _until(func(): return int(u._convs["r-0"].hub) == 1, 5.0)
	_check(ok and int(u._convs["r-1"].hub) == 1 and int(u._convs["r-2"].hub) == 1 and int(u._convs["r-3"].hub) == -1, "清單回來：3 個是工人；第 4 個清單裡還沒有")
	_check(subs == [3] and sess == [1] and u.subagents_working() == 3 and u.parallel_sessions() == 1, "回話的那一下就發：3 隻小夥伴、session 還是 1（%s／%s）" % [subs, sess])
	_check(float(u._convs["r-3"].meta_at) > Time.get_unix_time_from_system(), "清單裡沒有的：晚點再問")
	var now := Time.get_unix_time_from_system()
	_check(u.session_count(now + AntigravityUsage.META_HOLD_SEC + 0.1) == 2, "一直沒問到（超過 META_HOLD_SEC）：不再等，照紀錄算 session")
	fake.traj = _traj_list({"me": "", "r-0": "me", "r-1": "me", "r-2": "me", "r-3": "me"})
	u._convs["r-3"].meta_at = 0.0
	u._meta_next = 0.0
	u.poll_now()
	ok = await _until(func(): return int(u._convs["r-3"].hub) == 1, 5.0)
	_check(ok and subs == [3, 4] and sess == [1] and u.parallel_sessions() == 1, "再問：第 4 個也是工人 → 4 隻小夥伴、1 個 session，從頭到尾沒有「4× FEAST!」（%s／%s）" % [subs, sess])
	_check(fake.reqs.all(func(q): return String(q[0]).contains("RetrieveUserQuotaSummary") or String(q[0]).contains("GetAllCascadeTrajectories")), "只叫過這兩個唯讀的 RPC")

	# 看不懂的回覆：不改、過 META_FAIL_SEC 再試；照紀錄認（generate_image 一樣馬上認得）
	fake.traj = "{\"code\":\"unknown\"}"
	var n: int = trajs.call()
	_put(_log_of(home, "x-1"), _user(0) + _plan(1, 1, 1, 1, ["read_file"]))
	u._meta_next = 0.0
	u.scan_now()
	ok = await _until(func(): return trajs.call() > n and not u._meta_busy, 5.0)
	_check(ok and int(u._convs["x-1"].hub) == -1 and u._meta_next > Time.get_unix_time_from_system() + AntigravityUsage.META_FAIL_SEC - 5.0, "清單看不懂：不認、%d 秒後再試" % int(AntigravityUsage.META_FAIL_SEC))
	n = trajs.call()
	for i in 3:
		u.poll_now()
		await process_frame
	_check(trajs.call() == n, "這段時間不再問（不洗 hub）")
	_append(_log_of(home, "x-1"), _gen(2) + _plan(3, 1, 1, 1, ["generate_image"]))
	u.poll_now()
	_check(int(u._convs["x-1"].sub) == 1 and u._is_sub(u._convs["x-1"]) and u.subagents_working() == mini(5, Chicks.MAX) and u.session_count(now + 60.0) == 1,
		"hub 沒說，紀錄裡叫了 generate_image：照樣認成工人（小夥伴最多 %d 隻）（%s）" % [Chicks.MAX, subs])
	# hub 關了（_hub_ok 空的）：不問、不等
	u._hub_ok = ""
	u._meta_next = 0.0
	_put(_log_of(home, "me-2"), _user(0) + _plan(1, 1, 1, 1, ["run_command"]))
	u.scan_now()
	await process_frame
	_check(trajs.call() == n and sess.back() == 2, "hub 不通：不問清單、新的對話馬上照紀錄算（2 個 session）（%s）" % [sess])
	u.free()
	fake.close()
	fake.free()


# ---------------------------------------------------------------- [18]

func _test_bg_running_and_badge(home: String) -> void:
	print("[18] bg_running (GENERIC RUNNING keeps busy across text reply) + UsageBar agent badge")
	_mk(home.path_join("brain"))
	var u := AntigravityUsage.new()
	root.add_child(u)
	u.set_process(false)
	u.start(home)
	await process_frame
	# run_command backgrounds -> GENERIC status=RUNNING -> text-only PLANNER_RESPONSE -> stays busy until SYSTEM_MESSAGE + final reply
	var logp := _log_of(home, "bg-1")
	_put(logp, _user(0) + _plan(1, 5000, 10000, 200, ["run_command"]) + _gen(2, "RUNNING") + _plan(3, 1000, 10000, 100))
	u.scan_now()
	_check(u.state == "busy" and bool(u._convs["bg-1"].bg_running), "GENERIC RUNNING 後發純文字等通知：維持 busy（不斷連吃）")
	_append(logp, _sys(4) + _plan(5, 1000, 10000, 100))
	u.poll_now()
	_check(u.state == "idle" and not bool(u._convs["bg-1"].bg_running), "SYSTEM_MESSAGE 叫醒並回完最終回覆後才回 idle")
	u.free()
	# UsageBar circular brand-colored agent badge marks
	_check(UsageBar.agent_badge_text("claude", "Claude") == "C", "badge claude -> C")
	_check(UsageBar.agent_badge_text("antigravity", "Antigravity") == "A", "badge antigravity -> A")
	_check(UsageBar.agent_badge_text("codex", "Codex") == ">_", "badge codex -> >_")
	_check(UsageBar.agent_badge_text("grok", "Grok Build") == "G", "badge grok -> G")
