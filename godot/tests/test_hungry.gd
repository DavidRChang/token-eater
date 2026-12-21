extends SceneTree
## 「別浪費」提醒（2026-12-08 David；HungerNudge）headless 測試：什麼時候該喊餓、那句話怎麼寫、
## 主視窗的雞冒哪種泡泡（閒著 = 對話框、睡著 = 作夢、在忙／開關關著 = 不冒）、滑鼠移上去的字、別家帳號的雞（月繳）。
## 家目錄指到暫存資料夾：不碰玩家的 ~/.claude、~/.codex、~/.grok。
##   godot --headless --path godot -s res://tests/test_hungry.gd
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。

const H := 3600.0

var _fails := 0
var _tmp := ""
var _env := {}


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_tmp = OS.get_user_data_dir().path_join("test_hungry")
	if DirAccess.dir_exists_absolute(_tmp):
		OS.move_to_trash(_tmp)
	DirAccess.make_dir_recursive_absolute(_tmp)
	for k in ["HOME", "USERPROFILE", "CLAUDE_CONFIG_DIR", "CODEX_HOME", "GROK_HOME", "ANTIGRAVITY_HOME"]:
		_env[k] = OS.get_environment(k)
	var home := _tmp.path_join("home")
	DirAccess.make_dir_recursive_absolute(home)
	OS.set_environment("HOME", home)
	OS.set_environment("USERPROFILE", home)
	OS.set_environment("CLAUDE_CONFIG_DIR", home.path_join(".claude"))
	OS.set_environment("CODEX_HOME", home.path_join(".codex"))
	OS.set_environment("GROK_HOME", home.path_join(".grok"))
	OS.set_environment("ANTIGRAVITY_HOME", home.path_join(".gemini/antigravity"))
	_test_rules()
	await _test_main()
	await _test_coop(home)
	for k in _env:
		if String(_env[k]) == "":
			OS.unset_environment(k)
		else:
			OS.set_environment(k, _env[k])
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _until(cond: Callable, sec: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		if cond.call():
			return true
		await process_frame
	return bool(cond.call())


# ---------------------------------------------------------------- [1] 規則、那句話

func _test_rules() -> void:
	print("[1] HungerNudge 規則")
	var now := 1000000.0
	var wk := HungerNudge.WEEK_MIN
	_check(HungerNudge.should_nudge(60.0, now + 23.0 * H, wk, now), "23 小時後重置、還剩 40%：提醒")
	_check(not HungerNudge.should_nudge(60.0, now + 25.0 * H, wk, now), "25 小時後：還不提醒")
	_check(HungerNudge.should_nudge(90.0, now + 5.0 * H, wk, now), "剛好還剩 10%：提醒")
	_check(not HungerNudge.should_nudge(91.0, now + 5.0 * H, wk, now), "只剩 9%：不吵")
	_check(not HungerNudge.should_nudge(100.0, now + 5.0 * H, wk, now), "用完了：不提醒")
	_check(not HungerNudge.should_nudge(60.0, now - 10.0, wk, now), "重置時間過了（主視窗的值還沒更新）：不提醒")
	_check(not HungerNudge.should_nudge(60.0, 0.0, wk, now), "不知道什麼時候重置：不提醒")
	_check(not HungerNudge.should_nudge(60.0, now + 2.0 * H, 300, now), "5 小時的額度：不提醒")
	_check(HungerNudge.should_nudge(60.0, now + 2.0 * H, HungerNudge.MONTH_MIN, now), "Grok 月繳：提醒")
	_check(not HungerNudge.wants({}, now) and not HungerNudge.wants({"pct": 10.0, "resets_at": now + H}, now), "沒有資料、不知道是哪種額度：不提醒")
	_check(HungerNudge.wants({"pct": 10.0, "resets_at": now + H, "minutes": wk}, now), "wants：字典版")
	_check(HungerNudge.hours_left(now + 4.2 * H, now) == 5 and HungerNudge.hours_left(now + 60.0, now) == 1, "小時往上取、最少 1")
	_check(HungerNudge.left_pct(62.6) == 37, "剩下的 % 往下取")
	var week := HungerNudge.tip_text(63.0, now + 4.5 * H, wk, now)
	var month := HungerNudge.tip_text(63.0, now + 4.5 * H, HungerNudge.MONTH_MIN, now)
	_check(week.contains("37%") and week.contains("5") and not week.contains("%d"), "那句話：%s" % week)
	_check(month != week and month.contains("37%"), "月繳那句不一樣：%s" % month)
	_check(Juice.preset(null, "hungry").has("size") and Juice.named("hungry", "off").get("off", false), "Juice 有 hungry 這個時刻（A、off）")


# ---------------------------------------------------------------- [2] 主視窗的雞

func _test_main() -> void:
	print("[2] Main：主視窗的雞")
	AppConfig._data_arg = _tmp.path_join("data_main")
	DirAccess.make_dir_recursive_absolute(AppConfig._data_arg)
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(main)
	await _wait(0.3)
	if main._session != null:
		main._session.set_process(false)
	var hen: Hen = main.hen
	var now := Time.get_unix_time_from_system()
	var all := SessionUsage.WEEKLY_ALL
	_check(main.cfg.hungry_nudge, "開關預設開")
	main._on_session_usage(30.0, now + 2.0 * H)
	main._on_weekly_usage(all, 60.0, now + 30.0 * H)
	await _wait(1.5)
	_check(hen.hungry_mode() == "" and main._fx.live_count("hungry") == 0, "30 小時後才重置：不冒")
	main._on_weekly_usage(all, 60.0, now + 5.0 * H)
	var up: bool = await _until(func(): return hen.hungry_mode() == "speak", 4.0)
	_check(up and main._fx.live_count("hungry") == 1, "5 小時後重置、還剩 40%%：閒著冒對話框（%s）" % hen.hungry_mode())
	await _wait(0.2)
	var r: Rect2 = hen.hungry_rect()
	_check(r.has_area() and JuiceFx.BOUNDS.encloses(r.grow(-2.0)), "泡泡在視窗裡（%s）" % str(r))
	_check(main._hit_at(main.world.to_global(r.get_center())), "泡泡接得到滑鼠（不穿透）")
	_check(main.hungry_tip_text() == "", "滑鼠不在上面：沒有字")
	main.hungry_hover_override = 1
	await process_frame
	await process_frame
	var tip: String = main.hungry_tip_text()
	_check(tip == HungerNudge.tip_text(60.0, now + 5.0 * H, HungerNudge.WEEK_MIN, Time.get_unix_time_from_system()) and tip.contains("40%"), "滑鼠移上去：%s" % tip)
	var tr: Rect2 = main._hungry_tip.get_rect()
	_check(tr.size.x <= 340.0 and tip.count("\n") == 1, "那句話分兩行、不比視窗寬（%s）" % str(tr.size))   # headless 沒有視窗尺寸：只看寬度，位置看 hungry_shot
	main.hungry_hover_override = 0
	await process_frame
	_check(main.hungry_tip_text() == "", "滑鼠離開：收起來")
	main.hungry_hover_override = -1

	hen.set_claude_state("busy")
	var gone: bool = await _until(func(): return hen.hungry_mode() == "", 1.0)
	_check(gone, "Claude 開始忙（在餵她了）：收起來")
	var dots: bool = await _until(func(): return hen.think_mode() == "dots", 3.0)
	_check(dots and hen.hungry_mode() == "", "換想事情的泡泡，兩顆不同時在")
	hen.set_claude_state("idle")
	var back: bool = await _until(func(): return hen.hungry_mode() == "speak", 6.0)
	_check(back and hen.think_mode() == "", "Claude 閒下來：又喊餓")

	main._on_hungry_toggled(false)
	gone = await _until(func(): return hen.hungry_mode() == "", 1.0)
	_check(gone and not main.cfg.hungry_nudge, "設定頁關掉：不冒")
	main._on_hungry_toggled(true)
	back = await _until(func(): return hen.hungry_mode() == "speak", 3.0)
	_check(back, "再打開：又冒")

	main._on_weekly_usage(all, 95.0, now + 5.0 * H)
	gone = await _until(func(): return hen.hungry_mode() == "", 1.0)
	_check(gone, "用到只剩 5%：收起來")
	main._on_weekly_usage(all, 60.0, now + 5.0 * H)
	await _until(func(): return hen.hungry_mode() == "speak", 3.0)

	hen.set_nap("limit", true)
	var dream: bool = await _until(func(): return hen.hungry_mode() == "dream", 4.0)
	_check(dream, "睡著（session 用完打盹）：換作夢的雲（%s）" % hen.hungry_mode())
	hen.set_nap("limit", false)
	back = await _until(func(): return hen.hungry_mode() == "speak", 6.0)
	_check(back, "醒來：換回對話框")

	main._meeting_until = now + 600.0
	gone = await _until(func(): return hen.hungry_mode() == "", 1.0)
	_check(gone, "會議模式：不冒")
	main._meeting_until = 0.0
	main.queue_free()
	await _wait(0.2)


# ---------------------------------------------------------------- [3] 別家帳號的雞（CoopHen）

func _test_coop(home: String) -> void:
	print("[3] CoopHen：Grok 月繳")
	var cfg := AppConfig.load_default()
	var coop := CoopHen.new()
	var dir := home.path_join(".grok")
	DirAccess.make_dir_recursive_absolute(dir)
	coop.setup(cfg, {"id": "grok|test", "service": "grok", "dir": dir, "letter": "A", "label": "Grok"})
	root.add_child(coop)
	for i in 3:
		await process_frame
	var now := Time.get_unix_time_from_system()
	coop._on_limits({}, {"pct": 50.0, "resets_at": now + 3.0 * H, "minutes": HungerNudge.MONTH_MIN}, false)
	var up: bool = await _until(func(): return coop.hen.hungry_mode() == "speak", 5.0)
	_check(up, "只有每月額度、3 小時後重置、還剩 50%%：冒對話框（%s）" % coop.hen.hungry_mode())
	await _wait(0.2)
	var r: Rect2 = coop.hen.hungry_rect()
	_check(coop._hit_at(coop.world.to_global(r.get_center())), "泡泡接得到滑鼠")
	coop.hungry_hover_override = 1
	await process_frame
	await process_frame
	var tip: String = coop.hungry_tip_text()
	_check(tip == HungerNudge.tip_text(50.0, now + 3.0 * H, HungerNudge.MONTH_MIN, Time.get_unix_time_from_system()) and tip.contains("50%"), "滑鼠移上去（每月）：%s" % tip)
	coop.hungry_hover_override = -1
	coop._on_limits({"pct": 50.0, "resets_at": now + H, "minutes": 300}, {"pct": 50.0, "resets_at": now + 3.0 * 86400.0, "minutes": HungerNudge.WEEK_MIN}, false)
	var gone: bool = await _until(func(): return coop.hen.hungry_mode() == "", 1.0)
	_check(gone, "兩個額度都有、每週的還有 3 天：不冒（5 小時那個快重置不算）")
	coop._on_limits({"pct": 50.0, "resets_at": now + H, "minutes": 300}, {"pct": 50.0, "resets_at": now + 6.0 * H, "minutes": HungerNudge.WEEK_MIN}, false)
	up = await _until(func(): return coop.hen.hungry_mode() == "speak", 4.0)
	_check(up, "每週的 6 小時後重置：冒")
	coop.queue_free()
	await _wait(0.2)
