extends SceneTree
## 大餐（AgentFeast 偵測 + FeastBadge 牌子 + 各家資料來源的 sessions_changed）headless 測試。
## 2026-12-17 David：大餐 = 同一個 agent 同時開了 N 個 session（一隻寵物一塊牌子），不再是好幾個不同的 agent 同時在吃。
##   godot --headless --path godot -s res://tests/test_feast.gd
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。資料全部在暫存目錄的假資料夾，不碰玩家的 ~/.claude、~/.codex、~/.grok、Antigravity。

const G := AgentFeast.DROP_GRACE_SEC

var _fails := 0
var _events: Array = []
var _tmp := ""


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_tmp = OS.get_user_data_dir().path_join("test_feast")
	if DirAccess.dir_exists_absolute(_tmp):
		OS.move_to_trash(_tmp)
	DirAccess.make_dir_recursive_absolute(_tmp)
	_test_single_session()
	_test_rise_is_immediate()
	_test_drop_grace()
	_test_flicker()
	_test_cascade_and_partial_recover()
	_test_reset_and_edges()
	await _test_claude_sessions(_tmp.path_join("claude"))
	await _test_codex_sessions(_tmp.path_join("codex"))
	await _test_grok_sessions(_tmp.path_join("grok"))
	await _test_antigravity_sessions(_tmp.path_join("ag"))
	await _test_antigravity_workflow(_tmp.path_join("ag_wf"))
	await _test_badge()
	await _test_badge_wired()
	await _test_coop_badge(_tmp.path_join("coop"))
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


# ---------------------------------------------------------------- helpers

func _watch(f: AgentFeast) -> void:
	_events.clear()
	f.started.connect(func(n: int) -> void: _events.append(["start", n]))
	f.changed.connect(func(n: int, prev: int) -> void: _events.append(["change", n, prev]))
	f.ended.connect(func(peak: int, sec: float) -> void: _events.append(["end", peak, snappedf(sec, 0.01)]))


func _put(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _append(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.READ_WRITE) if FileAccess.file_exists(path) else FileAccess.open(path, FileAccess.WRITE)
	f.seek_end()
	f.store_string(text)
	f.close()


# ---------------------------------------------------------------- AgentFeast（一隻寵物一個）

func _test_single_session() -> void:
	print("one session never feasts")
	var f := AgentFeast.new()
	_watch(f)
	var t := 100.0
	for i in 200:   # 一個 session 忙、閒、忙…（連吃再高也一樣）
		f.set_sessions(i % 2, t)
		f.update(t)
		t += 0.5
	f.update(t + G + 1.0)
	_check(not f.feasting() and f.count == 0 and _events.is_empty(), "只有一個 session 來來回回：不開大餐（%s）" % [_events])


func _test_rise_is_immediate() -> void:
	print("rises take effect immediately")
	var f := AgentFeast.new()
	_watch(f)
	f.set_sessions(1, 10.0)
	_check(not f.feasting(), "1 個：還沒")
	f.set_sessions(2, 10.5)
	_check(f.feasting() and f.count == 2 and _events == [["start", 2]], "1 → 2：馬上 2× 大餐，不用等（%s）" % [_events])
	_check(f.peak == 2 and f.feasts == 1 and is_equal_approx(f.started_at, 10.5), "peak 2、第 1 場、開始時間")
	f.set_sessions(3, 11.0)
	_check(f.count == 3 and f.peak == 3 and _events == [["start", 2], ["change", 3, 2]], "2 → 3：馬上升級（%s）" % [_events])
	f.set_sessions(4, 11.0)
	_check(f.count == 4 and f.best == 4 and not f.holding(), "3 → 4：4×、best 4")
	var g := AgentFeast.new()
	_watch(g)
	g.set_sessions(3, 0.0)
	_check(g.count == 3 and _events == [["start", 3]], "一開場就 3 個：直接 3×")


func _test_drop_grace() -> void:
	print("drops wait ~5 s (grace cooldown)")
	_check(is_equal_approx(G, 5.0), "DROP_GRACE_SEC = 5 秒")
	var f := AgentFeast.new()
	_watch(f)
	f.set_sessions(3, 0.0)
	f.set_sessions(2, 10.0)   # 3 → 2
	_check(f.count == 3 and f.sessions == 2 and f.holding() and _events.size() == 1, "3 → 2：先撐著，牌子還是 3×")
	f.update(10.0 + G - 0.1)
	_check(f.count == 3 and _events.size() == 1, "4.9 秒：還是 3×")
	f.update(10.0 + G)
	_check(f.count == 2 and not f.holding() and _events.back() == ["change", 2, 3], "滿 5 秒：降成 2×（%s）" % [_events.back()])
	_check(f.peak == 3, "peak 留 3")
	f.set_sessions(1, 20.0)   # 2 → 1
	f.update(20.0 + G - 0.1)
	_check(f.feasting() and f.count == 2, "2 → 1：撐著的 5 秒內牌子還在")
	f.update(20.0 + G)
	_check(not f.feasting() and f.count == 0 and _events.back() == ["end", 3, snappedf(20.0 + G, 0.01)], "滿 5 秒：大餐結束（peak 3、%.0f 秒）（%s）" % [20.0 + G, _events.back()])
	_check(is_equal_approx(f.last_duration, 20.0 + G) and f.duration(99.0) == 0.0 and f.started_at < 0.0, "last_duration 記著、沒在大餐 duration 0")
	f.update(500.0)
	_check(_events.size() == 3, "結束之後不會再發 ended")
	f.set_sessions(2, 600.0)
	_check(f.count == 2 and f.peak == 2 and f.feasts == 2 and f.best == 3, "下一場：peak 從 2 重算、第 2 場、best 留 3")
	_check(is_equal_approx(f.duration(602.5), 2.5), "這一場吃了 2.5 秒")


func _test_flicker() -> void:
	print("rapid consecutive turns do not flicker the badge")
	var f := AgentFeast.new()
	_watch(f)
	f.set_sessions(2, 0.0)
	var t := 1.0
	for i in 20:   # 其中一個 session 每一輪之間閒 2 秒又忙
		f.set_sessions(1, t)
		f.update(t + 1.0)
		f.update(t + 2.0)
		f.set_sessions(2, t + 2.0)
		f.update(t + 3.0)
		t += 8.0
	f.update(t + 100.0)
	_check(f.count == 2 and _events == [["start", 2]], "2 → 1 → 2（5 秒內回來）20 次：只有一開始的 start，沒有收、沒有再彈（%s）" % [_events])
	_check(not f.holding(), "回來了：不再等著降")
	f.set_sessions(3, t)
	f.set_sessions(2, t + 1.0)
	f.set_sessions(3, t + 2.0)
	f.update(t + 60.0)
	_check(f.count == 3 and _events == [["start", 2], ["change", 3, 2]], "3 → 2 → 3：一直是 3×（%s）" % [_events])


func _test_cascade_and_partial_recover() -> void:
	print("cascading drops restart the cooldown; partial recovery lands on the current count")
	var f := AgentFeast.new()
	_watch(f)
	f.set_sessions(3, 0.0)
	f.set_sessions(2, 10.0)
	f.set_sessions(1, 14.0)   # 還在撐的時候又掉：從 14 重算
	f.update(10.0 + G + 0.5)
	_check(f.count == 3, "3 → 2 → 1：第二次掉重算 5 秒，15.5 還是 3×")
	f.update(14.0 + G)
	_check(f.count == 0 and _events == [["start", 3], ["end", 3, snappedf(14.0 + G, 0.01)]], "19：直接結束（不先閃一下 2×）（%s）" % [_events])
	var g := AgentFeast.new()
	_watch(g)
	g.set_sessions(3, 0.0)
	g.set_sessions(1, 10.0)
	g.set_sessions(2, 12.0)   # 回來一個（還是比牌子上的少）
	_check(g.count == 3 and g.holding(), "3 → 1 → 2：還在撐")
	g.update(10.0 + G)
	_check(g.count == 2 and _events == [["start", 3], ["change", 2, 3]], "撐完：降到現在的 2×，不結束（%s）" % [_events])


func _test_reset_and_edges() -> void:
	print("reset + edges")
	var f := AgentFeast.new()
	_watch(f)
	f.set_sessions(-3, 0.0)
	f.set_sessions(0, 0.0)
	_check(f.sessions == 0 and _events.is_empty(), "負的當 0")
	f.set_sessions(2, 1.0)
	f.reset(2.0)
	_check(not f.feasting() and f.sessions == 0 and not f.holding() and _events.back() == ["end", 2, 1.0], "reset（換一家跟、收掉）：馬上結束，不撐 5 秒（%s）" % [_events.back()])
	f.reset(3.0)
	_check(_events.size() == 2, "沒在大餐 reset：不發訊號")
	f.grace_sec = 1.0
	f.set_sessions(2, 10.0)
	f.set_sessions(0, 11.0)
	f.update(11.9)
	_check(f.feasting(), "grace_sec 可以調：1 秒內還在")
	f.update(12.0)
	_check(not f.feasting(), "1 秒到：結束")


# ---------------------------------------------------------------- sessions_changed：四家各自數「同時開了幾個 session」

static func _sid(i: int) -> String:
	return "00000000-0000-4000-8000-%012d" % i


func _status_file(root_dir: String, pid: int, status: String, sid: String, at_ms: int) -> void:
	_put(root_dir.path_join("sessions/%d.json" % pid), JSON.stringify({"pid": pid, "sessionId": sid, "status": status, "statusUpdatedAt": at_ms, "cwd": "C:/proj", "kind": "interactive"}))


static func _user_line(sid: String) -> String:
	return JSON.stringify({"type": "user", "sessionId": sid, "message": {"role": "user", "content": "go"}}) + "\n"


static func _done_line(sid: String, id: String) -> String:
	return JSON.stringify({"type": "assistant", "sessionId": sid, "requestId": "r-" + id, "timestamp": "2026-12-17T10:00:00.000Z",
		"message": {"id": id, "model": "claude-x", "stop_reason": "end_turn", "content": [{"type": "text", "text": "done"}], "usage": {"input_tokens": 10, "output_tokens": 5}}}) + "\n"


func _test_claude_sessions(dir: String) -> void:
	print("Claude: sessions/<pid>.json (busy + waiting) + headless claude -p, subagents not counted")
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	var a := _sid(1)
	var b := _sid(2)
	var c := _sid(3)
	var proj := dir.path_join("projects/c--proj")
	_put(proj.path_join("old.jsonl"), _user_line("old"))   # 開場前的舊紀錄：不算
	var src := ClaudeSource.new()
	var seen: Array = []
	src.sessions_changed.connect(func(n: int) -> void: seen.append(n))
	root.add_child(src)
	src.set_process(false)   # 測試自己叫 poll（不讓 0.5 秒那輪插進來）
	src.start(dir)
	await process_frame
	_check(src.has_signal("sessions_changed") and src.parallel_sessions() == 0 and seen.is_empty(), "開場沒有 session：0、不發")

	_status_file(dir, 1001, "busy", a, now_ms)
	src._poll_status()
	_check(seen == [1] and src.parallel_sessions() == 1, "一個在忙：1（%s）" % [seen])
	_status_file(dir, 1002, "waiting", b, now_ms)
	_status_file(dir, 1003, "idle", c, now_ms)
	src._poll_status()
	_check(seen == [1, 2], "再一個在等你（waiting 也算）、一個閒著（不算）：2（%s）" % [seen])
	_check(src._status.session_count() == 2 and src._status.has_sid(c) and not src._status.has_sid("nope"), "ClaudeStatus.session_count() = 2；has_sid 認得閒著的那個")

	# 子 agent：a 開了兩個子 agent，各自在寫紀錄 → 還是 2（子 agent 是小雞，不是另一個 session）
	_put(proj.path_join(a + ".jsonl"), _user_line(a))
	_put(proj.path_join(a).path_join("subagents/agent-x1.jsonl"), _user_line(a))
	_put(proj.path_join(a).path_join("subagents/agent-x2.jsonl"), _user_line(a))
	src._watcher.poll(0.0)
	src._poll_status()
	_check(src._watcher.hot_paths().size() == 3, "watcher 看到 3 個正在寫的紀錄檔（a 自己的＋2 個子 agent）")
	_check(seen == [1, 2] and src.parallel_sessions() == 2, "子 agent 的紀錄、已經有狀態檔的 a 的紀錄：都不多算，還是 2（%s）" % [seen])
	_check(src._status.subagents_working(now_ms) == 2, "那兩個照樣算小雞（subagents_working = 2）")

	# claude -p：不寫 sessions/<pid>.json，只有紀錄檔在寫 → 多一個
	var h := _sid(9)
	_put(proj.path_join(h + ".jsonl"), _user_line(h))
	src._watcher.poll(0.0)
	src._poll_status()
	_check(seen == [1, 2, 3], "claude -p（只有 .jsonl 在寫）：3（%s）" % [seen])
	_put(proj.path_join(h).path_join("subagents/agent-h1.jsonl"), _user_line(h))   # claude -p 自己的子 agent
	src._watcher.poll(0.0)
	src._poll_status()
	_check(seen == [1, 2, 3], "claude -p 的子 agent：不多算（%s）" % [seen])
	# 閒著的 c 的紀錄檔看起來「還在忙」（使用者按了中斷，最後一行是 user）：歸狀態檔管，不算
	_put(proj.path_join(c + ".jsonl"), _user_line(c))
	src._watcher.poll(0.0)
	src._poll_status()
	_check(seen == [1, 2, 3], "有狀態檔（寫著 idle）的 session：紀錄檔那邊不再算一次（%s）" % [seen])

	_append(proj.path_join(h + ".jsonl"), _done_line(h, "m-h"))
	src._watcher.poll(0.0)
	src._poll_status()
	_check(seen == [1, 2, 3, 2], "claude -p 做完（end_turn）：回到 2（%s）" % [seen])
	_status_file(dir, 1002, "idle", b, now_ms + 1000)
	src._poll_status()
	_check(seen.back() == 1, "b 閒了：1")
	DirAccess.remove_absolute(dir.path_join("sessions/1001.json"))
	src._poll_status()
	_check(seen.back() == 0 and src.parallel_sessions() == 0, "a 關掉了（狀態檔沒了）：0（%s）" % [seen])
	src.queue_free()

	# 當掉留下來的（狀態 30 分鐘沒變、紀錄也沒在寫）不算；兩個狀態檔同一個 sessionId 只算一個
	var d2 := dir + "_stale"
	var st := ClaudeStatus.new(d2)
	st.quiet = true
	_status_file(d2, 2001, "busy", _sid(21), now_ms)
	_status_file(d2, 2002, "busy", _sid(22), now_ms - ClaudeStatus.STALE_MS - 60000)
	_status_file(d2, 2003, "waiting", _sid(21), now_ms)
	st.poll(now_ms)
	_check(st.session_count() == 1 and st.parallel_sessions() == 1, "當掉留下來的不算、同一個 sessionId 兩個狀態檔只算一個：1（%d）" % st.session_count())

	# 主視窗那隻（TokenEngine）：同一套數法，發 sessions_changed
	var d3 := dir + "_engine"
	var eng := TokenEngine.new()
	eng.claude = ClaudeStatus.new(d3)
	eng.claude.quiet = true
	eng.watcher = UsageWatcher.new(d3.path_join("projects"))
	eng.watcher.rescan(true)
	var got: Array = []
	eng.sessions_changed.connect(func(n: int) -> void: got.append(n))
	_status_file(d3, 3001, "busy", _sid(31), now_ms)
	_status_file(d3, 3002, "busy", _sid(32), now_ms)
	_put(d3.path_join("projects/c--p").path_join(_sid(31)).path_join("subagents/agent-s.jsonl"), _user_line(_sid(31)))
	_put(d3.path_join("projects/c--p").path_join(_sid(39) + ".jsonl"), _user_line(_sid(39)))
	eng.watcher.poll(0.0)
	eng.claude.poll(now_ms)
	eng._poll_sessions()
	eng._poll_sessions()
	_check(got == [3] and eng.parallel_sessions() == 3, "TokenEngine：2 個狀態檔＋1 個 claude -p（子 agent 不算）= 3，只發一次（%s）" % [got])
	_status_file(d3, 3002, "idle", _sid(32), now_ms + 1000)
	eng.claude.poll(now_ms + 1000)
	eng._poll_sessions()
	_check(got == [3, 2], "一個閒了：2（%s）" % [got])
	eng.free()

	# tail 模式（EventTailer）：sessions 事件照轉
	var tl := EventTailer.new()
	var tgot: Array = []
	tl.sessions_changed.connect(func(n: int) -> void: tgot.append(n))
	tl._dispatch({"event": "sessions", "n": 2})
	tl._dispatch({"event": "sessions", "n": 2})
	tl._dispatch({"event": "sessions", "n": 3})
	tl._dispatch({"event": "stop"})
	_check(tgot == [2, 3, 0] and tl.parallel_sessions() == 0, "EventTailer：sessions 事件 → sessions_changed，stop 回到 0（%s）" % [tgot])
	tl.free()


static func _codex_day(home: String, unix: float) -> String:
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var d := Time.get_date_dict_from_unix_time(int(unix) + bias)
	return home.path_join("sessions/%04d/%02d/%02d" % [d.year, d.month, d.day])


static func _codex_meta(unix: float) -> String:
	var iso := Time.get_datetime_string_from_unix_time(int(unix)) + ".000Z"
	return JSON.stringify({"timestamp": iso, "type": "session_meta", "payload": {"id": "x", "timestamp": iso}}) + "\n"


static func _codex_ev(t: String) -> String:
	return JSON.stringify({"timestamp": "2026-12-17T10:00:00.000Z", "type": "event_msg", "payload": {"type": t}}) + "\n"


func _test_codex_sessions(home: String) -> void:
	print("Codex: one busy rollout = one session")
	var now := Time.get_unix_time_from_system()
	var day := _codex_day(home, now)
	var a := day.path_join("rollout-a.jsonl")
	var b := day.path_join("rollout-b.jsonl")
	var c := day.path_join("rollout-c.jsonl")
	_put(a, _codex_meta(now - 300) + _codex_ev("task_started"))   # 開場時 a 就在忙
	_put(b, _codex_meta(now - 200))
	var u := CodexUsage.new()
	var seen: Array = []
	u.sessions_changed.connect(func(n: int) -> void: seen.append(n))
	u.start(home)
	await process_frame
	_check(seen == [1] and u.parallel_sessions() == 1, "開場時一個在忙：1（%s）" % [seen])
	_append(b, _codex_ev("task_started"))
	u.poll_now()
	_check(seen == [1, 2], "第二個也開始：2（%s）" % [seen])
	_put(c, _codex_meta(now + 1) + _codex_ev("task_started"))   # 開場後才開的第三個
	u._register(u._walk_all())
	u.poll_now()
	_check(seen == [1, 2, 3] and u.parallel_sessions() == 3, "第三個（新的 session）：3（%s）" % [seen])
	_append(a, _codex_ev("task_complete"))
	u.poll_now()
	_check(seen == [1, 2, 3, 2], "a 做完：2（%s）" % [seen])
	_append(c, _codex_ev("turn_aborted"))
	u.poll_now()
	_check(seen.back() == 1 and u.state == "busy", "c 中斷：1，b 還在忙")
	u._busy[b] = now - CodexUsage.BUSY_STALE_SEC - 5.0   # b 很久沒寫：當作關掉了
	u.poll_now()
	_check(seen.back() == 0 and seen.size() == 6 and u.state == "idle", "b 太久沒動靜（BUSY_STALE_SEC）：0（%s）" % [seen])
	u.free()


static func _grok_ev(t: float, type: String) -> String:
	return JSON.stringify({"ts": Time.get_datetime_string_from_unix_time(int(t), false) + ".000Z", "type": type}) + "\n"


func _test_grok_sessions(home: String) -> void:
	print("Grok: top-level busy/waiting sessions; subagents (parent_session_id) not counted")
	var now := Time.get_unix_time_from_system()
	var cwd := home.path_join("sessions/C%3A%5Cproj")
	var s0 := cwd.path_join("g-top-0")
	_put(s0.path_join("events.jsonl"), _grok_ev(now - 5.0, "turn_started"))
	_put(s0.path_join("summary.json"), JSON.stringify({"info": {"id": "g-top-0"}, "parent_session_id": null}))
	var u := GrokUsage.new()
	var seen: Array = []
	u.sessions_changed.connect(func(n: int) -> void: seen.append(n))
	u.start(home)
	await process_frame
	_check(seen == [1] and u.parallel_sessions() == 1, "開場時一個在跑：1（%s）" % [seen])

	var s1 := cwd.path_join("g-top-1")
	_put(s1.path_join("events.jsonl"), _grok_ev(now, "turn_started") + _grok_ev(now, "permission_requested"))
	_put(s1.path_join("summary.json"), JSON.stringify({"info": {"id": "g-top-1"}}))
	u.scan_now()
	u.poll_now()
	_check(seen == [1, 2] and u.state == "waiting", "第二個在等你核准（waiting 也算）：2（%s）" % [seen])

	var sub := cwd.path_join("g-sub")
	_put(sub.path_join("summary.json"), JSON.stringify({"info": {"id": "g-sub"}, "parent_session_id": "g-top-0", "session_kind": "subagent"}))
	_put(sub.path_join("events.jsonl"), _grok_ev(now, "turn_started") + _grok_ev(now, "tool_started"))
	u.scan_now()
	u.poll_now()
	_check(String(u._sessions["g-sub"].state) == "busy" and u._sessions["g-sub"].top == false, "子代理自己在忙、認出它有 parent_session_id")
	_check(seen == [1, 2] and u.session_count() == 2, "子代理不算：還是 2（%s）" % [seen])

	var s2 := cwd.path_join("g-top-2")   # 還沒有 summary.json：先當最上層
	_put(s2.path_join("events.jsonl"), _grok_ev(now, "turn_started"))
	u.scan_now()
	u.poll_now()
	_check(seen == [1, 2, 3], "第三個（還沒寫 summary.json）：3（%s）" % [seen])
	_put(s2.path_join("summary.json"), JSON.stringify({"info": {"id": "g-top-2"}, "parent_session_id": "g-top-1"}))
	u.poll_now()
	_check(seen == [1, 2, 3, 2], "summary.json 寫出來、原來是子代理：不算了，2（%s）" % [seen])

	_append(s0.path_join("events.jsonl"), _grok_ev(now + 1.0, "turn_ended"))
	u.poll_now()
	_check(seen.back() == 1, "s0 這一輪結束：1")
	# 等你核准時把 grok 關了：active_sessions 裡看過它、後來不在了 → 不算
	_put(home.path_join("active_sessions.json"), JSON.stringify([{"session_id": "g-top-1", "pid": 4242}]))
	u.scan_now()
	u.poll_now()
	_check(seen.back() == 1, "在 active_sessions 裡：照算")
	_put(home.path_join("active_sessions.json"), "[]")
	u.scan_now()
	u.poll_now()
	_check(seen.back() == 0 and u.parallel_sessions() == 0, "那個 grok 關了：0（%s）" % [seen])
	# 太久沒動靜的不算
	_append(s0.path_join("events.jsonl"), _grok_ev(now + 2.0, "turn_started"))
	u.poll_now()
	_check(seen.back() == 1 and u.session_count(now + GrokUsage.BUSY_STALE_SEC + 60.0) == 0, "在忙、可是 BUSY_STALE_SEC 沒寫東西：不算")
	u.free()


static func _ag_line(step: int, source: String, type: String, extra := {}) -> String:
	var d := {"step_index": step, "source": source, "type": type, "status": "DONE", "created_at": "2026-12-17T10:00:00Z"}
	d.merge(extra, true)
	return JSON.stringify(d) + "\n"


static func _ag_plan(step: int, tools := []) -> String:
	var e := {"model": "gemini-4-neon-high", "input_tokens": 1, "cache_read_tokens": 1, "output_tokens": 1}
	if tools.is_empty():
		e["content"] = "done"
	else:
		e["tool_calls"] = tools.map(func(n): return {"name": n, "args": {"x": 1}})
	return _ag_line(step, "MODEL", "PLANNER_RESPONSE", e)


static func _ag_log(home: String, cid: String) -> String:
	return home.path_join("brain").path_join(cid).path_join(AntigravityUsage.TRANSCRIPT)


func _test_antigravity_sessions(home: String) -> void:
	print("Antigravity: the player's own conversations; SYSTEM_MESSAGE subagents not counted")
	var now := Time.get_unix_time_from_system()
	_put(_ag_log(home, "main-1"), _ag_line(0, "USER_EXPLICIT", "USER_INPUT", {"content": "hi"}) + _ag_plan(1, ["invoke_subagent"]))
	_put(_ag_log(home, "sub-a"), _ag_line(0, "SYSTEM", "SYSTEM_MESSAGE", {"content": "wake"}) + _ag_plan(1, ["read_file"]))
	_put(_ag_log(home, "sub-b"), _ag_line(0, "SYSTEM", "SYSTEM_MESSAGE", {"content": "wake"}) + _ag_plan(1, ["read_file"]))
	var u := AntigravityUsage.new()
	var seen: Array = []
	var subs: Array = []
	u.sessions_changed.connect(func(n: int) -> void: seen.append(n))
	u.subagents.connect(func(n: int) -> void: subs.append(n))
	root.add_child(u)
	u.set_process(false)
	u.start(home)
	await process_frame
	_check(u.state == "busy" and seen == [1] and u.parallel_sessions() == 1, "一個對話＋它的 2 個子代理在跑：1（子代理不算）（%s）" % [seen])
	_check(subs == [2], "那 2 個照樣算小夥伴（subagents = 2）（%s）" % [subs])

	_put(_ag_log(home, "main-2"), _ag_line(0, "USER_EXPLICIT", "USER_INPUT", {"content": "also this"}) + _ag_plan(1, ["read_file"]))
	u.scan_now()
	u.poll_now()
	_check(seen == [1, 2], "玩家自己再開一個對話：2（%s）" % [seen])
	_put(_ag_log(home, "main-3"), _ag_line(0, "USER_EXPLICIT", "USER_INPUT", {"content": "third"}) + _ag_plan(1, [AntigravityUsage.ASK_TOOL]))
	u.scan_now()
	u.poll_now()
	_check(seen.back() == 3 or u.session_count() == 3, "第三個（在問你也算）：3（%s，%s）" % [seen, u.state])

	_append(_ag_log(home, "main-2"), _ag_line(2, "MODEL", "GENERIC", {"content": "out"}) + _ag_plan(3))
	u.poll_now()
	_check(seen.back() == 2, "main-2 做完：2（%s）" % [seen])
	_append(_ag_log(home, "sub-a"), _ag_line(2, "MODEL", "GENERIC", {"content": "out"}) + _ag_plan(3))
	u.poll_now()
	_check(seen.back() == 2 and subs.back() == 1, "子代理做完一個：小夥伴少一個，session 數不變（%s／%s）" % [seen, subs])
	_check(u.session_count(now + AntigravityUsage.WAIT_STALE_SEC + 60.0) == 0, "太久沒動靜：不算")
	u.queue_free()
	await process_frame


## 2026-12-17 David：一個 Antigravity 對話跑 run_workflow 開 4 個 image-generator 工人，牌子跳「4× FEAST!」。
## 工人的紀錄第一行也是 USER_INPUT；叫 generate_image／finish 的就是工人（小夥伴），不是另一個 session。
## 照 Main／CoopHen 的接法（sessions_changed → AgentFeast → FeastBadge.label_text）看牌子上會寫什麼。
func _test_antigravity_workflow(home: String) -> void:
	print("Antigravity: run_workflow / image-generator workers (USER_INPUT first line) are chicks, never a FEAST")
	Lang.apply("en")
	var user0 := _ag_line(0, "USER_EXPLICIT", "USER_INPUT", {"content": "hi"})
	var out := func(step: int) -> String: return _ag_line(step, "MODEL", "GENERIC", {"content": "out"})
	DirAccess.make_dir_recursive_absolute(home.path_join("brain"))
	var u := AntigravityUsage.new()
	var seen: Array = []
	var subs: Array = []
	var badges: Array = []   # 牌子上出現過的字
	var feast := AgentFeast.new()
	feast.started.connect(func(n: int) -> void: badges.append(FeastBadge.label_text(n)))
	feast.changed.connect(func(n: int, _prev: int) -> void: badges.append(FeastBadge.label_text(n)))
	u.sessions_changed.connect(func(n: int) -> void:
		seen.append(n)
		feast.set_sessions(n, Time.get_unix_time_from_system()))
	u.subagents.connect(func(n: int) -> void: subs.append(n))
	root.add_child(u)
	u.set_process(false)
	u.start(home)
	await process_frame

	# 4 個工人一起跑（一讀到就已經在叫 generate_image／finish）：0 個 session、4 隻小夥伴
	_put(_ag_log(home, "wk-0"), user0 + _ag_plan(1, ["generate_image"]))
	_put(_ag_log(home, "wk-1"), user0 + _ag_plan(1, ["generate_image"]) + out.call(2) + _ag_plan(3, ["generate_image"]))
	_put(_ag_log(home, "wk-2"), user0 + _ag_plan(1, ["read_file"]) + out.call(2) + _ag_plan(3, ["generate_image"]))
	_put(_ag_log(home, "wk-3"), user0 + _ag_plan(1, ["generate_image", "generate_image"]))
	u.scan_now()
	u.poll_now()
	_check(u.parallel_sessions() == 0 and u.session_count() == 0 and seen.is_empty(), "4 個 USER_INPUT 開頭、叫 generate_image 的對話：parallel_sessions 0（%s）" % [seen])
	_check(u.subagents_working() == 4 and subs == [4], "它們是 4 隻小夥伴（subagents_working = 4）（%s）" % [subs])
	_check(not feast.feasting() and badges.is_empty() and u.state == "busy", "沒有大餐、牌子沒出來過（不會「4× FEAST!」），雞照樣在忙")

	# 開它們的那個對話（玩家的）也在忙：1 個 session，還是沒有大餐
	_put(_ag_log(home, "boss"), user0 + _ag_plan(1, ["update_focus", "run_workflow"]))
	u.scan_now()
	u.poll_now()
	_check(seen == [1] and u.parallel_sessions() == 1 and u.subagents_working() == 4 and not feast.feasting(), "母對話也在忙：1 個 session＋4 隻小夥伴，還是沒有大餐（%s）" % [seen])

	# 工人交差（finish）：小夥伴回家，session 數不動
	for i in 4:
		_append(_ag_log(home, "wk-%d" % i), out.call(4) + _ag_plan(5, ["finish"]) + out.call(6))
	u.poll_now()
	_check(subs.back() == 0 and seen == [1] and u.state == "busy", "4 個都 finish：小夥伴 0、session 還是 1（%s／%s）" % [subs, seen])
	# 只叫 finish 的工人（沒畫圖）：也不算 session
	_put(_ag_log(home, "wk-f"), user0 + _ag_plan(1, ["finish"]))
	u.scan_now()
	u.poll_now()
	_check(seen == [1] and badges.is_empty(), "只叫 finish 的工人：不算 session（%s）" % [seen])

	# 2 個玩家自己開的對話（一般工具）：2× FEAST!
	_put(_ag_log(home, "me-2"), user0 + _ag_plan(1, ["read_file", "run_command"]))
	u.scan_now()
	u.poll_now()
	_check(seen == [1, 2] and u.parallel_sessions() == 2 and u.subagents_working() == 0, "玩家再開一個對話（run_command／read_file）：2 個 session（%s）" % [seen])
	_check(feast.feasting() and feast.count == 2 and badges == ["2× FEAST!"], "牌子：2× FEAST!（%s）" % [badges])

	# 其中一個中途才第一次叫 generate_image（原來是工人）：同一輪就不算 session 了、變小夥伴
	_append(_ag_log(home, "me-2"), out.call(2) + out.call(3) + _ag_plan(4, ["generate_image"]))
	u.poll_now()
	_check(seen == [1, 2, 1] and subs.back() == 1 and u.parallel_sessions() == 1, "第一次叫 generate_image 的那一輪：session 2 → 1、小夥伴 +1（%s／%s）" % [seen, subs])
	u.queue_free()
	await process_frame


# ---------------------------------------------------------------- FeastBadge

var _world: Node2D
var _hen: Hen
var _cfg: AppConfig


func _make_hen(at: Vector2) -> void:
	if _world:
		_world.queue_free()
		await process_frame
	_cfg = AppConfig.load_default()
	_world = Node2D.new()
	root.add_child(_world)
	_hen = Hen.new()
	var q := CoinQueue.new()
	q.name = "CoinQueue"
	_hen.add_child(q)
	_hen.position = at
	_world.add_child(_hen)
	_hen.setup(_cfg)
	_hen.set_home(at + Vector2(4, 0))
	var fx := JuiceFx.new()
	_world.add_child(fx)
	fx.setup(_hen.texture_for)
	_hen.fx = fx
	_hen.on_snapshot(1, 0.0)
	for i in 3:
		await process_frame


func _badge(combo: ComboCounter = null) -> FeastBadge:
	var b := FeastBadge.new()
	b.z_index = 5
	_world.add_child(b)
	b.setup(_hen, _cfg, combo)
	return b


func _combo() -> ComboCounter:
	var c := ComboCounter.new()
	c.z_index = 5
	_world.add_child(c)
	c.setup(_hen, _cfg)
	for i in 3:
		c.bite()   # 第 3 口跳出來
	return c


func _test_badge() -> void:
	print("badge: text, i18n, placement, escalate, end, off")
	var was := TranslationServer.get_locale()
	Lang.apply("en")
	_check(FeastBadge.label_text(2) == "2× FEAST!" and FeastBadge.label_text(3) == "3× FEAST!", "英文：2× FEAST!／3× FEAST!（%s）" % FeastBadge.label_text(2))
	Lang.apply("zh")
	_check(FeastBadge.label_text(2) == "2× 大餐！", "中文：2× 大餐！（%s）" % FeastBadge.label_text(2))
	Lang.apply("ja")
	_check(FeastBadge.label_text(3) == "3× ごちそう祭り！", "日文：3× ごちそう祭り！（%s）" % FeastBadge.label_text(3))
	Lang.apply("ko")
	_check(FeastBadge.label_text(4).replace(Lang.WJ, "") == "4× 잔치!", "韓文：4× 잔치!（%s）" % FeastBadge.label_text(4).replace(Lang.WJ, ""))
	Lang.apply("en")

	await _make_hen(Vector2(284, 464))
	var combo := _combo()
	_check(combo.showing() and combo.block_rect().has_area(), "連吃在畫面上（%s）" % [combo.block_rect()])
	var b := _badge(combo)
	b.show_count(1)
	_check(not b.showing() and b.count == 0, "1 個：不出來")
	b.show_count(2)
	await process_frame
	_check(b.showing() and b.count == 2 and b.text() == "2× FEAST!", "2 個：彈出來「%s」" % b.text())
	_check(b._label.mouse_filter == Control.MOUSE_FILTER_IGNORE, "只看不點：字不接滑鼠（點得穿）")
	_check(absf(b._block.rotation_degrees - float(Juice.MULTI_FEAST["A"].tilt_deg)) < 0.01, "往頭那側歪 %.0f°" % Juice.MULTI_FEAST["A"].tilt_deg)
	var r := b.block_rect()
	var box := _hen.visual_box_world()
	_check(JuiceFx.BOUNDS.grow(1.0).encloses(r), "整塊在視窗裡（%s）" % [r])
	_check(r.end.y <= box.position.y + 0.5, "不蓋到雞：底 %.0f ≤ 雞的框頂 %.0f" % [r.end.y, box.position.y])
	_check(r.end.y <= _hen.head_point().y - float(Juice.MULTI_FEAST["A"].bubble_clear) + 0.5, "不蓋到想事情的泡泡")
	_check(not r.intersects(combo.block_rect()), "不蓋到連吃（%s vs %s）" % [r, combo.block_rect()])
	_check(r.end.y < 475.0 - 40.0, "離底欄很遠（底欄在窩下面）")
	_check(absf(r.get_center().x - box.get_center().x) < 1.0, "在雞的正上方")

	# 升級：字換、彈、冒星星
	var fx_before := _hen.fx.live_count("feast")
	b.show_count(3)
	_check(b.text() == "3× FEAST!" and b.count == 3, "升級：3× FEAST!")
	_check(b._label.scale.x > 1.1, "升級：字彈大（%.2f）" % b._label.scale.x)
	_check(_hen.fx.live_count("feast") > fx_before, "升級：衝擊波（特效層多了 feast 的效果）")
	b.show_count(2)
	_check(b.text() == "2× FEAST!" and b.showing(), "降級：還在大餐，字換回 2×")

	# 跟著走：連吃收掉，牌子慢慢滑下來貼近雞（不跳）
	var y0 := b._anchor.y
	combo._end()
	b._process(1.0 / 60.0)   # 一格（60 fps）：只滑一小段
	var y1 := b._anchor.y
	await create_timer(0.8).timeout
	_check(b._anchor.y > y0 + 5.0, "連吃收掉：牌子往下靠近雞（%.0f → %.0f）" % [y0, b._anchor.y])
	_check(y1 - y0 < b._anchor.y - y0, "滑過去、不是一下跳過去（第一格 %.1f、最後 %.1f）" % [y1 - y0, b._anchor.y - y0])
	_check(b.block_rect().end.y <= _hen.visual_box_world().position.y + 0.5, "還是不蓋到雞")

	# 結束：收掉
	b.end()
	_check(not b.showing() and b.count == 0, "end：收、歸零")
	await create_timer(float(Juice.MULTI_FEAST["A"].out_sec) + 0.2).timeout
	_check(not b._block.visible, "收完藏起來")

	# 雞藏起來（待機畫面、會議模式）：先收，回來還在大餐再彈出來
	b.show_count(2)
	_hen.visible = false
	await process_frame
	await process_frame
	_check(not b.showing() and b.count == 2, "看不到她：先收，數字記著")
	_hen.visible = true
	await process_frame
	await process_frame
	_check(b.showing() and b.text() == "2× FEAST!", "回來還在大餐：彈回來")
	b.end()

	# off
	_cfg.juice = {"multi_feast": "off"}
	var off := _badge(combo)
	off.show_count(3)
	await process_frame
	_check(not off.showing(), "juice multi_feast off：不出來")
	_cfg.juice = {}

	# 上面沒位子（雞往上頂到視窗頂、連吃也在頂上）：夾在視窗裡、讓到連吃旁邊，不疊在一起
	await _make_hen(Vector2(284, 150))
	var combo2 := _combo()
	var b2 := _badge(combo2)
	b2.show_count(4)
	await process_frame
	var r2 := b2.block_rect()
	_check(JuiceFx.BOUNDS.grow(1.0).encloses(r2), "頂到天花板：還在視窗裡（%s）" % [r2])
	_check(not r2.intersects(combo2.block_rect()), "頂到天花板：不疊在連吃上（%s vs %s）" % [r2, combo2.block_rect()])
	b2.end()
	TranslationServer.set_locale(was)


## 照 Main／CoopHen 的接法（AgentFeast 的訊號 → FeastBadge）：2 個 session 彈出來、變少撐 5 秒才收；只有一個不出來。
func _test_badge_wired() -> void:
	print("detector -> badge wiring (as in Main / CoopHen)")
	Lang.apply("en")
	await _make_hen(Vector2(284, 464))
	var b := _badge()
	var f := AgentFeast.new()
	f.started.connect(b.show_count)
	f.changed.connect(func(n: int, _prev: int) -> void: b.show_count(n))
	f.ended.connect(func(_peak: int, _sec: float) -> void: b.end())
	for i in 50:
		f.set_sessions(i % 2, float(i) * 0.1)
	_check(not b.showing(), "一個 session 忙了又閒 50 次：牌子不出來")
	f.set_sessions(2, 5.0)
	_check(b.showing() and b.text() == "2× FEAST!", "同時 2 個 session：2× FEAST!")
	f.set_sessions(3, 5.5)
	_check(b.text() == "3× FEAST!", "第三個：3× FEAST!")
	f.set_sessions(1, 6.0)
	f.update(6.0 + G - 0.1)
	_check(b.showing() and b.text() == "3× FEAST!", "掉到 1 個：5 秒內牌子不動")
	f.set_sessions(2, 8.0)
	f.update(6.0 + G)
	_check(b.showing() and b.text() == "2× FEAST!", "撐完：降成 2× FEAST!")
	f.set_sessions(1, 20.0)
	f.update(20.0 + G)
	_check(not b.showing() and b.count == 0, "只剩一個、撐完 5 秒：收掉")
	# 睡著先收、醒來還在大餐再彈出來
	f.set_sessions(2, 30.0)
	_hen.set_nap("limit", true)
	await process_frame
	await process_frame
	_check(not b.showing() and b.count == 2, "睡著（額度用完）：先收，數字記著")
	_hen.set_nap("limit", false)
	await process_frame
	await process_frame
	_check(b.showing() and b.text() == "2× FEAST!", "醒來還在大餐：彈回來")
	f.reset(31.0)
	_check(not b.showing() and b.count == 0, "reset：收掉、歸零")
	_world.queue_free()
	_world = null
	await process_frame


## 每個 CoopHen 自己有一塊牌子：聽自己那家的 sessions_changed；別隻的不會亮。
func _test_coop_badge(home: String) -> void:
	print("each CoopHen owns its badge")
	Lang.apply("en")
	var cfg := AppConfig.load_default()
	var coops: Array = []
	for name in ["one", "two"]:
		var h := home.path_join(name)
		DirAccess.make_dir_recursive_absolute(h.path_join("sessions"))
		var coop := CoopHen.new()
		coop.setup(cfg, {"id": "codex|" + name, "service": "codex", "dir": h, "letter": "A", "label": "Codex"})
		root.add_child(coop)
		coops.append(coop)
	for i in 3:
		await process_frame
	var a: CoopHen = coops[0]
	var b: CoopHen = coops[1]
	_check(a.feast_badge() != null and b.feast_badge() != null and a.feast_badge() != b.feast_badge() and a.feast() != b.feast(), "兩隻各有自己的牌子跟偵測")
	_check(a.feast_badge().get_parent() == a.world and a.feast_badge()._hen == a.hen and a.feast_badge()._combo == a._combo and a.feast_badge()._cfg == cfg,
		"牌子掛在這隻自己的 world 底下，閃的是這隻自己的雞、連吃")
	_check(a.usage.sessions_changed.is_connected(a._on_sessions), "接了這家的 sessions_changed")
	a._wake()
	b._wake()
	await process_frame
	a.usage.sessions_changed.emit(1)
	_check(not a.feast().feasting(), "這家 1 個 session：沒有大餐")
	a.usage.sessions_changed.emit(2)
	await process_frame
	_check(a.feast().count == 2 and a.feast_badge().count == 2 and a.feast_badge().text() == "2× FEAST!", "這家同時 2 個 session：這隻頭上 2× FEAST!（%s）" % a.feast_badge().text())
	_check(a.feast_badge().showing() == a.feast_badge()._can_show(), "看得到牠就在畫面上")
	_check(b.feast().count == 0 and b.feast_badge().count == 0 and not b.feast_badge().showing(), "另一隻（別的帳號）不會跟著亮：不同 agent 同時在忙不算大餐")
	b.usage.sessions_changed.emit(1)
	_check(a.feast().count == 2 and b.feast().count == 0, "兩隻各有 session 在忙（a 2 個、b 1 個）：只有 a 是大餐")
	a.usage.sessions_changed.emit(3)
	_check(a.feast_badge().text() == "3× FEAST!", "變 3 個：馬上 3× FEAST!")
	a.usage.sessions_changed.emit(1)
	await process_frame
	await process_frame
	_check(a.feast().count == 3 and a.feast().holding() and a.feast_badge().count == 3, "掉到 1 個：先撐著（_process 每幀 update，5 秒還沒到）")
	a.feast().grace_sec = 0.05
	a.usage.sessions_changed.emit(2)
	a.usage.sessions_changed.emit(1)
	await create_timer(0.3).timeout
	_check(a.feast().count == 0 and a.feast_badge().count == 0 and not a.feast_badge().showing(), "撐完：CoopHen 自己每幀 update，牌子收掉")
	for c in coops:
		c.queue_free()
	await process_frame
