extends SceneTree
## Which parts of a pet's window take the mouse, and how X11 (Linux) is told about them (WinPassthrough.set_areas), headless:
##   godot --headless --path godot -s res://tests/test_click_areas.gd
## [1] WinPassthrough.polygon_of: overlapping areas leave no hole, gaps between areas stay outside
## [2] the main window and a second pet's window: pet, nest and bar take the mouse, the empty corner does not
## [3] PetShape: every pet at every size, head down, with a hat: all of her takes the mouse, the empty rest of her cell does
##     not; the shape follows her; small moves are not sent to X11; a spot she was clicked on stays hers for a moment
## [4] XWayland: a mouse that stopped moving counts as gone, so nothing stays hovered after it left for another app
## Prints "ALL OK" and exits 0 when everything passes, else FAIL lines and exit 1.

const WinPassthrough := preload("res://scripts/WinPassthrough.gd")   # not a class_name
const PetShape := preload("res://scripts/PetShape.gd")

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
		if a.y > b.y:   # always from the top, as X does: a line there and one back cross at exactly the same x
			var top := b
			b = a
			a = top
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
		"a ring around another one": [Rect2i(18, 18, 6, 6), Rect2i(5, 5, 30, 5), Rect2i(5, 5, 5, 30), Rect2i(30, 5, 5, 30), Rect2i(5, 30, 30, 5)],
		"the same one twice": [Rect2i(7, 3, 9, 9), Rect2i(7, 3, 9, 9)],
	}
	for name: String in cases:
		var areas: Array[PackedVector2Array] = []
		for r: Rect2i in cases[name]:
			areas.append(PetShape.box(r))
		var line := WinPassthrough.polygon_of(areas)
		var wrong := 0
		for y in 45:
			for x in 45:
				var want: bool = cases[name].any(func(r: Rect2i) -> bool: return r.has_point(Vector2i(x, y)))
				want = want or (name.begins_with("a ring") and Rect2i(5, 5, 30, 30).has_point(Vector2i(x, y)))   # no holes
				if _inside(line, Vector2i(x, y)) != want:
					wrong += 1
		_check(wrong == 0, "%s: every pixel right (%d wrong)" % [name, wrong])
	_check(WinPassthrough.polygon_of([] as Array[PackedVector2Array]).is_empty(), "no area: no line")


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
		win._pass.set_areas([] as Array[PackedVector2Array])   # or it may keep the areas of a moment ago (SLACK_PX)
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
		win._pass.set_areas([] as Array[PackedVector2Array])
		_check(w.mouse_passthrough_polygon.is_empty(), "%s: nothing to click: no areas" % name)
		if win == coop:   # headless has no flags for the main window
			_check(w.mouse_passthrough, "%s: ... and all of it lets the mouse through" % name)
			w.size_changed.emit()
			_check(w.mouse_passthrough, "%s: ... also after the window changed size" % name)
		step.call()
		_check(w.mouse_passthrough_polygon == line and not w.mouse_passthrough, "%s: back to the same areas" % name)
	_test_shape(main)
	_test_mouse(main)
	coop.free()
	main.engine.stop()
	main.free()


## Of the pixels of these sprites (every 6th, solid ones), how many do not take the mouse.
func _missed(win: Node, sprites: Array) -> int:
	var areas: Array[PackedVector2Array] = win.hen.hit_areas()
	var missed := 0
	for s: Sprite2D in sprites:
		var img := s.texture.get_image()
		for y in range(0, img.get_height(), 6):
			for x in range(0, img.get_width(), 6):
				if img.get_pixel(x, y).a > 0.9 and not PetShape.hit(areas, s.get_global_transform() * (s.get_rect().position + Vector2(x, y))):
					missed += 1
	return missed


## The part of her cell that takes the mouse, 0 to 1.
func _share(win: Node) -> float:
	var areas: Array[PackedVector2Array] = win.hen.hit_areas()
	var cell: Rect2 = win.world.global_transform * win.hen.hit_rect()
	var hits := 0
	for y in 40:
		for x in 40:
			if PetShape.hit(areas, cell.position + cell.size * (Vector2(x, y) + Vector2(0.5, 0.5)) / 40.0):
				hits += 1
	return hits / 1600.0


func _test_shape(main: Node) -> void:
	print("[3] her shape")
	var hen: Hen = main.hen
	var hat: Texture2D = load("res://assets/sprites/accessories/hat_wizard.png")
	for pet: String in ["", "corgi", "capybara", "dragon"]:
		hen.set_character("" if pet == "" else "res://assets/sprites/characters/%s/" % pet)
		var rig: HenRig = hen._rig
		var missed := 0
		var shares: Array[float] = []
		for lv in range(1, 5):
			rig.set_level(lv)
			missed += _missed(main, [rig._body, rig._head])
			shares.append(_share(main))
			rig._neck.rotation = deg_to_rad(HenRig.STRIKE_DEG)   # pecking
			missed += _missed(main, [rig._body, rig._head])
			rig._neck.rotation = 0.0
		_check(missed == 0, "%s: all of her takes the mouse, head up and down (%d missed)" % [pet if pet != "" else "hen", missed])
		_check(shares.min() > 0.25 and shares.max() < 0.85, "... and not all of her cell (%.0f to %.0f %%)" % [100.0 * shares.min(), 100.0 * shares.max()])
	hen.set_character("")
	var rig: HenRig = hen._rig
	rig.set_level(1)
	var bare := hen.hit_areas().size()
	rig.set_accessory("hat", hat, {})
	_check(hen.hit_areas().size() > bare and _missed(main, [rig._hat.get_child(-1).get_child(0)]) == 0, "her hat takes the mouse")
	var pass_: Object = main._pass
	main._update_passthrough()
	var sent: PackedVector2Array = root.mouse_passthrough_polygon
	var home := hen.position
	hen.position = home + Vector2(1, 0)
	main._update_passthrough()
	_check(root.mouse_passthrough_polygon == sent and pass_._areas.size() > 0, "one pixel to the side: X11 is not told")
	hen.position = home + Vector2(20, 0)
	main._update_passthrough()
	_check(root.mouse_passthrough_polygon != sent, "20 pixels: it is")
	hen.position = home
	var spot: Vector2 = main.world.global_transform * hen.hit_rect().get_center()
	main._on_press(spot)
	main._press_armed = false
	main._press_pet = false
	hen.position = home + Vector2(-300, 0)
	_check(main._hit_at(spot), "she moves away under the clicking mouse: the next click there is still hers")
	hen._touch_ms -= int(Hen.TOUCH_SEC * 1000.0) + 1
	_check(not main._hit_at(spot), "... but not after %.0f s without a click" % Hen.TOUCH_SEC)
	hen.position = home
	rig.visible = false
	_check(hen.hit_areas().is_empty(), "not drawn (she walks to another nest): nothing of her takes the mouse")
	rig.visible = true


func _test_mouse(main: Node) -> void:
	print("[4] where the mouse is")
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
