extends SceneTree
## Codex 第二隻雞的資料來源（CodexUsage）headless 測試：全部在暫存目錄的假 Codex 資料夾，不碰玩家的 ~/.codex。
##   godot --headless --path godot -s res://tests/test_codex.gd
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。

var _fails := 0
var _tokens: Array = []
var _replies := 0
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
	var tmp := OS.get_user_data_dir().path_join("test_codex")
	if DirAccess.dir_exists_absolute(tmp):
		OS.move_to_trash(tmp)
	var now := Time.get_unix_time_from_system()
	_test_zstd()
	await _test_history_and_tail(tmp.path_join("a"), now)
	await _test_weekly_only_and_reset(tmp.path_join("b"), now)
	_test_missing(tmp.path_join("c"))
	await _test_coop(tmp.path_join("d"), now)
	# 2026-12-10 QA（試玩版前）：邊角狀況
	await _test_appears_later(tmp.path_join("e"), now)
	await _test_concurrent_busy(tmp.path_join("f"), now)
	await _test_counter_restart(tmp.path_join("g"), now)
	await _test_malformed(tmp.path_join("h"), now)
	await _test_windows_home(tmp.path_join("i"), now)
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


# ---------------------------------------------------------------- helpers

static func _day_dir(home: String, unix: float) -> String:
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var d := Time.get_date_dict_from_unix_time(int(unix) + bias)
	return home.path_join("sessions/%04d/%02d/%02d" % [d.year, d.month, d.day])


static func _iso(unix: float) -> String:
	return Time.get_datetime_string_from_unix_time(int(unix)) + ".000Z"


static func _meta(unix: float) -> String:
	return JSON.stringify({"timestamp": _iso(unix), "type": "session_meta", "payload": {"id": "x", "timestamp": _iso(unix)}})


static func _tc(total: int, last: int, limits = null) -> String:
	var info := {"total_token_usage": {"total_tokens": total}, "last_token_usage": {"total_tokens": last}}
	return JSON.stringify({"timestamp": "2026-11-23T10:00:00.000Z", "type": "event_msg", "payload": {"type": "token_count", "info": info, "rate_limits": limits}})


static func _ev(t: String) -> String:
	return JSON.stringify({"timestamp": "2026-11-23T10:00:00.000Z", "type": "event_msg", "payload": {"type": t}})


static func _rl(p_pct: float, p_min: int, p_reset: float, s_pct := -1.0, s_min := 0, s_reset := 0.0) -> Dictionary:
	var d := {"limit_id": "codex", "primary": {"used_percent": p_pct, "window_minutes": p_min, "resets_at": int(p_reset)}, "secondary": null}
	if s_pct >= 0.0:
		d.secondary = {"used_percent": s_pct, "window_minutes": s_min, "resets_at": int(s_reset)}
	return d


static func _write(path: String, lines: Array, append := false) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f: FileAccess
	if append and FileAccess.file_exists(path):
		f = FileAccess.open(path, FileAccess.READ_WRITE)
		f.seek_end()
	else:
		f = FileAccess.open(path, FileAccess.WRITE)
	f.store_string("\n".join(lines) + ("\n" if not lines.is_empty() else ""))
	f.close()


static func _append_raw(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.READ_WRITE)
	f.seek_end()
	f.store_string(text)
	f.close()


func _watch(u: CodexUsage) -> void:
	_tokens.clear()
	_replies = 0
	_states.clear()
	_limits.clear()
	u.tokens.connect(func(n: int) -> void: _tokens.append(n))
	u.reply.connect(func() -> void: _replies += 1)
	u.state_changed.connect(func(s: String) -> void: _states.append(s))
	u.limits_changed.connect(func(s: Dictionary, l: Dictionary, r: bool) -> void: _limits.append({"s": s, "l": l, "r": r}))


static func _sum(a: Array) -> int:
	var n := 0
	for v in a:
		n += int(v)
	return n


# ---------------------------------------------------------------- tests

func _test_zstd() -> void:
	print("zstd")
	var raw := ("{\"a\":1}\n".repeat(5000)).to_utf8_buffer()
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	_check(CodexUsage.unzstd(packed) == raw, "解得開 zstd frame（header 有原始大小）")
	_check(CodexUsage.unzstd("not zstd".to_utf8_buffer()).is_empty(), "不是 zstd 回空的")


func _test_history_and_tail(home: String, now: float) -> void:
	print("history + tail")
	var day := _day_dir(home, now)
	var old_day := _day_dir(home, now - 3 * 86400)
	# 三天前結束、壓成 .zst 的 session：最後一筆額度 = 5h 40%、每週 20%
	var old_text := "\n".join([_meta(now - 3 * 86400), _tc(1000, 1000, _rl(30.0, 300, now + 3600, 15.0, 10080, now + 5 * 86400)),
		_tc(2000, 1000, _rl(40.0, 300, now + 3600, 20.0, 10080, now + 5 * 86400))]) + "\n"
	DirAccess.make_dir_recursive_absolute(old_day)
	var zf := FileAccess.open(old_day.path_join("rollout-old.jsonl.zst"), FileAccess.WRITE)
	zf.store_buffer(old_text.to_utf8_buffer().compress(FileAccess.COMPRESSION_ZSTD))
	zf.close()
	# 今天還在寫的 session：已經累計 50000（開場前的不算硬幣），沒有額度（rate_limits null）
	var live := day.path_join("rollout-live.jsonl")
	_write(live, [_meta(now - 600), _tc(50000, 50000)])
	var u := CodexUsage.new()
	_watch(u)
	u.start(home)
	await process_frame
	_check(_limits.size() == 1, "開場發一次額度（從 .zst 找到的）")
	if _limits.size() >= 1:
		_check(is_equal_approx(float(_limits[0].s.pct), 40.0) and int(_limits[0].s.minutes) == 300, "短的 = 5h 40%")
		_check(is_equal_approx(float(_limits[0].l.pct), 20.0) and int(_limits[0].l.minutes) == 10080, "長的 = 每週 20%")
		_check(not _limits[0].r, "還沒用完")
	_check(_tokens.is_empty(), "開場前的 token 不算硬幣")

	_write(live, [_ev("task_started")], true)
	u.poll_now()
	_check(_states == ["busy"], "task_started → busy")
	_write(live, [_tc(76000, 26000, _rl(45.0, 300, now + 3600, 21.0, 10080, now + 5 * 86400))], true)
	u.poll_now()
	_check(_tokens == [26000], "累計 50000 → 76000：吃 26000")
	_check(_replies == 1, "一則回覆一個 reply")
	_check(_limits.size() == 2 and is_equal_approx(float(_limits[-1].s.pct), 45.0), "新的額度 45%")
	_write(live, [_tc(76000, 26000, _rl(45.0, 300, now + 3600, 21.0, 10080, now + 5 * 86400))], true)
	u.poll_now()
	_check(_tokens == [26000] and _replies == 1, "同一個總數重發：不算")
	_check(_limits.size() == 2, "額度沒變：不再發")
	_append_raw(live, _tc(80000, 4000).substr(0, 40))
	u.poll_now()
	_check(_tokens == [26000], "寫到一半的行：先不讀")
	_append_raw(live, _tc(80000, 4000).substr(40) + "\n")
	u.poll_now()
	_check(_tokens == [26000, 4000], "那行寫完：吃 4000")
	_write(live, [_ev("task_complete")], true)
	u.poll_now()
	_check(_states == ["busy", "idle"], "task_complete → idle")

	# 啟動後才開的新 session：從頭讀
	var fresh := day.path_join("rollout-fresh.jsonl")
	_write(fresh, [_meta(now + 1), _tc(5000, 5000)])
	u._register(u._walk_recent())
	u.poll_now()
	_check(_tokens == [26000, 4000, 5000], "新開的 session 從頭讀：吃 5000")
	# 舊 session 被接著用（.jsonl 出現在三天前的資料夾，session_meta 很舊）：從檔尾開始
	var resumed := old_day.path_join("rollout-resumed.jsonl")
	_write(resumed, [_meta(now - 3 * 86400), _tc(900000, 1000)])
	u._register(u._walk_all())
	u.poll_now()
	_check(_tokens == [26000, 4000, 5000], "接著用的舊 session：之前的 900000 不算")
	_write(resumed, [_tc(903000, 3000)], true)
	u.poll_now()
	_check(_tokens == [26000, 4000, 5000, 3000], "接著用之後的 3000 照算")

	# 用完：5h 100%
	_write(live, [_tc(81000, 1000, _rl(100.0, 300, now + 1800, 30.0, 10080, now + 5 * 86400))], true)
	u.poll_now()
	_check(_limits[-1].r and is_equal_approx(float(_limits[-1].s.pct), 100.0), "5h 100% → 用完")
	_check(is_equal_approx(float(_limits[-1].s.resets_at), float(int(now + 1800))), "用完那筆帶重置時間")
	u.free()


func _test_weekly_only_and_reset(home: String, now: float) -> void:
	print("weekly only + reset passed")
	var day := _day_dir(home, now)
	var live := day.path_join("rollout-w.jsonl")
	# 只有每週（David 的 Plus 帳號 2026-08–09 就是這樣）
	_write(live, [_meta(now - 600), _tc(1000, 1000, _rl(7.0, 10080, now + 86400))])
	var u := CodexUsage.new()
	_watch(u)
	u.start(home)
	await process_frame
	_check(_limits.size() == 1 and _limits[0].s.is_empty() and is_equal_approx(float(_limits[0].l.pct), 7.0), "只有每週：短的空、長的 7%")
	u.free()
	# 重置時間已經過了：當 0%、不知道下次重置
	var home2 := home + "2"
	_write(_day_dir(home2, now).path_join("rollout-w2.jsonl"), [_meta(now - 500), _tc(1000, 1000, _rl(100.0, 300, now - 60, 50.0, 10080, now + 86400))])
	u = CodexUsage.new()
	_watch(u)
	u.start(home2)
	await process_frame
	_check(_limits.size() == 1, "開場發一次")
	if _limits.size() == 1:
		_check(is_equal_approx(float(_limits[0].s.pct), 0.0) and float(_limits[0].s.resets_at) == 0.0, "5h 重置時間過了 → 0%")
		_check(not _limits[0].r, "重置過了就不算用完")
		_check(is_equal_approx(float(_limits[0].l.pct), 50.0), "每週照舊 50%")
	u.free()


func _test_missing(home: String) -> void:
	print("no codex")
	_check(not CodexUsage.detected(home), "沒有 sessions 資料夾 = 沒裝 Codex")
	var u := CodexUsage.new()
	u.start(home)
	_check(not u.available, "start 不會當掉")
	u.free()


## 新電腦：開遊戲時還沒有 ~/.codex（或 sessions/ 是空的），之後 Codex 第一次跑：不當掉，第一個 session 從頭算。
func _test_appears_later(home: String, now: float) -> void:
	print("codex appears later")
	var u := CodexUsage.new()
	_watch(u)
	u.start(home)
	_check(not u.available and _limits.is_empty() and _states.is_empty(), "開場沒有 ~/.codex：不當掉、什麼都不發")
	u._process(CodexUsage.POLL_SEC + 0.01)
	_check(not u.available, "還是沒有：照樣等")
	DirAccess.make_dir_recursive_absolute(home.path_join("sessions"))
	u._process(CodexUsage.POLL_SEC + 0.01)
	_check(u.available and _tokens.is_empty(), "空的 sessions/ 出現：available、沒有 token")
	var live := _day_dir(home, now).path_join("rollout-first.jsonl")
	_write(live, [_meta(now + 1), _ev("task_started"), _tc(15000, 15000, _rl(3.0, 300, now + 3600, 1.0, 10080, now + 86400))])
	u._process(CodexUsage.FULL_SCAN_SEC)   # 下一次整棵樹掃
	_check(_tokens == [15000], "第一個 session 從頭讀：吃 15000（%s）" % [_tokens])
	_check(_states == ["busy"] and _limits.size() == 1 and is_equal_approx(float(_limits[0].s.pct), 3.0), "在忙、第一筆額度 3%")
	u.free()
	# 一開始就有空的 sessions/（裝了 Codex、還沒用過）
	var home2 := home + "_empty"
	DirAccess.make_dir_recursive_absolute(home2.path_join("sessions/2026"))
	u = CodexUsage.new()
	_watch(u)
	u.start(home2)
	await process_frame
	u.poll_now()
	_check(u.available and _limits.is_empty() and _tokens.is_empty() and u.state == "idle", "空的 sessions/（還有空的年份資料夾）：不當掉、閒著")
	u.free()


## 共用一隻雞的好幾個 Codex session 同時在跑：一個做完不能把雞變閒著（以前 task_complete 直接 idle）。
func _test_concurrent_busy(home: String, now: float) -> void:
	print("concurrent sessions")
	var day := _day_dir(home, now)
	var a := day.path_join("rollout-a.jsonl")
	var b := day.path_join("rollout-b.jsonl")
	_write(a, [_meta(now - 300), _ev("task_started"), _tc(1000, 1000)])   # 開場時 a 就在忙
	_write(b, [_meta(now - 200), _tc(2000, 2000)])
	var u := CodexUsage.new()
	_watch(u)
	u.start(home)
	await process_frame
	_check(u.state == "busy" and _states == ["busy"], "開場：a 還沒 task_complete → 在忙（不只看最新的那個檔）（%s）" % [_states])
	_write(b, [_ev("task_started")], true)
	u.poll_now()
	_write(b, [_tc(2600, 600), _ev("task_complete")], true)
	u.poll_now()
	_check(u.state == "busy" and not _states.has("idle"), "b 做完、a 還在跑：照樣在忙（%s）" % [_states])
	_check(_tokens == [600], "b 的 600 照算（%s）" % [_tokens])
	_write(a, [_tc(1900, 900), _ev("turn_aborted")], true)
	u.poll_now()
	_check(u.state == "idle" and _states.back() == "idle", "a 也停了（turn_aborted）：閒著（%s）" % [_states])
	_check(_tokens == [600, 900], "兩個 session 各算各的累計數：600、900（%s）" % [_tokens])
	# 在忙的 session 很久沒寫：當作關掉了（每個 session 各算）
	_write(a, [_ev("task_started")], true)
	u.poll_now()
	_check(u.state == "busy", "a 又開始")
	u._busy[a] = Time.get_unix_time_from_system() - CodexUsage.BUSY_STALE_SEC - 5.0
	u.poll_now()
	_check(u.state == "idle", "a 在忙卻 %.0f 秒都沒寫：閒著" % CodexUsage.BUSY_STALE_SEC)
	# 在忙的 session 被 Codex 壓成 .zst（.jsonl 不見了）：不再算在忙
	_write(a, [_ev("task_started")], true)
	u.poll_now()
	DirAccess.remove_absolute(a)
	u.poll_now()
	_check(u.state == "idle" and not u._busy.has(a), "在忙的檔不見了（壓成 .zst）：閒著")
	u.free()


## 累計數變小（舊版 Codex 的 resume、檔被重寫）：以前要等新的總數超過舊的最大值才又有硬幣。
func _test_counter_restart(home: String, now: float) -> void:
	print("counter restart")
	var live := _day_dir(home, now).path_join("rollout-r.jsonl")
	_write(live, [_meta(now - 60), _tc(50000, 50000)])
	var u := CodexUsage.new()
	_watch(u)
	u.start(home)
	await process_frame
	_write(live, [_tc(52000, 2000)], true)
	u.poll_now()
	_check(_tokens == [2000], "照常：50000 → 52000 吃 2000")
	_write(live, [_tc(1200, 1200)], true)
	u.poll_now()
	_check(_tokens == [2000, 1200], "總數變小（從頭算了）：這一口照 last_token_usage 吃 1200（%s）" % [_tokens])
	_write(live, [_tc(3000, 1800)], true)
	u.poll_now()
	_check(_tokens == [2000, 1200, 1800], "之後照新的總數算：1200 → 3000 吃 1800（以前要等超過 52000）（%s）" % [_tokens])
	_write(live, [_tc(3000, 1800), _tc(3000, 1800)], true)
	u.poll_now()
	_check(_tokens.size() == 3 and _replies == 3, "同一個總數重發兩次：不算、不多一個 reply")
	_write(live, [_tc(2500, 99999)], true)
	u.poll_now()
	_check(_tokens.back() == 2500, "變小那筆的 last 比總數還大：最多算到總數（%s）" % [_tokens])
	u.free()


## 寫壞的、空的、缺欄位的行：不當掉、不算 token、不蓋掉手上好好的額度；CRLF 結尾照讀。
func _test_malformed(home: String, now: float) -> void:
	print("malformed lines")
	var live := _day_dir(home, now).path_join("rollout-m.jsonl")
	_write(live, [_meta(now - 60), _tc(1000, 1000, _rl(20.0, 300, now + 3600, 5.0, 10080, now + 86400))])
	var u := CodexUsage.new()
	_watch(u)
	u.start(home)
	await process_frame
	_check(_limits.size() == 1 and is_equal_approx(float(_limits[0].s.pct), 20.0), "開場額度 20%")
	var bad := [
		"", "   ", "{", "not json at all", "[1,2,3]", "null",
		JSON.stringify({"type": "event_msg"}),                                            # 沒有 payload
		JSON.stringify({"type": "event_msg", "payload": "token_count"}),                  # payload 不是物件
		JSON.stringify({"type": "event_msg", "payload": {"type": "token_count"}}),         # 沒有 info
		JSON.stringify({"type": "event_msg", "payload": {"type": "token_count", "info": null, "rate_limits": null}}),
		JSON.stringify({"type": "event_msg", "payload": {"type": "token_count", "info": {"last_token_usage": {"total_tokens": 50}}}}),   # 沒有 total_token_usage
		JSON.stringify({"type": "event_msg", "payload": {"type": "token_count", "info": {"total_token_usage": {"total_tokens": null}}}}),
		JSON.stringify({"type": "event_msg", "payload": {"type": "token_count", "info": {"total_token_usage": {"total_tokens": "lots"}}}}),
		JSON.stringify({"type": "event_msg", "payload": {"type": "token_count", "info": {"total_token_usage": "x"}}}),
		JSON.stringify({"type": "event_msg", "payload": {"type": "token_count", "rate_limits": {"primary": null, "secondary": null}}}),   # 空的額度
		JSON.stringify({"type": "event_msg", "payload": {"type": "token_count", "rate_limits": {"primary": {"used_percent": null}}}}),
		JSON.stringify({"type": "event_msg", "payload": {"type": 42}}),
		JSON.stringify({"type": "response_item", "payload": {"type": "message", "content": "\"event_msg\" token_count"}}),   # 別種行裡剛好有這幾個字
	]
	_write(live, bad, true)
	u.poll_now()
	_check(_tokens.is_empty() and _replies == 0, "壞掉的行：沒有 token、沒有 reply（%s）" % [_tokens])
	_check(_limits.size() == 1, "空的 rate_limits 不蓋掉手上的 20%%（發了 %d 次）" % _limits.size())
	_check(is_equal_approx(float(u.limits().short.pct), 20.0), "limits() 照舊 20%")
	# 好的行接在壞的後面：照上一筆好的總數算；CRLF 結尾也讀得懂
	_append_raw(live, _tc(1700, 700, _rl(22.0, 300, now + 3600, 5.0, 10080, now + 86400)) + "\r\n")
	u.poll_now()
	_check(_tokens == [700], "CRLF 結尾的好行：1000 → 1700 吃 700（%s）" % [_tokens])
	_check(_limits.size() == 2 and is_equal_approx(float(_limits[-1].s.pct), 22.0), "額度更新成 22%")
	# 一行沒寫完就先停（寫到一半）：多輪 poll 都不讀，寫完才算
	var line := _tc(2000, 300)
	_append_raw(live, line.substr(0, 10))
	u.poll_now()
	u.poll_now()
	_check(_tokens == [700], "寫到一半的行：幾輪都先不讀")
	_append_raw(live, line.substr(10) + "\n")
	u.poll_now()
	_check(_tokens == [700, 300], "寫完：吃 300（%s）" % [_tokens])
	# 額度欄位型別寫壞（字串、物件）：limits() 不丟錯，看得懂的照用
	var odd := {"primary": {"used_percent": 30, "window_minutes": "300", "resets_at": {"x": 1}}, "secondary": {"used_percent": {"a": 1}, "window_minutes": 10080}}
	_write(live, [JSON.stringify({"type": "event_msg", "payload": {"type": "token_count", "info": null, "rate_limits": odd}})], true)
	u.poll_now()
	var lim := u.limits()
	_check(lim.short.is_empty() and is_equal_approx(float(lim.long.pct), 30.0) and float(lim.long.resets_at) == 0.0,
		"額度欄位型別寫壞：不當掉，30%% 照用、不知道重置時間（%s）" % [lim])
	# 開場的檔尾只有壞的 token_count（找不到上一筆總數）：第一筆好的只算 last
	var live2 := _day_dir(home + "2", now).path_join("rollout-m2.jsonl")
	_write(live2, [_meta(now - 60), JSON.stringify({"type": "event_msg", "payload": {"type": "token_count", "info": {"total_token_usage": {"total_tokens": "?"}}}})])
	var u2 := CodexUsage.new()
	_watch(u2)
	u2.start(home + "2")
	await process_frame
	_check(int(u2._files[CodexUsage.norm_home(live2)].total) == -1, "檔尾的總數讀不懂：當不知道")
	_write(live2, [_tc(90000, 400)], true)
	u2.poll_now()
	_check(_tokens == [400], "不知道上一筆：只算這一口 400，不是 90000（%s）" % [_tokens])
	u.free()
	u2.free()


## Windows：CODEX_HOME 是反斜線、結尾多一個斜線（C:\Users\x\.codex\）：照樣找得到、讀得到，路徑一律正斜線。
func _test_windows_home(home: String, now: float) -> void:
	print("windows-style CODEX_HOME")
	var live := _day_dir(home, now).path_join("rollout-w.jsonl")
	_write(live, [_meta(now - 60), _tc(4000, 4000, _rl(10.0, 300, now + 3600))])
	var back := home.replace("/", "\\") + "\\"
	if OS.get_name() == "Windows":   # elsewhere a backslash is an ordinary character in a file name
		_check(CodexUsage.detected(back), "反斜線＋結尾斜線：detected")
	var u := CodexUsage.new()
	_watch(u)
	u.start(back)
	await process_frame
	_check(u.home == home.replace("\\", "/") and not u.home.contains("\\"), "home 統一成正斜線、去掉結尾：%s" % u.home)
	_check(u._files.size() == 1 and u._files.keys()[0] == live.replace("\\", "/"), "檔案的鍵是正斜線的路徑（%s）" % [u._files.keys()])
	_write(live, [_tc(6500, 2500)], true)
	u.poll_now()
	u._register(u._walk_recent())   # 平常每 3 秒那一掃：同一個檔不會因為斜線不同被當成新的再讀一次
	u._register(u._walk_all())
	u.poll_now()
	_check(_tokens == [2500] and u._files.size() == 1, "照常算 2500、同一個檔只登記一次（%s，%d 個檔）" % [_tokens, u._files.size()])
	u.free()


## 第二隻雞的視窗：讀到額度就醒、照 % 定大小、按得到（拖得動）、用完睡著、重置醒來。
func _test_coop(home: String, now: float) -> void:
	print("coop window")
	_write(_day_dir(home, now).path_join("rollout-c.jsonl"), [_meta(now - 60), _tc(1000, 1000, _rl(30.0, 300, now + 3600, 10.0, 10080, now + 86400))])
	var cfg := AppConfig.load_default()
	var coop := CoopHen.new()
	coop.setup(cfg, {"id": "codex|test", "service": "codex", "dir": home, "letter": "A", "label": "Codex"})
	root.add_child(coop)
	for i in 3:
		await process_frame
	_check(coop.hen.visible, "讀到額度：雞醒了（被子收掉）")
	_check(coop.hen.level == cfg.fatness_level_for(0.30), "30%% → 第 %d 級" % cfg.fatness_level_for(0.30))
	_check(coop._weekly_bar.visible, "兩個額度都有：Weekly 小血條")
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = coop.world.to_global(coop.nest.position + Vector2(0, -10))
	coop.push_input(ev, true)
	_check(coop._press_armed, "按在窩上：這個視窗收得到滑鼠（拖得動）")
	var up := ev.duplicate()
	up.pressed = false
	coop.push_input(up, true)
	_check(not coop._press_armed, "放開：不拖了")
	coop.usage.limits_changed.emit({"pct": 100.0, "resets_at": now + 60.0, "minutes": 300}, {"pct": 40.0, "resets_at": now + 86400.0, "minutes": 10080}, true)
	await create_timer(CoopHen.NAP_DELAY_SEC + 0.3).timeout
	_check(coop.hen.napping(), "用完：睡著")
	_check(coop._nap_panel != null, "用完：上面有提示")
	coop.usage.limits_changed.emit({"pct": 0.0, "resets_at": 0.0, "minutes": 300}, {"pct": 40.0, "resets_at": now + 86400.0, "minutes": 10080}, false)
	await create_timer(CoopHen.RING_SEC + 0.3).timeout
	_check(not coop.hen.napping(), "重置：醒來")
	_check(coop._nap_panel == null, "重置：提示收掉")
	coop.queue_free()
	await process_frame
