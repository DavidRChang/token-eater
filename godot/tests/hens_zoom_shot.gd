extends SceneTree
## 檢查＋審圖：設定頁改大小（Size）時，雞跟雞的距離跟著變（To Do 2026-12-04 David：「The gap between hens grows and shrinks with the Size percentage」）。
## 要開視窗，不能 --headless：
##   godot --path godot -s res://tests/hens_zoom_shot.gd -- --demo-accounts --mute --shot-out=<目錄>
## 用三隻：主視窗（Claude）＋ Codex A ＋ Grok（其他假帳號從 _accounts 拿掉，不寫 window.json）。
##   a：100% 開場排好；b：改 150%；c：最左那隻拖走後改回 100%（拖走的右下角不動、還排著的重新貼好）。
## 每一步檢查（2026-12-06 Compact Coop A 起視窗會疊在一起）：排著的每隻在 beside_pos 擺的位置、上緣對齊；
## 窩跟右邊那隻的窩隔 CoopHen.nest_pitch（至少 MIN_NEST_PITCH × 倍率）；兩條底欄（實際 px）之間 >= BAR_GAP_X × 倍率；
## 疊順序（_z_entries → z_order_by_x）由左到右、主視窗在最上面。
## 每一步存一張 <tag>.png：只拼我們自己的視窗（get_texture），照疊順序、螢幕位置排在灰底上。全部通過印 "ALL OK"。

const KEEP := ["demo|codex|A", "demo|grok|A"]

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


func _main_rect() -> Rect2i:
	return Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size())


func _rects() -> Array:
	var out := [_main_rect()]
	for c: CoopHen in _main._coops:
		out.append(Rect2i(c.position, c.size))
	return out


## 只拼我們自己的視窗（同 hens_shot），灰底，照螢幕位置。
func _save(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var imgs := [get_root().get_texture().get_image()]
	for c: CoopHen in _main._coops:
		imgs.append(c.get_texture().get_image())
	var rects := _rects()
	var box: Rect2i = rects[0]
	for r: Rect2i in rects:
		box = box.merge(r)
	var pad := 24
	var canvas := Image.create_empty(box.size.x + pad * 2, box.size.y + pad * 2, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0.36, 0.38, 0.42))
	var ids: Array = [DisplayServer.MAIN_WINDOW_ID] + _main._coops.map(func(c): return c.get_window_id())
	for id in CoopHen.z_order_by_x(_main._z_entries()):   # 照疊順序由下往上蓋（右邊那隻在最上面）
		var i := ids.find(id)
		var img: Image = imgs[i]
		img.convert(Image.FORMAT_RGBA8)
		var r: Rect2i = rects[i]
		canvas.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), r.position - box.position + Vector2i(pad, pad))
	canvas.save_png(_out.path_join("%s.png" % tag))
	print("[shot] %s.png  %s" % [tag, ", ".join(rects.map(func(r): return "%s+%s" % [r.position, r.size]))])


## 第 i 個視窗（0 = 主視窗）的窩中心螢幕 x、底欄左右緣（實際 px；主視窗的右緣含 ≡ 的紅點）。
func _nest_x(i: int) -> int:
	return _main.nest_screen_x() if i == 0 else (_main._coops[i - 1] as CoopHen).nest_screen_x()


func _bar_px(i: int) -> Vector2:
	if i == 0:
		var k: float = _main.get_window().content_scale_factor
		var x := float(DisplayServer.window_get_position().x)
		return Vector2(x + _main._bar.position.x * k, x + (_main._bar.position.x + _main._bar.size.x + _main.NEW_DOT_OUT) * k)
	var c: CoopHen = _main._coops[i - 1]
	return Vector2(c.position.x + c._bar.position.x * c.content_scale_factor, c.position.x + (c._bar.position.x + c._bar.size.x) * c.content_scale_factor)


## 每隻都在 place_beside 擺的位置（上緣對齊，碰到螢幕底就往上夾）；窩跟右邊那隻的窩隔 nest_pitch；
## 兩條底欄之間 >= BAR_GAP_X × 倍率（視窗會疊，底欄不會）。疊順序：由左到右、主視窗（最右邊）在最上面。
func _check_line(tag: String, idx: Array) -> void:
	var rects := _rects()
	for i in idx:
		var me: Rect2i = rects[i]
		var right: Rect2i = rects[i - 1]
		var c: CoopHen = _main._coops[i - 1]
		var a: Vector2 = _main.line_anchor() if i == 1 else (_main._coops[i - 2] as CoopHen).line_anchor()
		var want: Vector2i = c.beside_pos(right.position, right.size, a.x, a.y)
		_check(me.position == want, "%s：第 %d 隻在排好的位置（%s == %s）" % [tag, i, me.position, want])
		var k := c.content_scale_factor
		var pet := c.world.scale.x * k
		var pitch := _nest_x(i - 1) - _nest_x(i)
		var need := CoopHen.nest_pitch(pet, k, a.y, c.bar_extents().y)
		_check(pitch >= CoopHen.MIN_NEST_PITCH * pet - 1.0 and absf(pitch - need) <= 1.5, "%s：第 %d 隻的窩隔右邊那隻 %d px（要 %.1f，至少 124 × %.2f）" % [tag, i, pitch, need, pet])
		var gap := _bar_px(i - 1).x - _bar_px(i).y
		_check(gap >= CoopHen.BAR_GAP_X * k - 0.01, "%s：第 %d 隻的底欄跟右邊那條隔 %.1f px（>= %.1f，不疊）" % [tag, i, gap, CoopHen.BAR_GAP_X * k])
	var order: Array = CoopHen.z_order_by_x(_main._z_entries())
	var by_x: Array = range(rects.size())
	by_x.sort_custom(func(x: int, y: int) -> bool: return _nest_x(x) < _nest_x(y))
	var ids: Array = [DisplayServer.MAIN_WINDOW_ID] + _main._coops.map(func(cc): return cc.get_window_id())
	_check(order == by_x.map(func(j: int): return ids[j]), "%s：疊順序由左到右，最右邊的在最上面（%s）" % [tag, str(order)])


func _run() -> void:
	current_scene = _main   # Main 只在自己是 current_scene 時開其他的雞
	_main._accounts = _main._accounts.filter(func(a): return a.get("main", false) or KEEP.has(a.id))   # 只留三隻（12-05 起 hens_off 換成 agents／hen_count）
	_main._sync_coops()
	_main._apply_zoom(1.0)
	await _wait(5.0)
	var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	print("[shot] 螢幕可用範圍 %s，雞 %d 隻" % [usable, _main._coops.size() + 1])
	_check(_main._coops.size() == 2, "兩隻其他帳號的雞（Codex A、Grok）")
	if _main._coops.size() != 2:
		quit(1)
		return

	# a：100%
	_check_line("100%", [1, 2])
	var gap_100: int = _main_rect().end.x - (_rects()[1] as Rect2i).end.x
	await _save("a_100")

	# b：150%（設定頁按 +，同 _on_settings_apply 但不寫 window.json）
	var main_end := _main_rect().end
	_main._apply_zoom(1.5)
	await _wait(1.5)
	_check_line("150%", [1, 2])
	var gap_150: int = _main_rect().end.x - (_rects()[1] as Rect2i).end.x
	# 窩隔 max(162 × 雞的倍率, 底欄要的)：這個測試的版面底欄不跟著大小放大（_owns_scale = false），150% 時是窩的 243 撐著
	_check(gap_150 > gap_100 and gap_150 >= roundi(CoopHen.MIN_NEST_PITCH * 1.5) - 1, "雞跟雞的距離跟著變大：100%% %d px → 150%% %d px（>= 124 × 1.5）" % [gap_100, gap_150])
	_check(_main_rect().end == main_end, "主視窗右下角不動（%s == %s）" % [_main_rect().end, main_end])
	await _save("b_150")

	# c：最左那隻（Grok）拖走，再改回 100%：拖走的右下角不動，Codex 重新貼回主視窗旁邊
	var grok: CoopHen = _main._coops[1]
	grok.position += Vector2i(-160, -120)
	await _wait(0.5)
	var grok_end := Vector2i(grok.position + grok.size)
	_main._apply_zoom(1.0)
	await _wait(1.5)
	_check_line("拖走一隻後 100%", [1])
	_check(Vector2i(grok.position + grok.size) == grok_end, "拖走的那隻右下角不動（%s == %s）" % [grok.position + grok.size, grok_end])
	_check(not grok.is_beside((_rects()[1] as Rect2i).position, (_rects()[1] as Rect2i).size), "拖走的那隻沒被拉回隊伍")
	var gap_back: int = _main_rect().end.x - (_rects()[1] as Rect2i).end.x
	_check(absi(gap_back - gap_100) <= 2, "改回 100%% 距離也回來（%d ≈ %d；假帳號的 %% 一直在變，血條字寬差一點）" % [gap_back, gap_100])
	await _save("c_dragged_100")

	print("ALL OK" if _fails == 0 else "FAILED %d" % _fails)
	quit(0 if _fails == 0 else 1)
