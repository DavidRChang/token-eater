extends SceneTree
## Gemini CLI 的資料來源（GeminiCliUsage）headless 測試：全部在暫存目錄的假 .gemini 資料夾，不碰玩家的 ~/.gemini。
##   godot --headless --path godot -s res://tests/test_gemini_cli.gd
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。

var _fails := 0
var _tokens: Array = []
var _replies := 0
var _states: Array = []
var _limits := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	_run()


func _run() -> void:
	var tmp := OS.get_user_data_dir().path_join("test_gemini_cli")
	if DirAccess.dir_exists_absolute(tmp):
		OS.move_to_trash(tmp)
	var now := Time.get_unix_time_from_system()
	_test_values()
	_test_missing(tmp.path_join("a"))
	await _test_empty(tmp.path_join("b"))
	await _test_parse_and_poll(tmp.path_join("c"), now)
	await _test_multi_project(tmp.path_join("d"), now)
	await _test_malformed(tmp.path_join("e"), now)
	await _test_partial_and_monotonic(tmp.path_join("f"), now)
	await _test_busy(tmp.path_join("g"), now)
	await _test_appears_later(tmp.path_join("h"), now)
	await _test_windows_home(tmp.path_join("i"), now)
	_test_only_session_files(tmp.path_join("j"), now)
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


# ---------------------------------------------------------------- helpers

static func _iso(unix: float) -> String:
	return Time.get_datetime_string_from_unix_time(int(unix)) + ".123Z"


static func _tok(input: int, output: int, cached := 0, thoughts := 0, tool := 0, total := -1) -> Dictionary:
	var t := {"input": input, "output": output, "cached": cached, "thoughts": thoughts, "tool": tool}
	t["total"] = total if total >= 0 else input + output + thoughts + tool
	return t


static func _user(id: String, unix: float) -> Dictionary:
	return {"id": id, "timestamp": _iso(unix), "type": "user", "content": [{"text": "fix the bug"}]}


static func _gem(id: String, unix: float, tokens, tool_calls := []) -> Dictionary:
	var m := {"id": id, "timestamp": _iso(unix), "type": "gemini", "content": "done", "model": "gemini-3-pro", "thoughts": []}
	if tokens != null:
		m["tokens"] = tokens
	if not tool_calls.is_empty():
		m["toolCalls"] = tool_calls
	return m


static func _session_text(sid: String, msgs: Array, unix: float) -> String:
	return JSON.stringify({"sessionId": sid, "projectHash": "abc", "startTime": _iso(unix), "lastUpdated": _iso(unix), "messages": msgs}, "  ")


static func _chats(home: String, project: String) -> String:
	return home.path_join("tmp").path_join(project).path_join("chats")


static func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


static func _save(path: String, sid: String, msgs: Array, unix: float) -> void:
	_write(path, _session_text(sid, msgs, unix))


func _watch(u: GeminiCliUsage) -> void:
	_tokens.clear()
	_replies = 0
	_states.clear()
	_limits = 0
	u.tokens.connect(func(n: int) -> void: _tokens.append(n))
	u.reply.connect(func() -> void: _replies += 1)
	u.state_changed.connect(func(s: String) -> void: _states.append(s))
	u.limits_changed.connect(func(_s: Dictionary, _l: Dictionary, _r: bool) -> void: _limits += 1)


# ---------------------------------------------------------------- tests

func _test_values() -> void:
	print("token values")
	var v := GeminiCliUsage.token_values({"input": 1200, "output": 300, "cached": 1000, "thoughts": 50, "tool": 20, "total": 1570})
	_check(int(v.total) == 1570 and int(v.billable) == 570, "照寫的 total 1570、billable = total − cached = 570（%s）" % [v])
	v = GeminiCliUsage.token_values({"input": 1200, "output": 300, "cached": 1000, "thoughts": 50, "tool": 20})
	_check(int(v.total) == 1570, "沒寫 total：input + output + thoughts + tool，cached 不再加（%s）" % [v])
	v = GeminiCliUsage.token_values({"output": 40})
	_check(int(v.total) == 40 and int(v.input) == 0 and int(v.cached) == 0, "缺欄位當 0（%s）" % [v])
	v = GeminiCliUsage.token_values({"input": "lots", "output": null, "cached": -5, "thoughts": {"x": 1}, "tool": [1], "total": "?"})
	_check(int(v.total) == 0 and int(v.billable) == 0 and int(v.cached) == 0, "型別寫壞、負的：全部 0、不丟錯（%s）" % [v])
	_check(is_equal_approx(GeminiCliUsage.iso_unix("2026-12-10T10:00:00.123Z"), float(Time.get_unix_time_from_datetime_string("2026-12-10T10:00:00"))), "ISO 時間讀得懂（毫秒、Z）")
	_check(GeminiCliUsage.iso_unix("yesterday") == 0.0 and GeminiCliUsage.iso_unix(42) == 0.0, "讀不懂的時間回 0")


func _test_missing(home: String) -> void:
	print("no ~/.gemini")
	_check(not GeminiCliUsage.detected(home), "沒有 tmp 資料夾 = 沒用過 Gemini CLI")
	var u := GeminiCliUsage.new()
	_watch(u)
	u.start(home)
	_check(not u.available and _tokens.is_empty() and _states.is_empty(), "start 不會當掉、什麼都不發")
	u.scan_now()
	u.poll_now()
	u._process(GeminiCliUsage.POLL_SEC + 0.01)
	_check(not u.available and u.state == "idle" and u.snapshot().sessions == 0, "還是沒有：照樣等、閒著")
	u.free()


func _test_empty(home: String) -> void:
	print("empty tmp / empty chats")
	DirAccess.make_dir_recursive_absolute(home.path_join("tmp/proj1"))          # 有專案資料夾、沒有 chats
	DirAccess.make_dir_recursive_absolute(_chats(home, "proj2"))                # 有 chats、裡面空的
	_save(_chats(home, "proj3").path_join("session-2026-12-10T10-00-empty.json"), "s-empty", [], Time.get_unix_time_from_system())   # 沒有訊息的 session
	_check(GeminiCliUsage.detected(home), "有 tmp：detected")
	var u := GeminiCliUsage.new()
	_watch(u)
	u.start(home)
	await process_frame
	u.poll_now()
	_check(u.available and _tokens.is_empty() and u.state == "idle", "空的：不當掉、沒有 token、閒著")
	_check(u.snapshot().sessions == 1, "只登記 session-*.json 那一個檔")
	u.free()


func _test_parse_and_poll(home: String, now: float) -> void:
	print("parse + incremental poll")
	var path := _chats(home, "a1b2c3").path_join("session-2026-12-10T10-00-aaaa.json")
	var msgs: Array = [_user("u1", now - 600), _gem("g1", now - 590, _tok(12000, 800, 9000, 300, 100))]
	_save(path, "sess-A", msgs, now - 590)
	var u := GeminiCliUsage.new()
	_watch(u)
	u.start(home)
	await process_frame
	_check(_tokens.is_empty() and int(u.totals.total) == 0, "開場前的 13200 不算硬幣")
	# 新的一輪：user → gemini（整個檔重寫）
	msgs.append(_user("u2", now))
	msgs.append(_gem("g2", now + 1, _tok(15000, 1200, 12000, 400, 50)))
	_save(path, "sess-A", msgs, now + 1)
	u.poll_now()
	_check(_tokens == [16650], "新的一則：吃 total 16650（%s）" % [_tokens])
	_check(_replies == 1, "一則回覆一個 reply")
	_check(u.last_delta == 16650 and u.last_billable_delta == 4650, "這輪的增量：total 16650、billable 4650（%d / %d）" % [u.last_delta, u.last_billable_delta])
	_check(int(u.totals.input) == 15000 and int(u.totals.output) == 1200 and int(u.totals.cached) == 12000
		and int(u.totals.thoughts) == 400 and int(u.totals.tool) == 50, "各種數字分開累計（%s）" % [u.totals])
	_check(u.last_active > 0.0, "記下最後一次吃到的時間")
	# 同一個檔再重寫一次、內容一樣：不重算
	_save(path, "sess-A", msgs, now + 2)
	u.poll_now()
	u.poll_now()
	_check(_tokens == [16650] and _replies == 1, "重寫成一樣的：不重算（%s）" % [_tokens])
	_check(u.last_delta == 0, "沒新的：這輪增量 0")
	# 再接一則：只算新的那則
	msgs.append(_user("u3", now + 3))
	msgs.append(_gem("g3", now + 4, _tok(2000, 500)))
	_save(path, "sess-A", msgs, now + 4)
	u.poll_now()
	_check(_tokens == [16650, 2500], "再一則：只算新的 2500（%s）" % [_tokens])
	# 一次寫進兩則：各一個 reply
	msgs.append(_gem("g4", now + 5, _tok(100, 10)))
	msgs.append(_gem("g5", now + 6, _tok(200, 20)))
	_save(path, "sess-A", msgs, now + 6)
	u.poll_now()
	_check(_tokens == [16650, 2500, 110, 220] and _replies == 4, "一次兩則：110、220 各一個 reply（%s）" % [_tokens])
	_check(int(u.totals.total) == 16650 + 2500 + 110 + 220, "累計 total = 加總（%d）" % int(u.totals.total))
	_check(_limits == 0, "Gemini CLI 沒有本機額度 %：不發 limits_changed")
	u.free()


func _test_multi_project(home: String, now: float) -> void:
	print("multi project / multi session")
	var a := _chats(home, "hashA").path_join("session-a.json")
	var b := _chats(home, "hashA").path_join("session-b.json")
	var c := _chats(home, "hashB").path_join("session-c.json")
	_save(a, "sA", [_gem("x1", now - 100, _tok(1000, 100))], now - 100)
	_save(b, "sB", [_gem("x1", now - 90, _tok(2000, 200))], now - 90)   # 別的 session 也有 id x1：各算各的
	var u := GeminiCliUsage.new()
	_watch(u)
	u.start(home)
	await process_frame
	_check(u.snapshot().sessions == 2 and _tokens.is_empty(), "開場：兩個 session、都當基準")
	_save(a, "sA", [_gem("x1", now - 100, _tok(1000, 100)), _gem("x2", now + 1, _tok(300, 30))], now + 1)
	_save(b, "sB", [_gem("x1", now - 90, _tok(2000, 200)), _gem("x2", now + 1, _tok(400, 40))], now + 1)
	u.poll_now()
	var got := _tokens.duplicate()
	got.sort()
	_check(got == [330, 440], "兩個 session 同一個 id x2：各算各的 330、440（%s）" % [_tokens])
	# 另一個專案開了新的 session（開場後才出現）
	_save(c, "sC", [_user("u1", now + 2), _gem("y1", now + 3, _tok(5000, 500))], now + 3)
	u.poll_now()
	_check(_tokens.size() == 2, "還沒掃到新檔：先不讀")
	u.scan_now()
	u.poll_now()
	_check(_tokens.size() == 3 and _tokens.back() == 5500, "掃到另一個專案的新 session：從頭算 5500（%s）" % [_tokens])
	_check(int(u.totals.total) == 330 + 440 + 5500, "三個 session 加總，沒有重算（%d）" % int(u.totals.total))
	# 同一個 session 被複製成另一個檔（sessionId 一樣）：不重算
	var dup := _chats(home, "hashB").path_join("session-c-copy.json")
	_save(dup, "sC", [_user("u1", now + 2), _gem("y1", now + 3, _tok(5000, 500))], now + 3)
	u.scan_now()
	u.poll_now()
	_check(_tokens.size() == 3, "同一個 sessionId 的複本：不重算（%s）" % [_tokens])
	# resume 帶過來的舊訊息（時間比開場早）：新檔裡也不算
	var resumed := _chats(home, "hashB").path_join("session-resumed.json")
	_save(resumed, "sR", [_gem("old1", now - 7200, _tok(90000, 9000)), _gem("new1", now + 4, _tok(700, 70))], now + 4)
	u.scan_now()
	u.poll_now()
	_check(_tokens.size() == 4 and _tokens.back() == 770, "新檔裡開場前的舊訊息不算、開場後的 770 照算（%s）" % [_tokens])
	u.free()


func _test_malformed(home: String, now: float) -> void:
	print("malformed / truncated files")
	var good := _chats(home, "p").path_join("session-good.json")
	var bad := _chats(home, "p").path_join("session-bad.json")
	var arr := _chats(home, "p").path_join("session-array.json")
	_save(good, "sG", [_gem("g1", now - 60, _tok(1000, 100))], now - 60)
	_write(bad, "{\"sessionId\": \"sX\", \"messages\": [{\"id\": \"m1\", \"tokens\": {\"input\": 5")   # 寫到一半
	_write(arr, "[1, 2, 3]")
	var u := GeminiCliUsage.new()
	_watch(u)
	u.start(home)
	await process_frame
	_check(u.snapshot().sessions == 3 and _tokens.is_empty(), "開場：壞掉的檔不當掉")
	_save(good, "sG", [_gem("g1", now - 60, _tok(1000, 100)), _gem("g2", now + 1, _tok(600, 60))], now + 1)
	u.poll_now()
	_check(_tokens == [660], "好的檔照讀：壞掉的不擋別的檔（%s）" % [_tokens])
	# 壞掉的檔寫完了：開場後才寫的訊息照算，開場前的（m1 沒寫時間、檔開場就在）當基準
	_save(bad, "sX", [{"id": "m1", "tokens": _tok(5000, 0)}, _gem("m2", now + 2, _tok(800, 80))], now + 2)
	u.poll_now()
	_check(_tokens == [660, 880], "寫完的檔：開場後的 880 照算、開場前沒時間的 m1 不算（%s）" % [_tokens])
	# 各種壞掉的訊息
	var junk: Array = [
		"not a message", 42, null,
		{"id": "j1", "type": "gemini"},                                     # 沒有 tokens
		{"id": "j2", "type": "gemini", "tokens": null},
		{"id": "j3", "type": "gemini", "tokens": "lots"},
		{"id": "j4", "type": "gemini", "tokens": {"input": "x", "total": null}},
		{"id": "j5", "type": "gemini", "tokens": {}},
		{"id": 7, "type": "gemini", "tokens": {"total": 70}, "timestamp": _iso(now + 3)},   # id 是數字：照算
	]
	_save(good, "sG", [_gem("g1", now - 60, _tok(1000, 100)), _gem("g2", now + 1, _tok(600, 60))] + junk, now + 3)
	u.poll_now()
	_check(_tokens == [660, 880, 70], "壞掉的訊息跳過、id 是數字的照算 70（%s）" % [_tokens])
	# messages 不是陣列、整個檔被截斷、空檔
	_write(good, "{\"sessionId\": \"sG\", \"messages\": \"oops\"}")
	u.poll_now()
	_write(good, "")
	u.poll_now()
	_write(good, "{\"sessionId\": \"sG\", \"mess")
	u.poll_now()
	_check(_tokens.size() == 3 and u.state == "idle", "messages 不是陣列、空檔、截斷：不當掉、不算")
	# 截斷之後又寫好了：之前算過的不重算，新的照算
	_save(good, "sG", [_gem("g1", now - 60, _tok(1000, 100)), _gem("g2", now + 1, _tok(600, 60)), _gem("g9", now + 9, _tok(90, 9))], now + 9)
	u.poll_now()
	_check(_tokens == [660, 880, 70, 99], "寫好了：只算新的 99（%s）" % [_tokens])
	# 太大的檔不讀
	_check(GeminiCliUsage._parse(good, GeminiCliUsage.MAX_FILE + 1) == null, "超過 MAX_FILE 的檔不讀")
	u.free()


## 缺欄位、數字變小（session 從頭來、檔被重寫）：不變負的、不重算；同一則變大只補差額。
func _test_partial_and_monotonic(home: String, now: float) -> void:
	print("partial fields + non-monotonic")
	var path := _chats(home, "q").path_join("session-m.json")
	_save(path, "sM", [_user("u0", now - 30)], now - 30)
	var u := GeminiCliUsage.new()
	_watch(u)
	u.start(home)
	await process_frame
	# 只有 output（沒 input、沒 total）
	_save(path, "sM", [_user("u0", now - 30), _gem("a", now + 1, {"output": 250})], now + 1)
	u.poll_now()
	_check(_tokens == [250], "只有 output：吃 250（%s）" % [_tokens])
	# 同一則的數字變大（串流中先寫一次、寫完再更新）：只補差額
	_save(path, "sM", [_user("u0", now - 30), _gem("a", now + 1, {"input": 1000, "output": 300})], now + 2)
	u.poll_now()
	_check(_tokens == [250, 1050], "同一則變大：只補 1300 − 250 = 1050（%s）" % [_tokens])
	# 同一則變小：不倒扣、不發
	_save(path, "sM", [_user("u0", now - 30), _gem("a", now + 1, {"input": 10, "output": 5})], now + 3)
	u.poll_now()
	_check(_tokens == [250, 1050] and u.last_delta == 0, "同一則變小：不倒扣、不發（%s）" % [_tokens])
	_check(int(u.totals.total) == 1300 and int(u.totals.input) == 1000, "累計不會變少（%s）" % [u.totals])
	# 變小之後又回到原本的數字：不重算（記的是最大值）
	_save(path, "sM", [_user("u0", now - 30), _gem("a", now + 1, {"input": 1000, "output": 300})], now + 4)
	u.poll_now()
	_check(_tokens == [250, 1050], "回到原本的數字：不重算")
	# total 寫 0、其他有數字：當沒寫 total
	_save(path, "sM", [_gem("a", now + 1, {"input": 1000, "output": 300}), _gem("b", now + 5, {"input": 40, "output": 2, "total": 0})], now + 5)
	u.poll_now()
	_check(_tokens == [250, 1050, 42], "total 0：用 input + output 42（%s）" % [_tokens])
	# 整個 session 從頭來（/clear：訊息全部拿掉）
	_save(path, "sM", [], now + 6)
	u.poll_now()
	_check(_tokens.size() == 3 and int(u.totals.total) == 1342, "訊息全拿掉：不變負的（%d）" % int(u.totals.total))
	# tokens 全部是 0 的訊息：沒有 reply
	var replies := _replies
	_save(path, "sM", [_gem("z", now + 7, _tok(0, 0))], now + 7)
	u.poll_now()
	_check(_replies == replies and _tokens.size() == 3, "全是 0 的訊息：不發 reply、tokens")
	u.free()


func _test_busy(home: String, now: float) -> void:
	print("busy / idle")
	var a := _chats(home, "r").path_join("session-a.json")
	var b := _chats(home, "r").path_join("session-b.json")
	_save(a, "sA", [_user("u1", now - 5)], now - 5)   # 開場時 a 在等 Gemini 回
	_save(b, "sB", [_gem("g1", now - 50, _tok(10, 1))], now - 50)
	var u := GeminiCliUsage.new()
	_watch(u)
	u.start(home)
	await process_frame
	_check(u.state == "busy" and _states == ["busy"], "開場：最後一則是 user → 在忙（%s）" % [_states])
	# a 回了、但還要跑工具
	_save(a, "sA", [_user("u1", now - 5), _gem("g1", now + 1, _tok(100, 10), [{"id": "t1", "name": "run_shell_command", "status": "success"}])], now + 1)
	u.poll_now()
	_check(u.state == "busy", "gemini 帶 toolCalls：工具跑完還會接著回 → 照樣在忙")
	# b 也開始一輪，a 做完：b 還在跑 → 照樣在忙
	_save(b, "sB", [_gem("g1", now - 50, _tok(10, 1)), _user("u2", now + 2)], now + 2)
	_save(a, "sA", [_user("u1", now - 5), _gem("g1", now + 1, _tok(100, 10), [{"id": "t1"}]), _gem("g2", now + 3, _tok(200, 20))], now + 3)
	u.poll_now()
	_check(u.state == "busy" and not _states.has("idle"), "a 做完、b 還在跑：照樣在忙（%s）" % [_states])
	_save(b, "sB", [_gem("g1", now - 50, _tok(10, 1)), _user("u2", now + 2), {"id": "i1", "type": "info", "content": "Request cancelled."}], now + 4)
	u.poll_now()
	_check(u.state == "idle" and _states.back() == "idle", "b 取消了（info）：閒著（%s）" % [_states])
	# 在忙卻很久沒寫：當作 Gemini 被關掉了
	_save(a, "sA", [_user("u9", now + 5)], now + 5)
	u.poll_now()
	_check(u.state == "busy", "a 又開始")
	u.now_offset = GeminiCliUsage.BUSY_STALE_SEC + 30.0
	u.poll_now()
	_check(u.state == "idle", "在忙卻 %.0f 秒都沒寫：閒著" % GeminiCliUsage.BUSY_STALE_SEC)
	u.now_offset = 0.0
	# 在忙的檔不見了
	_save(a, "sA", [_user("u10", now + 6)], now + 6)
	u.poll_now()
	DirAccess.remove_absolute(a)
	u.poll_now()
	_check(u.state == "idle" and u.snapshot().sessions == 1, "在忙的檔不見了：閒著、少一個 session")
	u.free()


## 開遊戲時還沒有 ~/.gemini/tmp，之後第一次用 Gemini CLI：不當掉，第一個 session 從頭算。
func _test_appears_later(home: String, now: float) -> void:
	print("gemini appears later")
	var u := GeminiCliUsage.new()
	_watch(u)
	u.start(home)
	_check(not u.available, "開場沒有：等")
	_save(_chats(home, "first").path_join("session-1.json"), "s1", [_user("u1", now + 1), _gem("g1", now + 2, _tok(3000, 300))], now + 2)
	u._process(GeminiCliUsage.POLL_SEC + 0.01)   # 資料夾出現：馬上掃、讀
	_check(u.available and _tokens == [3300], "第一個 session 從頭讀：吃 3300（%s）" % [_tokens])
	u.free()
	await process_frame


## Windows：目錄是反斜線、結尾多一個斜線（C:\Users\x\.gemini\）：照樣找得到、讀得到，路徑一律正斜線。
func _test_windows_home(home: String, now: float) -> void:
	print("windows-style home")
	var path := _chats(home, "w").path_join("session-w.json")
	_save(path, "sW", [_gem("g1", now - 60, _tok(100, 10))], now - 60)
	var back := home.replace("/", "\\") + "\\"
	_check(GeminiCliUsage.detected(back), "反斜線＋結尾斜線：detected")
	var u := GeminiCliUsage.new()
	_watch(u)
	u.start(back)
	await process_frame
	_check(u.home == home.replace("\\", "/") and not u.home.contains("\\"), "home 統一成正斜線、去掉結尾：%s" % u.home)
	_save(path, "sW", [_gem("g1", now - 60, _tok(100, 10)), _gem("g2", now + 1, _tok(500, 50))], now + 1)
	u.poll_now()
	u.scan_now()
	u.scan_now()
	u.poll_now()
	_check(_tokens == [550] and u.snapshot().sessions == 1, "照常算 550、同一個檔只登記一次（%s）" % [_tokens])
	u.free()


## 只開 tmp/*/chats/session-*.json：登入檔、設定、checkpoint、logs 都不碰。
func _test_only_session_files(home: String, now: float) -> void:
	print("reads only session files")
	_write(home.path_join("oauth_creds.json"), "{\"access_token\": \"SECRET\"}")
	_write(home.path_join("settings.json"), "{}")
	_write(home.path_join(".env"), "GEMINI_API_KEY=SECRET")
	_write(home.path_join("tmp/p/logs.json"), "[]")
	_write(_chats(home, "p").path_join("checkpoint-mytag.json"), "[]")
	_write(_chats(home, "p").path_join("notes.txt"), "x")
	_save(_chats(home, "p").path_join("session-ok.json"), "sOK", [_gem("g1", now, _tok(1, 1))], now)
	var u := GeminiCliUsage.new()
	u.start(home)
	var paths: Array = u._files.keys()
	_check(paths.size() == 1 and String(paths[0]).get_file() == "session-ok.json", "只登記 session-ok.json（%s）" % [paths])
	u.free()
