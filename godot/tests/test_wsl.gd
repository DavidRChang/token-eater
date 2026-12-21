extends SceneTree
## WSL 裡的 Claude（WslClaude.gd，2026-11-27）headless 測試：假的 distro 是暫存資料夾裡的一棵樹（unc 換掉），「哪些在跑」用假的 lister。
## 驗：沒裝 WSL 就不再問、開場前的紀錄不算、沒有活著的 session 不讀、session 開著才算硬幣跟狀態、session 關了最後讀一次就停手、
## distro 停了馬上停手（再碰會把它叫醒）、沒在跑的 distro 一個檔都不碰。不碰真的 WSL、不碰玩家的 ~/.claude。
##   godot --headless --path godot -s res://tests/test_wsl.gd
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。

var _fails := 0
var _running := PackedStringArray()   # 假的「哪些 distro 在跑」
var _installed := PackedStringArray(["Ubuntu"])
var _asked := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	_run.call_deferred()


func _lister(args: Array) -> PackedStringArray:
	_asked += 1
	return _running if args.has("--running") else _installed


func _put(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _append(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.READ_WRITE)
	f.seek_end()
	f.store_string(text)
	f.close()


func _line(mid: String, sid: String) -> String:
	return JSON.stringify({"type": "assistant", "sessionId": sid, "requestId": "r-" + mid, "timestamp": "2026-11-27T10:00:00.000Z",
		"message": {"id": mid, "model": "claude-x", "usage": {"input_tokens": 100, "output_tokens": 50,
			"cache_creation_input_tokens": 0, "cache_read_input_tokens": 0}}}) + "\n"


## 跑一輪背景檢查、等它跑完、套用（tick 兩次：排、收）。
func _scan(w: WslClaude) -> void:
	w._next_run = 0
	w.tick()
	while w._task >= 0 and not WorkerThreadPool.is_task_completed(w._task):
		OS.delay_msec(5)
	w.tick()


func _run() -> void:
	var tmp := OS.get_user_data_dir().path_join("test_wsl")
	if DirAccess.dir_exists_absolute(tmp):
		OS.move_to_trash(tmp)
	var home := tmp.path_join("Ubuntu/home/dev")
	var dir := home.path_join(".claude")
	var sid := "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
	var log := dir.path_join("projects/-home-dev-app/%s.jsonl" % sid)
	_put(log, _line("old", sid))
	DirAccess.make_dir_recursive_absolute(dir.path_join("sessions"))
	DirAccess.make_dir_recursive_absolute(tmp.path_join("Debian/home/x/.claude/projects"))   # 沒在跑的 distro

	print("no WSL at all")
	var none := WslClaude.new()
	none.unc = tmp.path_join("%s")
	_installed = PackedStringArray()
	none.lister = _lister
	_scan(none)
	_check(none.disabled, "第一次就一個 distro 都沒裝：這次不再問")
	_asked = 0
	_scan(none)
	_check(_asked == 0, "停用之後不再叫 wsl.exe")
	_installed = PackedStringArray(["Ubuntu", "Debian"])

	print("distro running, Claude closed")
	var w := WslClaude.new()
	w.unc = tmp.path_join("%s")
	w.lister = _lister
	_running = PackedStringArray(["Ubuntu"])
	_scan(w)
	_check(not w.disabled and w.running == PackedStringArray(["Ubuntu"]), "看到 Ubuntu 在跑（%s）" % str(w.running))
	_check(w.roots.has(dir) and not w.roots[dir].live, "找到 /home/dev/.claude，沒有 session 開著 = 不讀")
	_check(not w.roots.has(tmp.path_join("Debian/home/x/.claude")), "沒在跑的 Debian 一個檔都不碰")
	_append(log, _line("between", sid))
	_check(w.poll(0).is_empty() and w.state() == "idle", "不活著：poll 什麼都不讀、狀態 idle")

	print("Claude opens in WSL")
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	_put(dir.path_join("sessions/4242.json"), JSON.stringify({"pid": 4242, "sessionId": sid, "cwd": "/home/dev/app",
		"status": "busy", "statusUpdatedAt": now_ms, "updatedAt": now_ms}))
	_scan(w)
	_check(w.roots[dir].live == false, "還沒到 DORMANT_SEC：不會每 10 秒去碰它的檔（%s）" % str(w.roots[dir].live))
	w._seen_at["Ubuntu"] = -10000000   # 時間到了
	_scan(w)
	_check(w.roots[dir].live, "DORMANT_SEC 到了再看：有 session 開著 = 活的")
	var recs := w.poll(now_ms)
	_check(recs.size() == 1, "baseline 之後才寫的那一則算（開場前的 old 不算）：%d 則" % recs.size())
	_check(w.state() == "busy", "狀態跟著 WSL 的 session：busy")
	_append(log, _line("new1", sid))
	_check(w.poll(now_ms).size() == 1, "活著時每輪讀新的一則")

	print("Claude closes")
	_append(log, _line("last", sid))
	DirAccess.remove_absolute(dir.path_join("sessions/4242.json"))
	_check(w.poll(now_ms).size() == 1, "session 檔不見了：最後幾行照樣讀到")
	_check(not w.roots[dir].live and w.state() == "idle", "然後停手（distro 才能自己睡）")
	_append(log, _line("after", sid))
	_check(w.poll(now_ms).is_empty(), "停手之後不再讀")

	print("distro stops while Claude is open")
	_put(dir.path_join("sessions/4243.json"), JSON.stringify({"pid": 4243, "sessionId": sid, "cwd": "/home/dev/app",
		"status": "idle", "statusUpdatedAt": now_ms, "updatedAt": now_ms}))
	w._seen_at["Ubuntu"] = -10000000
	_scan(w)
	_check(w.roots[dir].live, "又開了一個 session：活的")
	_running = PackedStringArray()
	_scan(w)
	_check(not w.roots[dir].live and w.running.is_empty(), "wsl.exe 說它停了：馬上停手")
	_running = PackedStringArray(["Ubuntu"])
	_scan(w)
	_check(w.roots[dir].live, "再開起來（剛開始跑的那輪就看）：又是活的")
	w.close()
	OS.move_to_trash(tmp)
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)
