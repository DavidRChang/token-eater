extends SceneTree
## 除錯：Dashboard 的寵物頁（2026-12-07 寵物解鎖制，Boss 交接單 inkbox-blue-and-pet-unlock）存成 PNG，不碰玩家存檔。要開視窗，不能 --headless：
##   godot --path godot -s res://tests/shot_pets.gd -- <輸出檔.png> [--lang=en|zh|ja|ko] [--ui-scale=2] [--unlock=char_dragon]
## --unlock=<id>：多解鎖一隻、標 NEW（看署名、NEW 標籤、分頁小紅點）。
## 假收藏庫：章魚解鎖、穿在身上（使用中）；Ian 的雞、小馬沒解鎖（剪影）；幾頂帽子、一件沒點過的（收藏分頁的小紅點）。
## 存一張左右並排的圖：左 = 收藏頁（只有帽子、頸部，沒有寵物），右 = 寵物頁。另外存 <檔名>_inv.png、<檔名>_pets.png 單張。

var _out := ""
var _ui := 1.0
var _unlock := ""


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 and not args[0].begins_with("--") else OS.get_user_data_dir().path_join("pets_tab.png")
	var lang := "zh"
	for a in args:
		if a.begins_with("--lang="):
			lang = a.trim_prefix("--lang=")
		elif a.begins_with("--ui-scale="):
			_ui = maxf(float(a.trim_prefix("--ui-scale=")), 1.0)
		elif a.begins_with("--unlock="):
			_unlock = a.trim_prefix("--unlock=")
	Lang.apply(lang)
	_run.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _run() -> void:
	var cfg := AppConfig.load_default()
	var prizes := PrizeTable.new(AppConfig.repo_root().path_join("prizes.json"))
	var inv := Inventory.new("")
	inv.items = {"char_capybara": 1, "hat_party": 2, "hat_wizard": 1, "face_shades": 1, "neck_bow": 1, "hat_pirate": 1, "hat_propeller": 3}
	inv.equipped = Inventory._empty_equipped()
	inv.equipped["character"] = "char_capybara"
	inv.equipped["hat"] = "hat_party"
	inv.unseen = {"hat_wizard": true}
	if _unlock != "":
		inv.items[_unlock] = 1
		inv.unseen[_unlock] = true
	inv.eggs_opened = 12
	var dash := Dashboard.new()
	get_root().add_child(dash)
	dash.set_data(inv, prizes, cfg.accessory_dir, cfg.hen_dir)
	dash.open_at(Vector2i(700, 900), 1.0, 1000, _ui)
	await _wait(10)
	var shots := []
	for tab in [Dashboard.TAB_INV, Dashboard.TAB_PETS]:
		dash._set_tab(tab)
		await _wait(12)
		var img := dash.get_texture().get_image()
		img.save_png(_out.get_basename() + "_%s.png" % tab)
		shots.append(img)
	var gap := roundi(24 * _ui)
	var a: Image = shots[0]
	var b: Image = shots[1]
	var both := Image.create(a.get_width() + gap + b.get_width(), maxi(a.get_height(), b.get_height()), false, Image.FORMAT_RGBA8)
	both.fill(Color("#2B1B17"))
	a.convert(Image.FORMAT_RGBA8)
	b.convert(Image.FORMAT_RGBA8)
	both.blit_rect(a, Rect2i(Vector2i.ZERO, a.get_size()), Vector2i.ZERO)
	both.blit_rect(b, Rect2i(Vector2i.ZERO, b.get_size()), Vector2i(a.get_width() + gap, 0))
	both.save_png(_out)
	print("[shot] " + _out)
	quit(0)
