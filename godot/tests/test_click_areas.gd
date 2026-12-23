extends SceneTree
## Which parts of a pet's window take the mouse, and how X11 (Linux) is told about them (WinPassthrough.set_areas), headless:
##   godot --headless --path godot -s res://tests/test_click_areas.gd
## [1] WinPassthrough.polygon_of: overlapping areas leave no hole, gaps between areas stay outside
## [2] the main window and a second pet's window: pet, nest and bar take the mouse, the empty corner does not
## [3] XWayland: a mouse that stopped moving counts as gone, so nothing stays hovered after it left for another app
## Prints "ALL OK" and exits 0 when everything passes, else FAIL lines and exit 1.

const WinPassthrough := preload("res://scripts/WinPassthrough.gd")   # not a class_name

var _fails := 0
var _tmp := ""


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	_run()


func _run() -> void:
	_tmp = OS.get_user_data_dir().path_join("test_click_areas")
	if DirAccess.dir_exists_absolute(_tmp):
		OS.move_to_trash(_tmp)
	DirAccess.make_dir_recursive_absolute(_tmp.path_join("data"))
	AppConfig._data_arg = _tmp.path_join("data")
	var strict: Variant = AppConfig.test_overrides.get("strict_privacy")
	AppConfig.test_overrides["strict_privacy"] = true   # the real Main reads no agent folder of this computer
	AppConfig.test_overrides["otel_port"] = 43919
	_test_polygon()
	var was: bool = WinPassthrough._x11
	WinPassthrough._x11 = true
	await _test_windows()
	WinPassthrough._x11 = was
	AppConfig.test_overrides.erase("otel_port")
	if strict == null:
		AppConfig.test_overrides.erase("strict_privacy")
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


## The even-odd rule, as the X server fills the polygon: an odd number of edges to the left of the pixel = inside.
func _inside(line: PackedVector2Array, pixel: Vector2i) -> bool:
	var at := Vector2(pixel) + Vector2(0.5, 0.5)
	var odd := false
	for i in line.size():
		var a := line[i]
		var b := line[(i + 1) % line.size()]
		if (a.y > at.y) != (b.y > at.y) and a.x + (at.y - a.y) / (b.y - a.y) * (b.x - a.x) < at.x:
			odd = not odd
	return odd


func _test_polygon() -> void:
	print("[1] polygon")
	var cases := {
		"one area": [Rect2i(10, 10, 20, 20)],
		"two that overlap": [Rect2i(5, 5, 20, 20), Rect2i(15, 15, 20, 20)],
		"one inside another": [Rect2i(0, 0, 40, 40), Rect2i(10, 10, 5, 5)],
		"side by side, apart and touching": [Rect2i(2, 8, 10, 10), Rect2i(12, 8, 6, 14), Rect2i(30, 4, 8, 30)],
		"the same one twice": [Rect2i(7, 3, 9, 9), Rect2i(7, 3, 9, 9)],
	}
	for name: String in cases:
		var areas: Array[Rect2i] = []
		areas.assign(cases[name])
		var line := WinPassthrough.polygon_of(areas)
		var wrong := 0
		for y in 45:
			for x in 45:
				var want := areas.any(func(r: Rect2i) -> bool: return r.has_point(Vector2i(x, y)))
				if _inside(line, Vector2i(x, y)) != want:
					wrong += 1
		_check(wrong == 0, "%s: every pixel right (%d wrong)" % [name, wrong])
	_check(WinPassthrough.polygon_of([] as Array[Rect2i]).is_empty(), "no area: no line")


func _test_windows() -> void:
	print("[2] main window, second pet")
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(0.3).timeout
	root.size = Vector2i(400, 508)   # headless starts with 64 x 64
	main._end_session_wait()
	var coop := CoopHen.new()
	coop.setup(AppConfig.new(), {"id": "claude|areas", "service": "claude", "dir": _tmp.path_join("home/.claude2"), "letter": "B", "order": 1, "label": "Claude B"})
	root.add_child(coop)
	await create_timer(1.2).timeout   # she is drawn: her window has its click-through now
	coop.hen.visible = true
	for win: Node in [main, coop]:   # still, so the areas stay the same between two looks
		win.set_process(false)
		win.hen.process_mode = Node.PROCESS_MODE_DISABLED
	for win: Node in [main, coop]:
		var name := "the main window" if win == main else "a second pet's window"
		var w: Window = win if win is Window else win.get_window()
		var step := func() -> void:
			if win == main:
				main._update_passthrough()
			else:
				coop._process(0.0)
		step.call()
		_check(not w.mouse_passthrough_polygon.is_empty(), "%s: has its areas" % name)
		var line := w.mouse_passthrough_polygon
		var hen_r: Rect2 = win.world.global_transform * win.hen.hit_rect()
		var nest_r: Rect2 = win.world.global_transform * win._nest_rect()
		var both := hen_r.intersection(nest_r)
		var spots := {"pet": hen_r.get_center(), "nest": nest_r.get_center()}
		if win == coop:   # headless, the main window has no size to put its bar in
			spots["bar"] = win._bar.get_rect().get_center()
		if both.has_area():
			spots["where the pet sits in the nest"] = both.get_center()
		for spot: String in spots:
			_check(win._hit_at(spots[spot]) and _inside(line, Vector2i(spots[spot] * w.content_scale_factor)), "%s: %s takes the mouse" % [name, spot])
		_check(both.has_area(), "%s: pet and nest overlap (else the line above checks nothing)" % name)
		_check(not win._hit_at(Vector2(4, 4)) and not _inside(line, Vector2i(4, 4)), "%s: the empty corner lets it through" % name)
		win._pass.set_areas([] as Array[Rect2])
		_check(w.mouse_passthrough_polygon.is_empty(), "%s: nothing to click: no areas" % name)
		if win == coop:   # headless has no flags for the main window
			_check(w.mouse_passthrough, "%s: ... and all of it lets the mouse through" % name)
			w.size_changed.emit()
			_check(w.mouse_passthrough, "%s: ... also after the window changed size" % name)
		step.call()
		_check(w.mouse_passthrough_polygon == line and not w.mouse_passthrough, "%s: back to the same areas" % name)
	_test_mouse(main)
	coop.free()
	main.engine.stop()
	main.free()


func _test_mouse(main: Node) -> void:
	print("[3] where the mouse is")
	var here := DisplayServer.mouse_get_position()
	var was: bool = WinPassthrough._xwayland
	WinPassthrough._xwayland = true
	WinPassthrough._mouse_at = here + Vector2i(1, 0)
	_check(WinPassthrough.mouse_position() == here, "it moved: known")
	WinPassthrough._mouse_moved -= int(WinPassthrough.STILL_SEC * 1000.0) + 1
	_check(WinPassthrough.mouse_position() == WinPassthrough.NOWHERE and not main._hit_at(main._mouse_point()), "still for %.0f s: gone, it touches nothing" % WinPassthrough.STILL_SEC)
	WinPassthrough._mouse_at = here + Vector2i(1, 0)
	_check(WinPassthrough.mouse_position() == here, "it moves again: known")
	WinPassthrough._xwayland = false
	WinPassthrough._mouse_moved -= int(WinPassthrough.STILL_SEC * 1000.0) + 1
	_check(WinPassthrough.mouse_position() == here, "Windows, macOS, plain X11: always known")
	WinPassthrough._xwayland = was
