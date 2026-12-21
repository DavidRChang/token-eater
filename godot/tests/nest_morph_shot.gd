extends SceneTree
## 審圖：換位置走到一半，窩「噗」一下變成走過來那隻的家（2026-12-11 NestMorph，David 選 #1）。
## 要開視窗，不能 --headless；存檔放暫存資料夾（--data-dir），不動真的存檔：
##   godot --path godot -s res://tests/nest_morph_shot.gd -- --demo-accounts --mute --data-dir=<暫存> --shot-out=<目錄>
## 三隻：主視窗（Claude，不動）＋ Codex A（穿成小綿羊：雛菊草地）＋ Grok（母雞：草窩）。Grok 的 % 變高、做完事 → 兩隻走過去交換：
##   1_before；2_squash（壓扁）；3_poof（最扁＋煙）；4_rise（彈回來）；5_settled（變好了，還在走）；6_sit（坐下去）；7_after。
## 只拼我們自己的視窗（同 usage_order_shot），不拍桌面。檢查在 test_usage_order.gd [16]（headless）。

const KEEP := ["demo|codex|A", "demo|grok|A"]

var _main: Node
var _out := ""


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-out="):
			_out = a.trim_prefix("--shot-out=")
	if _out == "" or AppConfig.data_dir() ==AppConfig.repo_root():
		push_error("需要 --shot-out=<目錄> 跟 --data-dir=<暫存資料夾>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	_main = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(_main)
	_run.call_deferred()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _save(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var imgs := [get_root().get_texture().get_image()]
	var rects := [Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size())]
	for c: CoopHen in _main._coops:
		imgs.append(c.get_texture().get_image())
		rects.append(Rect2i(c.position, c.size))
	var box: Rect2i = rects[0]
	for r: Rect2i in rects:
		box = box.merge(r)
	var pad := 24
	var canvas := Image.create_empty(box.size.x + pad * 2, box.size.y + pad * 2, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0.36, 0.38, 0.42))
	var ids: Array = [DisplayServer.MAIN_WINDOW_ID] + _main._coops.map(func(c): return c.get_window_id())
	for id in CoopHen.z_order_by_x(_main._z_entries()):
		var i := ids.find(id)
		var img: Image = imgs[i]
		img.convert(Image.FORMAT_RGBA8)
		canvas.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), (rects[i] as Rect2i).position - box.position + Vector2i(pad, pad))
	var walk: HenWalkSwap = _main._walk
	if is_instance_valid(walk):
		var wimg := walk.get_texture().get_image()
		wimg.convert(Image.FORMAT_RGBA8)
		canvas.blend_rect(wimg, Rect2i(Vector2i.ZERO, wimg.get_size()), walk.position - box.position + Vector2i(pad, pad))
	canvas.save_png(_out.path_join("%s.png" % tag))
	print("[shot] %s.png" % tag)


func _at(tag: String, t: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 12000 and not (is_instance_valid(_main._walk) and _main._walk.elapsed() >= t):
		await process_frame
	if not is_instance_valid(_main._walk):
		print("  FAIL %s：沒在走" % tag)
		return
	_main.set_process(false)   # 停在這一格（窩照走路的時鐘演，也跟著停）
	await _save(tag)
	_main.set_process(true)


func _run() -> void:
	current_scene = _main
	_main._accounts = _main._accounts.filter(func(a): return a.get("main", false) or KEEP.has(a.id))
	_main._sync_coops()
	_main._apply_zoom(1.0)
	await _wait(5.0)
	if _main._coops.size() != 2:
		print("  FAIL 要兩隻其他帳號的雞")
		quit(1)
		return
	var codex: CoopHen = _main._coops[0] if _main._coops[0].account.id == KEEP[0] else _main._coops[1]
	var grok: CoopHen = _main._coops[1] if codex == _main._coops[0] else _main._coops[0]
	for c: CoopHen in [codex, grok]:
		c.usage.limits_changed.disconnect(c._on_limits)
		c.usage.state_changed.disconnect(c._on_state)
		c.usage.tokens.disconnect(c._on_tokens)
	var inv: Inventory = _main.source.inventory
	inv.items["char_sheep"] = 1
	inv.equip("character", _main.source.prizes.by_id["char_sheep"], KEEP[0])
	_main._apply_outfit_of(KEEP[0], "none")
	var now := Time.get_unix_time_from_system()
	codex._on_limits({"pct": 60.0, "resets_at": now + 3600.0, "minutes": 300}, {}, false)
	grok._on_limits({"pct": 60.0, "resets_at": now + 3600.0, "minutes": 300}, {}, false)   # 同一級：兩隻一樣胖
	_main.auto_order = false
	await _wait(2.5)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 15000 and not (_main._slide.is_empty() and _main._line().all(func(m): return m.hen.can_walk())):
		await process_frame
	await _save("1_before")
	var line: Array = _main._line()
	_main._start_slide([line[0], line[2], line[1]])
	await _at("2_squash", HenWalkSwap.STAND_SEC + 0.07)
	await _at("3_poof", HenWalkSwap.STAND_SEC + NestMorph.SQUASH_SEC + 0.02)
	await _at("4_rise", HenWalkSwap.STAND_SEC + NestMorph.SQUASH_SEC + 0.09)
	await _at("5_settled", HenWalkSwap.STAND_SEC + NestMorph.TOTAL + 0.10)
	await _at("6_sit", HenWalkSwap.STAND_SEC + HenWalkSwap.WALK_SEC + 0.08)
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 5000 and not _main._slide.is_empty():
		await process_frame
	await _wait(0.4)
	await _save("7_after")
	print("ALL OK")
	quit(0)
