class_name Autostart
extends RefCounted
## 開機自動打開（2026-11-22 Daniel：設定頁加「開機時自動打開」）。有沒有開以作業系統那邊的檔案為準，不存 window.json：
## - macOS：~/Library/LaunchAgents/com.changbrothersgames.tokeneater.plist（RunAtLoad）。只寫檔、不 launchctl load——
##   load 會現在就再開一隻；下次登入 launchd 自己讀。macOS 13 起寫進去時系統會跳「已加入背景項目」通知。
## - Windows：啟動資料夾（%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup）裡的「Token Eater.url」（打包版）／
##   「Token Eater.cmd」（開發期）。用檔案不用登錄檔：不必經 reg.exe 的引號跳脫。
## 打包版（Steam）一律走 steam://rungameid/<APP_ID>：Steam 還沒開會先開，遊玩時間照算（蛋靠它掉）；直接開執行檔可能比
## Steam 早起來，Steam API 會接不上。開發期跑這顆 Godot 加 --path <專案>（Windows 的 .cmd 登入時會閃一下黑窗，只有開發者看得到）。

const MAC_LABEL := "com.changbrothersgames.tokeneater"
const WIN_NAME := "Token Eater"

static var dir_override := ""   # 測試用：不碰真的 LaunchAgents／啟動資料夾


static func supported(os_name := OS.get_name()) -> bool:
	return os_name in ["macOS", "Windows"]


static func folder(os_name := OS.get_name()) -> String:
	if dir_override != "":
		return dir_override
	match os_name:
		"macOS":
			return OS.get_environment("HOME").path_join("Library/LaunchAgents")
		"Windows":
			return OS.get_environment("APPDATA").path_join("Microsoft/Windows/Start Menu/Programs/Startup")
	return ""


## 這個功能可能寫的所有檔名（打包版和開發期的都算：關掉時兩種都清）。
static func _names(os_name: String) -> Array:
	return [MAC_LABEL + ".plist"] if os_name == "macOS" else [WIN_NAME + ".url", WIN_NAME + ".cmd"]


static func is_enabled(os_name := OS.get_name()) -> bool:
	var dir := folder(os_name)
	if not supported(os_name) or dir == "":
		return false
	for n in _names(os_name):
		if FileAccess.file_exists(dir.path_join(n)):
			return true
	return false


## 開／關；回空字串 = 成功，不然是給玩家看的錯誤（已翻好）。
static func set_enabled(on: bool, os_name := OS.get_name(), shipped := AppConfig.shipped()) -> String:
	var dir := folder(os_name)
	if not supported(os_name) or dir == "":
		return Lang.t("這台電腦不支援開機自動打開")
	for n in _names(os_name):
		var p := dir.path_join(n)
		if FileAccess.file_exists(p) and DirAccess.remove_absolute(p) != OK:
			return Lang.t("關不掉：刪不了 %s") % p
	if not on:
		return ""
	DirAccess.make_dir_recursive_absolute(dir)
	var e := entry(os_name, shipped)
	var f := FileAccess.open(dir.path_join(e[0]), FileAccess.WRITE)
	if f == null:
		return Lang.t("開不了：寫不進 %s") % dir
	f.store_string(e[1])
	f.close()
	return ""


## [檔名, 內容]（測試直接比對）。
static func entry(os_name: String, shipped: bool) -> Array:
	var steam_url := "steam://rungameid/%d" % SteamItems.app_id()   # 試玩版開自己的 app
	var exe := OS.get_executable_path()
	var project := ProjectSettings.globalize_path("res://").trim_suffix("/")
	if os_name == "macOS":
		var args := ["/usr/bin/open", steam_url] if shipped else [exe, "--path", project]
		var items := ""
		for a in args:
			items += "\t\t<string>%s</string>\n" % String(a).xml_escape()
		return [MAC_LABEL + ".plist", """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>%s</string>
	<key>ProgramArguments</key>
	<array>
%s	</array>
	<key>RunAtLoad</key>
	<true/>
</dict>
</plist>
""".replace("\r\n", "\n") % [MAC_LABEL, items]]   # a Windows checkout (autocrlf) has CRLF inside this literal: the plist is always LF
	if shipped:
		return [WIN_NAME + ".url", "[InternetShortcut]\r\nURL=%s\r\n" % steam_url]
	return [WIN_NAME + ".cmd", "@start \"\" \"%s\" --path \"%s\"\r\n" % [exe.replace("/", "\\"), project.replace("/", "\\")]]
