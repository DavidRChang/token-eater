extends SceneTree
## 「開機時自動打開」（Autostart.gd，2026-11-22）headless 測試：寫在暫存目錄（Autostart.dir_override），不碰真的
## ~/Library/LaunchAgents、Windows 啟動資料夾。
##   godot --headless --path godot -s res://tests/test_autostart.gd
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。

var _fails := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	var tmp := OS.get_user_data_dir().path_join("test_autostart")
	if DirAccess.dir_exists_absolute(tmp):
		OS.move_to_trash(tmp)
	Autostart.dir_override = tmp.path_join("folder")   # 還不存在：set_enabled 要自己建

	print("macOS 打包版")
	_check(not Autostart.is_enabled("macOS"), "一開始沒開")
	_check(Autostart.set_enabled(true, "macOS", true) == "", "開：沒錯誤")
	var plist := Autostart.dir_override.path_join(Autostart.MAC_LABEL + ".plist")
	var text := FileAccess.get_file_as_string(plist)
	_check(Autostart.is_enabled("macOS"), "開了")
	_check(text.contains("<string>/usr/bin/open</string>") and text.contains("<string>steam://rungameid/%d</string>" % SteamItems.APP_ID),
		"走 Steam：open steam://rungameid/<APP_ID>")
	_check(text.contains("<key>RunAtLoad</key>\n\t<true/>") and text.contains("<string>%s</string>" % Autostart.MAC_LABEL), "RunAtLoad、Label")
	var xml := XMLParser.new()
	_check(xml.open_buffer(text.to_utf8_buffer()) == OK, "plist 是 XML")
	_check(Autostart.set_enabled(true, "macOS", true) == "" and Autostart.is_enabled("macOS"), "再開一次：覆蓋，不出錯")
	_check(Autostart.set_enabled(false, "macOS", true) == "" and not Autostart.is_enabled("macOS"), "關：檔案刪掉")
	_check(Autostart.set_enabled(false, "macOS", true) == "", "沒開時再關：不出錯")

	print("macOS 開發期")
	Autostart.set_enabled(true, "macOS", false)
	text = FileAccess.get_file_as_string(plist)
	_check(text.contains("<string>%s</string>" % OS.get_executable_path().xml_escape()) and text.contains("<string>--path</string>")
		and not text.contains("steam://"), "跑這顆 Godot --path <專案>")
	var e: Array = Autostart.entry("macOS", false)
	_check(e[1].contains("<string>%s</string>" % ProjectSettings.globalize_path("res://").trim_suffix("/").xml_escape()), "專案路徑（沒有結尾斜線）")
	Autostart.set_enabled(false, "macOS", false)

	print("Windows")
	_check(Autostart.set_enabled(true, "Windows", true) == "", "打包版：開")
	var url := Autostart.dir_override.path_join(Autostart.WIN_NAME + ".url")
	_check(FileAccess.get_file_as_string(url) == "[InternetShortcut]\r\nURL=steam://rungameid/%d\r\n" % SteamItems.APP_ID, "打包版：.url 捷徑指向 Steam")
	_check(Autostart.set_enabled(true, "Windows", false) == "", "改成開發期：開")
	var cmd := Autostart.dir_override.path_join(Autostart.WIN_NAME + ".cmd")
	_check(not FileAccess.file_exists(url) and FileAccess.file_exists(cmd), "換一種：舊的 .url 清掉、只剩 .cmd")
	_check(FileAccess.get_file_as_string(cmd).begins_with("@start \"\" \"") and FileAccess.get_file_as_string(cmd).contains("\" --path \""), ".cmd：start 這顆 Godot --path")
	_check(Autostart.set_enabled(false, "Windows", false) == "" and not Autostart.is_enabled("Windows"), "關：兩種都清掉")

	print("其他系統")
	Autostart.dir_override = ""
	_check(not Autostart.supported("Linux") and not Autostart.is_enabled("Linux"), "Linux：不支援、算沒開")
	_check(Autostart.set_enabled(true, "Linux", true) != "", "Linux：開 → 回錯誤")

	OS.move_to_trash(tmp)
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)
