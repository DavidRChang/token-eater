extends SceneTree
## 「Claude 需要你」（2026-11-27 Clawd on Desk 研究）headless 測試：做完那聲什麼時候響、設定頁開關擋不擋得住 ask／done、
## 「?」冒出來時點雞挑哪個 session 的視窗。假的 Claude 目錄在暫存資料夾（CLAUDE_CONFIG_DIR），不碰玩家的 ~/.claude。
##   godot --headless --path godot -s res://tests/test_needs_you.gd
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。

const MainScript := preload("res://scripts/Main.gd")

class FakePass extends "res://scripts/WinPassthrough.gd":
	var calls: Array = []
	func focus_process(pid: int, hint: String) -> bool:
		calls.append([pid, hint])
		return true

var _fails := 0
var _sfx: Sfx


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var cfg := AppConfig.new()
	cfg.sound = true
	cfg.volume = 0.7
	_sfx = Sfx.new()
	_sfx.cfg = cfg
	root.add_child(_sfx)
	await process_frame
	_test_alert_switch(cfg)
	_test_done(cfg)
	_test_jump()
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


## 有沒有真的播（Sfx._last 只在過了所有關卡、真的要播時才記）。
func _played(cue: String) -> bool:
	return _sfx._last.has(cue)


func _test_alert_switch(cfg: AppConfig) -> void:
	print("alert switch")
	_check(Sfx.CUES.has("done") and Sfx.length("done") > 0.5, "有 done 這個音效（%.2f 秒）" % Sfx.length("done"))
	_sfx._last.clear()
	cfg.alert_sound = false
	Sfx.play("done")
	Sfx.play("ask")
	Sfx.play("cluck")
	_check(not _played("done") and not _played("ask"), "開關關著：做完、「?」都不響")
	_check(_played("cluck"), "開關只管這兩聲：點雞的咯照響")
	_sfx._last.clear()
	cfg.alert_sound = true
	Sfx.play("done")
	Sfx.play("ask")
	_check(_played("done") and _played("ask"), "開關開著：兩聲都響")
	_sfx._last.clear()
	cfg.sound = false
	Sfx.play("done")
	_check(not _played("done"), "總靜音蓋過提醒聲")
	cfg.sound = true


func _test_done(cfg: AppConfig) -> void:
	print("done sound (Main._on_claude_state)")
	var m: Node = MainScript.new()
	m.cfg = cfg
	var steps := [
		["忙 25 秒做完 → 響", [["busy", 0.0], ["idle", 25.0]], true],
		["忙 5 秒就回完（你多半還盯著）→ 不響", [["busy", 30.0], ["idle", 35.0]], false],
		["問你、你按 Esc 取消（等你 → 閒）→ 不響", [["busy", 40.0], ["waiting", 70.0], ["idle", 71.0]], false],
		["問你、你回了、又忙一陣才做完 → 響（從第一次忙開始算）", [["busy", 100.0], ["waiting", 105.0], ["busy", 110.0], ["idle", 121.0]], true],
	]
	for st in steps:
		_sfx._last.clear()
		for e in st[1]:
			m._on_claude_state(String(e[0]), float(e[1]))
		_check(_played("done") == bool(st[2]), String(st[0]))
	m.free()


func _put(path: String, d: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()


func _test_jump() -> void:
	print("click the hen while \"?\" is up (Main._jump_to_waiting)")
	var tmp := OS.get_user_data_dir().path_join("test_needs_you")
	if DirAccess.dir_exists_absolute(tmp):
		OS.move_to_trash(tmp)
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	var sid := "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeee0%d"
	_put(tmp.path_join("sessions/111.json"), {"pid": 111, "sessionId": sid % 1, "cwd": "C:\\work\\old-proj", "status": "waiting", "statusUpdatedAt": now_ms - 60000})
	_put(tmp.path_join("sessions/222.json"), {"pid": 222, "sessionId": sid % 2, "cwd": "C:\\work\\token eater", "status": "waiting", "statusUpdatedAt": now_ms - 5000})
	_put(tmp.path_join("sessions/333.json"), {"pid": 333, "sessionId": sid % 3, "cwd": "C:\\work\\busy-one", "status": "busy", "statusUpdatedAt": now_ms - 1000})
	_put(tmp.path_join("sessions/444.key.json"), {"pid": 444, "status": "waiting", "statusUpdatedAt": now_ms})   # 名字不是「數字.json」：不讀
	var old_env := OS.get_environment("CLAUDE_CONFIG_DIR")
	OS.set_environment("CLAUDE_CONFIG_DIR", tmp)
	var m: Node = MainScript.new()
	var fake := FakePass.new()
	m._pass = fake
	m._jump_to_waiting()
	_check(fake.calls == [[222, "token eater"]], "挑最近變成「在等你」的那個，帶它的資料夾名（%s）" % str(fake.calls))
	_put(tmp.path_join("sessions/222.json"), {"pid": 222, "sessionId": sid % 2, "cwd": "C:\\work\\token eater", "status": "busy", "statusUpdatedAt": now_ms})
	_put(tmp.path_join("sessions/111.json"), {"pid": 111, "sessionId": sid % 1, "cwd": "C:\\work\\old-proj", "status": "idle", "statusUpdatedAt": now_ms})
	fake.calls.clear()
	m._jump_to_waiting()
	_check(fake.calls.is_empty(), "沒有在等你的就什麼都不做")
	m.free()
	OS.set_environment("CLAUDE_CONFIG_DIR", old_env)
	OS.move_to_trash(tmp)
