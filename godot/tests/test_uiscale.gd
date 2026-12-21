extends SceneTree
## 介面跟著電腦顯示比例放大（UiScale.gd，2026-11-21 Daniel）的 headless 測試：
##   godot --headless --path godot -s res://tests/test_uiscale.gd
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。
## 真的放大的樣子要開視窗看：godot --path godot -- --ui-scale=2（主視窗）、tests/shot_dashboard.gd -- <目錄> --ui-scale=2（收藏／設定）。

var _fails := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _initialize() -> void:
	print("[1] 螢幕放得下：照電腦的比例")
	var tall := Rect2i(0, 0, 2880, 1704)   # David 的筆電 2880×1800、200%（工作列 96 px）
	_check(is_equal_approx(UiScale.fit(Dashboard.SIZE, 2.0, tall), 2.0), "200%：Dashboard 712 × 2 + 標題列塞得下 → 2.0")
	_check(is_equal_approx(UiScale.fit(Dashboard.SIZE, 1.25, Rect2i(0, 0, 1920, 1020)), 1.25), "1080p 125% → 1.25")

	print("[2] 螢幕放不下：放大到剛好塞得下，不小於 1")
	var hd := Rect2i(0, 0, 1920, 1008)   # 1080p、150%（工作列 72 px）
	var s := UiScale.fit(Dashboard.SIZE, 1.5, hd)
	_check(s < 1.5 and s > 1.2, "1080p 150%%：Dashboard 放大 %.3f（< 1.5）" % s)
	_check(Dashboard.SIZE.y * s + UiScale.TITLE_BAR * s <= hd.size.y + 0.5, "放大後連標題列都在螢幕裡")
	_check(is_equal_approx(UiScale.fit(Dashboard.SIZE, 1.5, Rect2i(0, 0, 800, 600)), 1.0), "小螢幕：不會縮到比 1 小")
	_check(is_equal_approx(UiScale.fit(Dashboard.SIZE, 2.0, Rect2i()), 2.0), "拿不到螢幕範圍：照原本的比例")

	print("[3] --ui-scale 蓋過螢幕；headless 沒螢幕 = 1")
	UiScale.override = 0.0
	_check(is_equal_approx(UiScale.for_screen(), 1.0), "headless、沒給 --ui-scale → 1.0")
	UiScale.override = 1.75
	_check(is_equal_approx(UiScale.for_screen(), 1.75), "--ui-scale=1.75 → 1.75")
	UiScale.override = 9.0
	_check(is_equal_approx(UiScale.for_screen(), UiScale.MAX), "太大的值夾到 MAX")
	UiScale.override = 0.0

	print("[4] 視窗整窗放大：內容照 100% 排，實際 px = base × s")
	var w := Window.new()
	w.visible = false
	get_root().add_child(w)
	UiScale.apply_to_window(w, Vector2i(440, 712), 1.5)
	_check(w.size == Vector2i(660, 1068) and w.min_size == Vector2i(660, 1068), "440×712 × 1.5 = 660×1068（%s）" % w.size)
	_check(is_equal_approx(w.content_scale_factor, 1.5), "content_scale_factor = 1.5")
	w.queue_free()
	# 收藏／設定、合成視窗（DashUI.window_root：canvas_items 照 content_scale_size 等比放大）：視窗變大就已經放大了，不能再乘一次
	var d := Window.new()
	d.visible = false
	get_root().add_child(d)
	DashUI.window_root(d, "t", Vector2i(440, 712))
	UiScale.apply_to_window(d, Vector2i(440, 712), 1.5)
	_check(d.size == Vector2i(660, 1068), "window_root 的視窗也是 660×1068（%s）" % d.size)
	_check(is_equal_approx(d.content_scale_factor, 1.0) and d.content_scale_size == Vector2i(440, 712),
		"window_root 的視窗：content_scale_factor 留 1、content_scale_size = 100%% 的大小（不然放大 1.5² 倍）")
	d.queue_free()

	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)
