extends SceneTree
## 檢查＋審圖：整隻寵物一起放大（2026-12-05 David 選「Whole pet scales」：「The bars should scale with the hens.」
## 「The settings panel should also scale, and never cover the hen.」）。要開視窗，不能 --headless：
##   godot --path godot -s res://tests/pet_scale_shot.gd -- --demo-accounts --mute --ui-scale=2 --shot-out=<目錄>
## 兩隻：主視窗（Claude）＋ Codex A（其他假帳號從 _accounts 拿掉）。--ui-scale=2 = David 的 200% 筆電。
## 50%（200% 螢幕上 = 以前 100% 的雞）開設定面板 → 按 + 到 100% → 按 + 到最大（_zoom_cap）。每一步檢查：
##   底欄跟雞的比例不變（底欄高 ÷ 窩寬）；面板放大 = 顯示比例 × 大小（不小於 75%，螢幕放不下才縮）；面板（含標題列）不碰到任何一隻雞。
## 每一步存一張 <tag>.png：只拼我們自己的視窗（get_texture），照螢幕位置排在灰底上，面板上面畫一條深色當標題列。全部通過印 "ALL OK"。
## 會寫這個資料夾的 window.json（設定頁按 + 會存），最後改回 100%。

const KEEP := ["demo|codex|A"]

var _main: Node
var _out := ""
var _fails := 0


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-out="):
			_out = a.trim_prefix("--shot-out=")
	if _out == "":
		push_error("需要 --shot-out=<目錄>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	_main = load("res://scenes/Main.tscn").instantiate()
	_main.auto_order = false   # 順序固定（不照用量換位置）
	get_root().add_child(_main)
	_run.call_deferred()


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


## 底欄高 ÷ 窩寬（都是螢幕 px）：整隻一起放大的話每個大小都一樣。
func _bar_ratio() -> float:
	var k: float = _main.get_window().content_scale_factor
	var bar_h: float = _main._usage_bar.get_global_rect().size.y * k
	var nest: Rect2i = _main._screen_rect(_main._nest_rect())
	return bar_h / float(nest.size.x)


## 面板含標題列的框（螢幕 px）。
func _dash_rect() -> Rect2i:
	var d: Dashboard = _main._dash
	var title := roundi(UiScale.TITLE_BAR * d._ui)
	return Rect2i(d.position - Vector2i(0, title), d.size + Vector2i(0, title))


func _check_step(tag: String, ratio0: float) -> void:
	var d: Dashboard = _main._dash
	var z: float = _main.cfg.zoom
	var ui: float = _main._ui
	var r := _bar_ratio()
	_check(absf(r - ratio0) <= ratio0 * 0.04, "%s：底欄跟雞的比例不變（%.3f ≈ %.3f）" % [tag, r, ratio0])
	var want := ui * maxf(z, float((_main.get_script() as GDScript).get_script_constant_map()["PANEL_MIN_SIZE"]))
	var usable := DisplayServer.screen_get_usable_rect(d.current_screen)
	var fitted := UiScale.fit(Dashboard.SIZE, want, usable)
	_check(d._ui <= fitted + 0.001 and d._ui >= minf(fitted, UiScale.MIN) - 0.001, "%s：面板放大 %.2f（要 %.2f，螢幕放得下 %.2f）" % [tag, d._ui, want, fitted])
	var me := _dash_rect()
	for h: Rect2i in _main._hen_rects():
		_check(me.intersection(h).get_area() == 0, "%s：面板 %s 不碰到雞 %s" % [tag, me, h])
	_check(usable.encloses(me), "%s：面板整個在螢幕裡 %s ⊂ %s" % [tag, me, usable])


## 只拼我們自己的視窗，灰底，照螢幕位置；面板最上面（螢幕上它在最上面），標題列畫深色。
func _save(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var d: Dashboard = _main._dash
	var wins := [[get_root().get_texture().get_image(), Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size())]]
	for c: CoopHen in _main._coops:
		wins.append([c.get_texture().get_image(), Rect2i(c.position, c.size)])
	var box: Rect2i = wins[0][1]
	for w in wins:
		box = box.merge(w[1])
	if d.visible:
		box = box.merge(_dash_rect())
	var pad := 24
	var canvas := Image.create_empty(box.size.x + pad * 2, box.size.y + pad * 2, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0.36, 0.38, 0.42))
	var off := Vector2i(pad, pad) - box.position
	for i in range(wins.size() - 1, -1, -1):
		var img: Image = wins[i][0]
		img.convert(Image.FORMAT_RGBA8)
		canvas.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), (wins[i][1] as Rect2i).position + off)
	if d.visible:
		var dr := _dash_rect()
		canvas.fill_rect(Rect2i(dr.position + off, Vector2i(dr.size.x, dr.size.y - d.size.y)), Color(0.12, 0.12, 0.14))
		var img := d.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		canvas.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), d.position + off)
	canvas.save_png(_out.path_join("%s.png" % tag))
	print("[shot] %s.png（%d×%d）" % [tag, canvas.get_width(), canvas.get_height()])


func _run() -> void:
	current_scene = _main   # Main 只在自己是 current_scene 時開其他的雞、自己管整窗放大
	_main._accounts = _main._accounts.filter(func(a): return a.get("main", false) or KEEP.has(a.id))   # 只留 Claude ＋ Codex A
	_main._sync_coops()
	_main._apply_zoom(0.5)
	await _wait(5.0)
	var usable := DisplayServer.screen_get_usable_rect(maxi(_main._ui_screen, 0))
	var cap: float = _main._zoom_cap()
	print("[shot] 螢幕可用範圍 %s，顯示比例 %.2f，大小最大 %.2f，雞 %d 隻" % [usable, _main._ui, cap, _main._coops.size() + 1])
	_check(_main._coops.size() == 1, "一隻其他帳號的雞（Codex A）")
	_check(cap >= 0.5, "大小最大 ≥ 50%")
	var k: float = _main.get_window().content_scale_factor
	_check(is_equal_approx(k, _main._ui * 0.5), "整窗放大 = 顯示比例 × 大小（%.2f）" % k)
	_check(Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size()).size.y <= usable.size.y, "主視窗塞得進螢幕")
	var ratio0 := _bar_ratio()

	_main._open_dashboard()
	await _wait(1.0)
	_check_step("50%", ratio0)
	await _save("a_50")

	_main._dash._step_zoom(1)   # 設定頁按 +（apply_requested → Main._on_settings_apply → 面板 rescale）
	_main._dash._step_zoom(1)
	await _wait(1.0)
	_check(is_equal_approx(_main.cfg.zoom, minf(1.0, cap)), "按兩次 + → %d%%" % roundi(_main.cfg.zoom * 100.0))
	_check_step("100%", ratio0)
	await _save("b_100")

	while _main.cfg.zoom < cap - 0.001:
		_main._dash._step_zoom(1)
	await _wait(1.0)
	_check(is_equal_approx(_main.cfg.zoom, cap), "按到最大 %d%%" % roundi(cap * 100.0))
	_check(_main._dash._plus.disabled, "最大時 + 變淡")
	var mr := Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size())
	_check(usable.encloses(mr), "最大時主視窗整個在螢幕裡 %s" % mr)
	for c: CoopHen in _main._coops:
		_check(usable.encloses(Rect2i(c.position, c.size)), "最大時 %s 整個在螢幕裡" % c.account.label)
	_check_step("最大", ratio0)
	await _save("c_max")

	_main._dash.close()
	_main._on_settings_apply(1.0)   # window.json 改回 100%
	print("ALL OK" if _fails == 0 else "FAILED %d" % _fails)
	quit(0 if _fails == 0 else 1)
