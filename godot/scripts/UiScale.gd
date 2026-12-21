class_name UiScale
extends RefCounted
## 介面跟著電腦的顯示比例放大（2026-11-21 Daniel：「文字大小應該要隨著電腦的設定比例調整」）。
## Windows 的「縮放與版面配置」125%／150%／200%、macOS 的 Retina：Godot 的視窗、座標一律是實際像素，
## 沒處理的話 200% 的螢幕上 16 px 的字看起來只有別的程式一半大（David 的筆電 2880×1800、200%）。
## 規則（2026-12-05 David 選「Whole pet scales」改的）：雞的視窗整個（母雞、窩、底欄、氣泡）放大「顯示比例 × 大小」倍，
## 比例永遠跟設計圖一樣（以前只有底欄、字跟著顯示比例，200% 的螢幕上底欄比雞大一倍）；收藏／設定面板也跟著大小縮放（最小 75%）。
## 做法是 Window.content_scale_factor（字用放大後的解析度重畫，不是把小圖拉大，所以是銳利的）：
##   Main、CoopHen 的視窗整窗放大顯示比例 × 大小倍（World 不另外縮）；Dashboard、合成視窗各自整窗放大。
## Godot 在 Windows 上 screen_get_scale() 一律回 1.0（只有 macOS、Wayland 有做），所以 Windows 用 DPI / 96（實測 200% = 192 DPI）。
## macOS（Retina）還沒實機測過：Daniel 的 Mac 上要看一次。

const MIN := 1.0
const MAX := 4.0
const TITLE_BAR := 40.0   # 有標題列的視窗（Dashboard、合成視窗）擺進螢幕時，替標題列留的高度（未放大的 px）

## --ui-scale=F（開發用，AppConfig）：不管螢幕，這次一律用 F（在 100% 的螢幕上看 150%／200% 長怎樣）；0 = 看螢幕。
static var override := 0.0


## 這個螢幕的顯示比例（1.0 = 100%）；screen < 0 = 主視窗現在所在的螢幕。
static func for_screen(screen := -1) -> float:
	if override > 0.0:
		return clampf(override, MIN, MAX)
	if DisplayServer.get_name() == "headless":
		return 1.0
	if screen < 0:
		screen = DisplayServer.window_get_current_screen()
	var s := DisplayServer.screen_get_scale(screen)
	match OS.get_name():
		"Windows":
			s = DisplayServer.screen_get_dpi(screen) / 96.0
		"macOS":
			# Godot 在 macOS 上所有視窗座標都用「所有螢幕裡最大的倍率」換算（Retina 筆電接 1 倍外接螢幕，外接那邊也是 2 px 一點），
			# 所以跟著 max_scale，不是那個螢幕自己的倍率
			s = DisplayServer.screen_get_max_scale()
	return clampf(snappedf(s, 0.01), MIN, MAX)


## 固定大小、有標題列的視窗（base = 100% 時的內容大小）放大 s 倍之後要塞得進 usable（螢幕可用範圍，實際 px）：
## 1080p 開 150% 時 Dashboard（712 高）放大 1.5 倍會比螢幕高，那就放大到剛好塞得下為止（不會小於 1）。
static func fit(base: Vector2i, s: float, usable: Rect2i) -> float:
	if usable.size.x <= 0 or usable.size.y <= 0:
		return s
	var room_y := float(usable.size.y) / (float(base.y) + TITLE_BAR)
	var room_x := float(usable.size.x) / float(base.x)
	return maxf(minf(s, minf(room_x, room_y)), 1.0)


## 視窗整窗放大 s 倍：內容照 base（100% 的大小）排版，視窗的實際大小 = base × s。
## DashUI.window_root 蓋的視窗（收藏／設定、合成）本來就照 content_scale_size 等比放大到視窗大小（最大化用，canvas_items）：
## 視窗變成 base × s 就已經放大 s 倍了，這裡只把 content_scale_size 對準 base，content_scale_factor 留 1——
## 兩個都設會放大 s² 倍（12-04 合併 ui-scale 跟設定頁改版時抓到：150% 變 225%，面板塞不下）。
static func apply_to_window(win: Window, base: Vector2i, s: float) -> void:
	var px := Vector2i((Vector2(base) * s).round())
	if win.content_scale_mode == Window.CONTENT_SCALE_MODE_DISABLED:
		win.content_scale_factor = s
	else:
		win.content_scale_size = base
		win.content_scale_factor = 1.0
	win.min_size = px
	win.size = px
