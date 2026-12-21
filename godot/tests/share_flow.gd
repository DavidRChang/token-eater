extends SceneTree
## 分享胖胖卡整條流程（2026-12-04）：開真的 Main（tail 模式、空的事件檔），把她變成 Lv4 戴巫師帽，打開收藏頁、按標題列的相機：
## 開分享面板、停在設定的樣子、預覽畫好；換成母雞卡（記進設定、預覽換掉）；按「複製圖片」：存了 PNG（1200×675、跟預覽同一張）、
## 剪貼簿裡是那張圖、面板最下面說了結果；按「分享」：又存一張、開 Windows 的分享視窗（測試模式：出來 1.5 秒就自己關，
## 桌面上會閃一下）；Esc 關面板。截收藏頁：相機、滑過去的提示、面板（護照卡、母雞卡、複製之後、分享之後）。
## 要開視窗，不能 --headless；主視窗、收藏頁都擺到螢幕外（Windows 螢幕外照樣畫），桌面上看不到：
##   godot --path godot -s res://tests/share_flow.gd -- --events=<空的 jsonl> --from-start --no-session --heartbeat=99999 --fake-reset=2 --data-dir=<暫存資料夾> --share-out=<目錄> [--lang=en]
## （--data-dir：換樣子會寫 window.json，不要寫到 repo 那份。）
## （--fake-reset：不去下載免費重置券清單，整個測試不連網。）
## 卡片改存 user://test_share_flow（ShareCard.dir_override，不碰玩家的圖片資料夾），測完刪掉；剪貼簿會被蓋掉（原本是字的話測完放回去）。
## 收藏、裝備只改記憶體（不寫 inventory.json）。全部通過印 "ALL OK" 並以 0 結束。

const ShareCard := preload("res://scripts/ShareCard.gd")

var _main: Node
var _out := ""
var _fails := 0
var _away := Vector2i.ZERO


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--share-out="):
			_out = a.trim_prefix("--share-out=")
	if _out == "":
		push_error("需要 --share-out=<目錄>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	ShareCard.dir_override = ProjectSettings.globalize_path("user://test_share_flow")
	_main = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(_main)
	var right := 0
	for s in DisplayServer.get_screen_count():
		right = maxi(right, DisplayServer.screen_get_position(s).x + DisplayServer.screen_get_size(s).x)
	_away = Vector2i(right + 200, 0)
	_main._parked = false   # 開場兩幀後 Main 會搬到右下角：不要
	DisplayServer.window_set_position(_away)
	_run.call_deferred()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _shot(name: String) -> void:
	await process_frame
	await process_frame
	(_main._dash as Window).get_texture().get_image().save_png(_out.path_join(name))
	print("[shot] " + _out.path_join(name))


func _run() -> void:
	await _wait(1.5)
	var inv: Inventory = _main.source.inventory
	_check(inv != null, "tail 模式也有收藏庫")
	inv.equipped["hat"] = "hat_wizard"   # 只改記憶體
	_main.hen.on_snapshot(4, 0.9)
	_main._apply_equipment("none")
	_main._open_dashboard()
	var dash: Window = _main._dash
	dash.position = _away + Vector2i(500, 0)
	await _wait(0.6)
	_check(dash._share_btn != null and dash._share_btn.is_visible_in_tree(), "收藏頁標題列有相機")
	await _shot("dashboard_button.png")
	dash._show_bubble(dash._share_btn, "分享胖胖卡")
	await _shot("dashboard_hover.png")
	dash._hide_bubble()

	var old := "" if DisplayServer.clipboard_has_image() else DisplayServer.clipboard_get()
	_main.cfg.share_style = "a"
	dash.share_style = "a"
	dash._share_btn.pressed.emit()   # 按相機：開分享面板
	_check(dash._share_panel != null, "按相機開分享面板")
	_check(dash.share_style == "a" and dash._share_wait.visible, "停在設定的樣子（a），預覽還沒好時寫「做卡中…」")
	await _wait_preview(dash, "a")
	await _shot("share_panel_a.png")
	dash._share_chips["d"].pressed.emit()   # 換成母雞卡
	_check(_main.cfg.share_style == "d" and FileAccess.get_file_as_string(_main.cfg.window_path).contains("\"share_style\": \"d\""), "換樣子：記進 window.json（d）")
	await _wait_preview(dash, "d")
	await _shot("share_panel_d.png")

	var t0 := Time.get_ticks_msec()
	dash._share_copy.pressed.emit()   # 複製圖片
	_check(_main._share != null and dash._share_note.visible, "按「複製圖片」就開始存、面板上寫「做卡中…」")
	while _main._share != null and Time.get_ticks_msec() - t0 < 15000:
		await process_frame
	var sec := (Time.get_ticks_msec() - t0) / 1000.0
	_check(_main._share == null, "存好了（%.1f 秒）" % sec)
	var newest := _newest_card(ShareCard.save_dir(), t0)
	_check(newest != "", "存到 %s" % ShareCard.save_dir())
	if newest != "":
		var img := Image.load_from_file(newest)
		_check(img != null and img.get_size() == ShareCard.SIZE, "那張是 1200×675")
		var prev: Image = _main._share_last.get("img")
		_check(img != null and prev != null and img.get_pixel(900, 300).is_equal_approx(prev.get_pixel(900, 300)) and img.get_pixel(300, 400).is_equal_approx(prev.get_pixel(300, 400)), "存的就是預覽那張")
	var back := DisplayServer.clipboard_get_image() if DisplayServer.clipboard_has_image() else null
	_check(back != null and back.get_size() == ShareCard.SIZE, "剪貼簿裡是那張卡")
	_check(dash._share_note.text == Lang.t("已複製！也存到 %s") % ShareCard.short_dir(newest), "面板上說：%s" % dash._share_note.text)
	_check(not dash._share_busy, "存好了「複製圖片」又能按")
	await _shot("share_panel_copied.png")

	# 「分享」：存一張（不碰剪貼簿）、開分享視窗（TOKEN_EATER_SHARE_TEST：出來 1.5 秒就關、出不來也不開檔案總管；結果寫在 SHARE_LOG）
	var log_path := ProjectSettings.globalize_path(ShareCard.SHARE_LOG)
	DirAccess.remove_absolute(log_path)
	OS.set_environment("TOKEN_EATER_SHARE_TEST", "1")
	await _wait(1.1)   # 檔名到秒：跟剛剛複製的那張分開
	t0 = Time.get_ticks_msec()
	dash._share_send.pressed.emit()   # 預覽那張已經畫好、不碰剪貼簿：同一幀就存好、開了
	while _main._share != null and Time.get_ticks_msec() - t0 < 15000:
		await process_frame
	var shared := _newest_card(ShareCard.save_dir(), t0)
	_check(shared != "" and shared != newest, "分享也存了一張：%s" % shared.get_file())
	_check(dash._share_note.text == Lang.t("選一個 app 分享！也存到 %s") % ShareCard.short_dir(shared), "面板上說：%s" % dash._share_note.text)
	_check(not dash._share_busy, "開了分享視窗，兩顆又能按")
	await _shot("share_panel_shared.png")
	if OS.get_name() == "Windows":
		var t1 := Time.get_ticks_msec()
		var log := ""
		while not (log.contains("done") or log.contains("error")) and Time.get_ticks_msec() - t1 < 30000:
			await _wait(0.25)
			log = FileAccess.get_file_as_string(log_path) if FileAccess.file_exists(log_path) else ""
		print("[share log] " + log.strip_edges().replace("", "").replace("
", " | "))
		_check(log.contains("requested") and not log.contains("error"), "Windows 的分享視窗開了（PowerShell %.1f 秒）" % ((Time.get_ticks_msec() - t1) / 1000.0))
	OS.unset_environment("TOKEN_EATER_SHARE_TEST")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	dash._on_window_input(esc)
	await process_frame
	_check(dash._share_panel == null and dash.visible, "Esc 先關分享面板，收藏頁還開著")
	for f in [newest, shared]:
		if f != "":
			DirAccess.remove_absolute(f)
	DirAccess.remove_absolute(ShareCard.dir_override)
	if old != "":
		DisplayServer.clipboard_set(old)
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	_main._quit()


## 等分享面板的預覽換成 style 那張（最多 10 秒）。
func _wait_preview(dash: Window, style: String) -> void:
	var t0 := Time.get_ticks_msec()
	while not (dash._share_pic.texture != null and _main._share_last.get("style") == style) and Time.get_ticks_msec() - t0 < 10000:
		await process_frame
	_check(dash._share_pic.texture != null and not dash._share_wait.visible and _main._share_last.get("style") == style,
		"預覽畫好了：%s（%.1f 秒）" % [style, (Time.get_ticks_msec() - t0) / 1000.0])


## 資料夾裡這次（since_msec 之後）存的卡（token-eater-*.png 裡最新的那張）；沒有回 ""。
static func _newest_card(dir: String, _since_msec: int) -> String:
	var best := ""
	var best_t := 0
	var d := DirAccess.open(dir)
	if d == null:
		return ""
	for f in d.get_files():
		if not (f.begins_with("token-eater-") and f.ends_with(".png")):
			continue
		var t := FileAccess.get_modified_time(dir.path_join(f))
		if t > best_t and Time.get_unix_time_from_system() - t < 60:
			best_t = t
			best = dir.path_join(f)
	return best
