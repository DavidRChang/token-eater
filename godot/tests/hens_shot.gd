extends SceneTree
## 審圖：一個帳號一隻雞（CoopHen）用假帳號存成 PNG（每個視窗各存一張、背景透明，再加 layout.json 記每個視窗的螢幕位置）。要開視窗，不能 --headless：
##   godot --path godot -s res://tests/hens_shot.gd -- --demo-accounts --mute --hens-out=<目錄> [--lang=en]
## 存兩組：a_*（開場 5 秒：Claude B 正在吃、快滿了）、b_*（18 秒：Claude B 滿了在睡、Claude C 接著吃）。
## 拼成一張：python tools/hens_composite.py <目錄>（照 layout.json 的位置排）。

var _main: Node
var _out := ""


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hens-out="):
			_out = a.trim_prefix("--hens-out=")
	if _out == "":
		push_error("需要 --hens-out=<目錄>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	_main = load("res://scenes/Main.tscn").instantiate()
	_main.auto_order = false   # 順序固定（不照用量換位置）
	get_root().add_child(_main)
	_run.call_deferred()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _save(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var layout := []
	var main_img := get_root().get_texture().get_image()
	main_img.save_png(_out.path_join("%s_main.png" % tag))
	layout.append({"file": "%s_main.png" % tag, "pos": [DisplayServer.window_get_position().x, DisplayServer.window_get_position().y]})
	for i in _main._coops.size():
		var c: CoopHen = _main._coops[i]
		var f := "%s_coop%d.png" % [tag, i]
		c.get_texture().get_image().save_png(_out.path_join(f))
		layout.append({"file": f, "pos": [c.position.x, c.position.y], "label": c.account.label})
	var fh := FileAccess.open(_out.path_join("%s_layout.json" % tag), FileAccess.WRITE)
	fh.store_string(JSON.stringify(layout))
	fh.close()
	print("[shot] %s: %d 個視窗" % [tag, layout.size()])


func _run() -> void:
	current_scene = _main   # Main 只在自己是 current_scene 時開其他的雞（測試場景不開）
	_main._sync_coops()
	await _wait(5.0)
	await _save("a")
	await _wait(13.0)
	await _save("b")
	quit(0)
