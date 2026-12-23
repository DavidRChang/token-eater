extends SceneTree
## Rubbing the pet's head with the mouse, no button held (Hen.rub, HenRig.set_blush), headless:
##   godot --headless --path godot -s res://tests/test_hover_rub.gd
## [1] every built-in pet, every level: the cheeks are on the head; a custom rig without "ellipse" / "cheeks" works too
## [2] Hen.rub: what counts as a rub, blush + closed eyes + hearts + friendship points, and back to normal
## [3] the main window and a second pet's window: hovering works, holding the button (drag) does not rub, the window stays put
## Prints "ALL OK" and exits 0 when everything passes, else FAIL lines and exit 1.

var _fails := 0
var _tmp := ""
var _t := 100.0   # the clock handed to Hen.rub


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	_run()


func _run() -> void:
	_tmp = OS.get_user_data_dir().path_join("test_hover_rub")
	if DirAccess.dir_exists_absolute(_tmp):
		OS.move_to_trash(_tmp)
	DirAccess.make_dir_recursive_absolute(_tmp.path_join("data"))
	AppConfig._data_arg = _tmp.path_join("data")
	var strict: Variant = AppConfig.test_overrides.get("strict_privacy")
	AppConfig.test_overrides["strict_privacy"] = true   # the real Main in [3] reads no agent folder of this computer
	AppConfig.test_overrides["otel_port"] = 43917
	_test_rig()
	await _test_rub()
	await _test_windows()
	AppConfig.test_overrides.erase("otel_port")
	if strict == null:
		AppConfig.test_overrides.erase("strict_privacy")
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


# ---------------------------------------------------------------- [1] the rig

func _test_rig() -> void:
	print("[1] cheeks")
	for dir: String in ["hen", "characters/corgi", "characters/capybara", "characters/dragon"]:
		var rig := HenRig.new()
		root.add_child(rig)
		var bad := [] if rig.setup(null, "res://assets/sprites/%s/" % dir, Hen.CELL) else ["no rig"]
		for lv in [1, 2, 3, 4]:
			rig.set_level(lv)
			var box := rig.head_box(lv)
			if rig._blush.get_child_count() == 0:
				bad.append("Lv%d: no cheeks" % lv)
			for c: Node2D in rig._blush.get_children():
				if not box.has_point(rig.transform * (rig.get_global_transform().affine_inverse() * c.global_position)):
					bad.append("Lv%d: a cheek is off the head" % lv)
		_check(bad.is_empty() and rig.blush() == 0.0, "%s: cheeks on the head at every level, not pink yet %s" % [dir, bad])
		rig.free()
	var plain := HenRig.new()
	root.add_child(plain)
	plain.setup(null, "res://assets/sprites/hen/", Hen.CELL)
	for k: String in plain._anchors:
		plain._anchors[k] = plain._anchors[k].duplicate()
		plain._anchors[k].erase("ellipse")
		plain._anchors[k].erase("cheeks")
	plain.level = 0
	plain.set_level(1)
	_check(plain.head_box(1).get_area() > 0.0 and plain.head_box(1).has_point(plain.anchor_local(1, "eye")) and plain._blush.get_child_count() == 1,
		"a custom rig with only the four needed points: a head and one cheek")
	plain.free()
	var a: Dictionary = {"neck": [30, 30], "beak": [40, 20], "hat": [30, 5], "eye": [35, 18], "ellipse": [30, "x"], "cheeks": [[1, 2], "no"]}
	var clean := CustomPets._clean_anchors(a)
	_check(not clean.has("ellipse") and not clean.has("cheeks") and clean.has("eye"), "a custom pack with broken values: they are dropped, the pet still loads")


# ---------------------------------------------------------------- [2] Hen.rub

## The hand goes from x to x (offsets from the middle of her head, World px) in steps of 4 px, one step per frame of 16 ms.
func _stroke(hen: Hen, from: float, to: float, y := 0.0) -> bool:
	var c := hen.head_rect().get_center()
	var hit := false
	for i in int(absf(to - from) / 4.0) + 1:
		_t += 0.016
		hit = hen.rub(c + Vector2(from + signf(to - from) * 4.0 * i, y), _t) or hit
	return hit


func _rub(hen: Hen, times := 2) -> bool:
	var hit := false
	for i in times:
		hit = _stroke(hen, -20.0, 20.0) or hit
		hit = _stroke(hen, 20.0, -20.0) or hit
	return hit


func _new_coop() -> CoopHen:
	var coop := CoopHen.new()
	coop.setup(AppConfig.new(), {"id": "claude|rub", "service": "claude", "dir": _tmp.path_join("home/.claude2"), "letter": "B", "order": 1, "label": "Claude B"})
	root.add_child(coop)
	await process_frame
	coop.apply_outfit({}, PrizeTable.new(AppConfig.repo_root().path_join("prizes.json")), "none")
	coop.hen.visible = true
	coop.hen.on_snapshot(1, 0.0)
	coop.hen.set_claude_state("idle")
	await process_frame
	return coop


func _test_rub() -> void:
	print("[2] Hen.rub")
	PetBond.reset()
	PetBond.today_override = "2026-12-22"
	var coop := await _new_coop()
	var hen: Hen = coop.hen
	var pts := PetBond.pts("")
	_check(not _stroke(hen, -40.0, 40.0) and not hen.being_rubbed(), "passing over her head once: nothing")
	_t += 5.0
	_check(not _rub_at_offset(hen, Vector2(0.0, 400.0)), "back and forth beside her: nothing")
	_t += 5.0
	var small := false
	for i in 20:
		small = _stroke(hen, -3.0, 3.0) or _stroke(hen, 3.0, -3.0) or small
	_check(not small, "a trembling hand: nothing")
	_t += 5.0
	var slow := false
	for i in 4:
		slow = _stroke(hen, -20.0, 20.0) or slow
		_t += 1.0
		slow = _stroke(hen, 20.0, -20.0) or slow
		_t += 1.0
	_check(not slow and PetBond.pts("") == pts, "strokes with long pauses: nothing")
	_t += 5.0
	_check(_rub(hen) and hen.being_rubbed(), "back and forth over her head: she is being rubbed")
	_check(hen.fx.heart_count() == 1 and PetBond.pts("") == pts + PetBond.AWARDS["rub"], "a heart, +%d friendship" % PetBond.AWARDS["rub"])
	await _wait(0.3)
	_check(hen._rig.blush() > 0.9 and hen._rig.blinking(), "she blushes and closes her eyes")
	_rub(hen)
	_check(hen.fx.heart_count() == 2 and PetBond.pts("") == pts + PetBond.AWARDS["rub"], "going on: more hearts, the points only once a day")
	await _wait(Hen.RUB_HOLD_SEC + HenRig.BLUSH_OUT_SEC + 0.2)
	_check(not hen.being_rubbed() and hen._rig.blush() < 0.05 and not hen._rig.blinking(), "the hand stops: eyes open, the blush fades")
	for st: String in ["sleep", "level_up"]:
		hen.state = st
		_t += 5.0
		_check(not _rub(hen) and not hen.being_rubbed(), "not in the state \"%s\"" % st)
	hen.state = "idle"
	hen.visible = false
	_t += 5.0
	_check(not _rub(hen), "not while she is hidden")
	coop.free()
	PetBond.reset()


func _rub_at_offset(hen: Hen, off: Vector2) -> bool:
	var hit := false
	for i in 3:
		hit = _stroke(hen, -20.0 + off.x, 20.0 + off.x, off.y) or _stroke(hen, 20.0 + off.x, -20.0 + off.x, off.y) or hit
	return hit


# ---------------------------------------------------------------- [3] the windows

## The mouse goes back and forth over her head in that window. Headless it cannot be moved, so the world slides under it;
## what looks at the mouse is the window's own per-frame function.
func _hover(win: Node, w: Window) -> void:
	var c: Vector2 = win.hen.head_rect().get_center()
	var home: Vector2 = win.world.position
	var mouse := Vector2(DisplayServer.mouse_get_position() - (DisplayServer.window_get_position() if win != w else w.position)) / w.content_scale_factor
	for i in 6:
		for x in range(-20, 21, 4):
			win.world.position += mouse - win.world.transform * (c + Vector2(x if i % 2 == 0 else -x, 0.0))
			if win != w:
				win._update_passthrough()
			else:
				win._process(0.0)
	win.world.position = home


func _test_windows() -> void:
	print("[3] main window, second pet")
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await _wait(0.3)
	main._end_session_wait()
	var coop := await _new_coop()
	for win: Node in [main, coop]:
		var name := "the main window" if win == main else "a second pet's window"
		var w: Window = win if win is Window else win.get_window()
		var at := w.position
		win._press_armed = true
		_hover(win, w)
		_check(not win.hen.being_rubbed(), "%s: with the button held (dragging) she is not rubbed" % name)
		win._press_armed = false
		win.hen._rub_seen = -1.0e9
		_hover(win, w)
		_check(win.hen.being_rubbed(), "%s: hovering back and forth rubs her" % name)
		_check(not win._dragging and not win._press_armed and w.position == at, "%s: the window did not move" % name)
	coop.free()
	main.engine.stop()
	main.free()
