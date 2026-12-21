extends SceneTree
## Grok 那隻雞的資料來源（GrokUsage）headless 測試：全部在暫存目錄的假 Grok 資料夾，不碰玩家的 ~/.grok。
## 檔案格式照 xai-org/grok-build（2026-09-29）：logs/unified.jsonl 的 inference_done／billing 行、sessions/<cwd>/<sid>/events.jsonl、
## usage.json、summary.json、active_sessions.json。
##   godot --headless --path godot -s res://tests/test_grok.gd
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。

var _fails := 0
var _tokens: Array = []
var _order: Array = []     # "r"（reply）/ "t"（tokens）的順序
var _states: Array = []
var _limits: Array = []


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	_run()


func _run() -> void:
	var tmp := OS.get_user_data_dir().path_join("test_grok")
	if DirAccess.dir_exists_absolute(tmp):
		OS.move_to_trash(tmp)
	var now := Time.get_unix_time_from_system()
	_test_iso()
	_test_detect(tmp.path_join("d"))
	await _test_log(tmp.path_join("a"), now)
	await _test_sessions(tmp.path_join("b"), now)
	await _test_billing_kinds(tmp.path_join("c"), now)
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


static func _ts(t: float) -> String:
	var ms := int(round(fmod(t, 1.0) * 1000.0)) % 1000
	return Time.get_datetime_string_from_unix_time(int(t), false) + ".%03dZ" % ms


## unified.jsonl 一行（欄位順序同 Grok：ts 第一個）。
static func _log(t: float, msg: String, ctx: Dictionary, sid := "") -> String:
	var parts := ["\"ts\":\"%s\"" % _ts(t), "\"src\":\"shell\"", "\"pid\":4242", "\"ver\":\"1.0.7\"", "\"lvl\":\"info\""]
	if sid != "":
		parts.append("\"sid\":\"%s\"" % sid)
	parts.append("\"msg\":%s" % JSON.stringify(msg))
	parts.append("\"ctx\":%s" % JSON.stringify(ctx))
	return "{" + ",".join(parts) + "}\n"


static func _infer(t: float, sid: String, prompt: int, completion: int, cached := 0) -> String:
	return _log(t, GrokUsage.MSG_INFER, {"loop_index": 0, "model_elapsed_ms": 900, "prompt_tokens": prompt,
		"cached_prompt_tokens": cached, "completion_tokens": completion, "reasoning_tokens": 40, "tokens_per_sec": 80.5}, sid)


static func _bill(t: float, pct: float, end: float, kind := "USAGE_PERIOD_TYPE_WEEKLY", extra := {}, on_demand := false) -> String:
	var cfg := {"creditUsagePercent": pct, "currentPeriod": {"type": kind, "start": _ts(end - 7 * 86400.0), "end": _ts(end)},
		"onDemandCap": {}, "historyLen": 3}
	cfg.merge(extra, true)
	return _log(t, GrokUsage.MSG_BILLING, {"config": cfg, "onDemandEnabled": on_demand, "subscriptionTier": "supergrok"})


static func _ev(t: float, type: String, extra := {}) -> String:
	var d := {"ts": _ts(t), "type": type}
	d.merge(extra)
	return JSON.stringify(d) + "\n"


func _watch(u: GrokUsage) -> void:
	_tokens.clear()
	_order.clear()
	_states.clear()
	_limits.clear()
	u.tokens.connect(func(n: int) -> void:
		_tokens.append(n)
		_order.append("t"))
	u.reply.connect(func() -> void: _order.append("r"))
	u.state_changed.connect(func(s: String) -> void: _states.append(s))
	u.limits_changed.connect(func(s: Dictionary, l: Dictionary, r: bool) -> void: _limits.append({"short": s, "long": l, "reached": r}))


static func _sum(a: Array) -> int:
	var s := 0
	for x in a:
		s += int(x)
	return s


# ---------------------------------------------------------------- tests

func _test_iso() -> void:
	print("iso_to_unix")
	_check(GrokUsage.iso_to_unix("2026-12-01T00:00:00Z") == 1796083200.0, "Z")
	_check(GrokUsage.iso_to_unix("2026-12-01T08:00:00+08:00") == 1796083200.0, "+08:00 換成 UTC")
	_check(GrokUsage.iso_to_unix("2026-11-30T19:00:00-05:00") == 1796083200.0, "-05:00 換成 UTC")
	_check(absf(GrokUsage.iso_to_unix("2026-12-01T00:00:00.250Z") - 1796083200.25) < 0.001, "毫秒")
	_check(GrokUsage.iso_to_unix("garbage") == 0.0, "看不懂回 0")
	print("line parsing (compact like serde, or with spaces)")
	_check(GrokUsage._next_state("idle", "{\"ts\":\"2026-11-26T10:00:00.000Z\",\"type\":\"turn_started\",\"turn_number\":1}") == "busy", "緊湊格式")
	_check(GrokUsage._next_state("busy", "{\"ts\": \"2026-11-26T10:00:00.000Z\", \"type\": \"permission_requested\"}") == "waiting", "冒號後有空白也認得")
	_check(GrokUsage._next_state("busy", "{\"ts\":\"x\",\"type\":\"mcp_health_check\"}") == "busy", "不認得的種類：不變")
	_check(GrokUsage._ts_of("{\"ts\": \"2026-11-26T10:00:00.000Z\", \"src\": \"shell\"}") == "2026-11-26T10:00:00.000Z", "ts 有空白也認得")


func _test_detect(home: String) -> void:
	print("detected")
	_check(not GrokUsage.detected(home), "沒有資料夾：沒有 Grok")
	_mk(home.path_join("sessions"))
	_check(GrokUsage.detected(home), "有 sessions/：有 Grok")


## 日誌：開場前的不算、額度用最後一次的；新的 inference_done 變硬幣（prompt + completion）；半行等下次；砍檔後不重算。
func _test_log(home: String, now: float) -> void:
	print("unified.jsonl: coins, billing, trim")
	var log := home.path_join("logs/unified.jsonl")
	var end := now + 2.5 * 86400.0
	var old := _infer(now - 300.0, "s-old", 50000, 2000) + _log(now - 250.0, "pager.render", {"frame": 1}) + _bill(now - 200.0, 42.0, end)
	_put(log, old)
	var u := GrokUsage.new()
	_watch(u)
	root.add_child(u)
	u.start(home)
	await process_frame
	_check(_tokens.is_empty(), "開場前的 inference 不變硬幣")
	_check(_limits.size() == 1 and _limits[0].short.is_empty() and is_equal_approx(float(_limits[0].long.pct), 42.0), "額度用日誌裡最後一次的：42%%，當 long（%s）" % str(_limits))
	_check(not _limits.is_empty() and int(_limits[0].long.minutes) == GrokUsage.WEEK_MIN and absf(float(_limits[0].long.resets_at) - end) < 1.0, "每週、重置時間 = currentPeriod.end")
	_check(u.state == "idle", "沒有 session：閒著")

	_append(log, _infer(now + 1.0, "s1", 12000, 800, 9000) + _infer(now + 2.0, "s1", 13000, 300))
	u.poll_now()
	_check(_tokens == [12800, 13300], "inference_done → 硬幣 = prompt（含快取）+ completion（%s）" % str(_tokens))
	_check(_order == ["r", "t", "r", "t"], "每次先 reply 再 tokens（%s）" % str(_order))

	var half := _infer(now + 3.0, "s1", 1000, 100)
	_append(log, half.substr(0, 40))
	u.poll_now()
	_check(_tokens.size() == 2, "半行：先不算")
	_append(log, half.substr(40))
	u.poll_now()
	_check(_tokens.size() == 3 and int(_tokens[2]) == 1100, "補完那行才算")

	_append(log, _bill(now + 4.0, 100.0, end))
	u.poll_now()
	_check(not _limits.is_empty() and bool(_limits[-1].reached), "100%、沒開 on-demand、沒預付：用完（睡）")

	# Grok 砍檔：留後面一半（都讀過了）＋ 新的一行
	var keep := _infer(now + 2.0, "s1", 13000, 300) + half + _bill(now + 4.0, 100.0, end)
	_put(log, keep + _infer(now + 5.0, "s1", 2000, 20))
	u.poll_now()
	_check(_tokens.size() == 4 and int(_tokens[3]) == 2020, "砍檔後：讀過的不重算，只算新的（%s）" % str(_tokens))
	_append(log, _infer(now + 6.0, "s1", 3000, 30))
	u.poll_now()
	_check(_tokens.size() == 5 and int(_tokens[4]) == 3030, "砍檔後照常往下讀")
	u.free()


## session：開場時在忙的看得出來；新 session 從頭讀；busy／waiting／idle；usage.json 備援；子代理不重算；程式關了不留「?」。
func _test_sessions(home: String, now: float) -> void:
	print("sessions: state, usage.json backup, subagents, dead pid")
	var cwd := home.path_join("sessions/C%3A%5Cproj")
	var s0 := cwd.path_join("019a-old")
	_put(s0.path_join("events.jsonl"), _ev(now - 100.0, "turn_started", {"session_id": "019a-old", "turn_number": 4}) + _ev(now - 90.0, "turn_ended", {"outcome": "completed"})
		+ _ev(now - 5.0, "turn_started", {"session_id": "019a-old", "turn_number": 5}) + _ev(now - 4.0, "tool_started", {"tool_name": "bash"}))
	_put(s0.path_join("usage.json"), JSON.stringify({"sessionId": "019a-old", "session": {"totalTokens": 500000}}))
	_put(s0.path_join("summary.json"), JSON.stringify({"info": {"id": "019a-old"}, "parent_session_id": null}))
	var u := GrokUsage.new()
	_watch(u)
	root.add_child(u)
	u.start(home)
	await process_frame
	_check(u.state == "busy", "開場時那個 session 在跑一輪：在忙（%s）" % u.state)
	_check(_limits.is_empty(), "沒有日誌：沒血條")

	_append(s0.path_join("events.jsonl"), _ev(now + 1.0, "turn_ended", {"outcome": "completed"}))
	_put(s0.path_join("usage.json"), JSON.stringify({"sessionId": "019a-old", "session": {"totalTokens": 530000}}))
	u.poll_now()
	u.scan_now()
	_check(u.state == "idle", "turn_ended：閒著")
	_check(_tokens == [30000], "日誌沒寫到：一輪結束照 usage.json 補 30000（開場前的 500000 不算）（%s）" % str(_tokens))

	var s1 := cwd.path_join("019b-new")
	_put(s1.path_join("events.jsonl"), _ev(now + 2.0, "turn_started", {"session_id": "019b-new", "turn_number": 1}))
	_put(s1.path_join("summary.json"), JSON.stringify({"info": {"id": "019b-new"}}))
	u.scan_now()
	u.poll_now()
	_check(u.state == "busy", "新開的 session：從頭讀，在忙")
	_append(s1.path_join("events.jsonl"), _ev(now + 3.0, "permission_requested", {"tool_name": "bash"}))
	u.poll_now()
	_check(u.state == "waiting", "permission_requested：等你（「?」）")
	_append(s1.path_join("events.jsonl"), _ev(now + 4.0, "permission_resolved", {"tool_name": "bash", "decision": "allow", "wait_ms": 900}))
	u.poll_now()
	_check(u.state == "busy", "permission_resolved：又在忙")

	# 日誌有寫到的一輪：usage.json 一樣多 → 不重算
	_append(home.path_join("logs/unified.jsonl"), _infer(now + 5.0, "019b-new", 40000, 1000))
	u.poll_now()
	_check(_tokens.size() == 2 and int(_tokens[1]) == 41000, "日誌的硬幣（%s）" % str(_tokens))
	_append(s1.path_join("events.jsonl"), _ev(now + 6.0, "turn_ended", {"outcome": "completed"}))
	_put(s1.path_join("usage.json"), JSON.stringify({"sessionId": "019b-new", "session": {"totalTokens": 41000}}))
	u.poll_now()
	u.scan_now()
	_check(_tokens.size() == 2, "日誌算過的，一輪結束不再補（%s）" % str(_tokens))

	# 子代理：自己的 usage.json 長了，可是母 session 已經算進去 → 不補
	var sub := cwd.path_join("019c-sub")
	_put(sub.path_join("summary.json"), JSON.stringify({"info": {"id": "019c-sub"}, "parent_session_id": "019b-new", "session_kind": "subagent"}))
	_put(sub.path_join("events.jsonl"), _ev(now + 7.0, "turn_started", {"session_id": "019c-sub"}) + _ev(now + 8.0, "turn_ended", {"outcome": "completed"}))
	_put(sub.path_join("usage.json"), JSON.stringify({"session": {"totalTokens": 9000}}))
	u.scan_now()
	u.poll_now()
	_check(_tokens.size() == 2, "子代理的 usage.json 不重算（%s）" % str(_tokens))

	# 等你核准時把 grok 關了：active_sessions 裡看過它、後來不在了 → 不留「?」（不看 pid：Windows 上 Godot 認不得別人的 pid）
	_append(s1.path_join("events.jsonl"), _ev(now + 9.0, "turn_started", {"session_id": "019b-new"}) + _ev(now + 10.0, "permission_requested", {"tool_name": "edit"}))
	u.poll_now()
	_check(u.state == "waiting", "又在等你（還沒有 active_sessions.json：照樣算）")
	_put(home.path_join("active_sessions.json"), JSON.stringify([{"session_id": "019b-new", "pid": 31684, "cwd": "C:\\proj", "opened_at": _ts(now)}]))
	u.scan_now()
	u.poll_now()
	_check(u.state == "waiting", "在 active_sessions 裡：等你（pid 認不認得都一樣）")
	_put(home.path_join("active_sessions.json"), "[]")
	u.scan_now()
	u.poll_now()
	_check(u.state == "idle", "從 active_sessions 拿掉了（grok 關了）：閒著（%s）" % u.state)
	u.free()


## 額度的幾種：每月、重置過了、100% 但開了 on-demand／有預付、沒有包含額度的。
func _test_billing_kinds(home: String, now: float) -> void:
	print("billing: monthly, reset passed, on-demand / prepaid, no allowance")
	var log := home.path_join("logs/unified.jsonl")
	_put(log, _bill(now - 10.0, 61.0, now + 9 * 86400.0, "USAGE_PERIOD_TYPE_MONTHLY"))
	var u := GrokUsage.new()
	_watch(u)
	root.add_child(u)
	u.start(home)
	await process_frame
	_check(not _limits.is_empty() and int(_limits[-1].long.minutes) == GrokUsage.MONTH_MIN, "每月的額度")
	_check(CoopHen._window_title("Grok", _limits[-1].long) == "Grok monthly", "提示寫 monthly")
	_append(log, _bill(now + 1.0, 100.0, now + 9 * 86400.0, "USAGE_PERIOD_TYPE_WEEKLY", {}, true))
	u.poll_now()
	_check(is_equal_approx(float(_limits[-1].long.pct), 100.0) and not bool(_limits[-1].reached), "100% 但開了 on-demand：不算用完")
	_append(log, _bill(now + 2.0, 100.0, now + 9 * 86400.0, "USAGE_PERIOD_TYPE_WEEKLY", {"prepaidBalance": {"val": "2500"}}))
	u.poll_now()
	_check(not bool(_limits[-1].reached), "100% 但還有預付餘額：不算用完")
	_append(log, _bill(now + 3.0, 100.0, now - 1.0))
	u.poll_now()
	_check(is_equal_approx(float(_limits[-1].long.pct), 0.0) and not bool(_limits[-1].reached), "重置時間過了、Grok 還沒再問：先當 0%（醒來）")
	var n := _limits.size()
	_append(log, _log(now + 4.0, GrokUsage.MSG_BILLING, {"config": {"prepaidBalance": {"val": "900"}, "historyLen": 0}, "onDemandEnabled": false}))
	u.poll_now()
	_check(_limits.size() == n, "沒有包含額度（只有預付）：不動血條")
	u.free()
