extends SceneTree
## 檢查＋審圖：照用量排左右（2026-12-09 David：「the game should automatically swap the pets' places based on token usage %. Do a sliding swap」）。
## 要開視窗，不能 --headless：
##   godot --path godot -s res://tests/usage_order_shot.gd -- --demo-accounts --mute --shot-out=<目錄>
## 三隻：主視窗（Claude，--demo-accounts 時她不能換人跟：永遠最右）＋ Codex A ＋ Grok。兩隻旁邊的雞的 % 用寫的（假帳號自己的資料先拔掉）。
##   a：開場（主視窗、Codex、Grok）；b：Grok 60 > Codex 40，沒人做完事 → 不動；Grok 做完一件事 → 窩不動、兩隻雞走過去交換
##   （2026-12-10 hen-walk-swap；b1–b4 = 站起來、走到一半、交會、坐下去，b_grok_first = 換完）變成主視窗、Grok、Codex；
##   c：Codex 90 做完事 → 走回來（c1 = 走到一半）；d：Grok 91（只多 1，不到 ORDER_MARGIN）→ 不換；e：Grok 拖走、99、做完事 → 不換（有一隻不在隊伍裡）。
## 每一步檢查：_line() 的順序、窩的 x 由右到左遞減、主視窗不動、每隻都排在右邊那隻旁邊、疊順序最右邊在最上面。全部通過印 "ALL OK"。
## 主視窗換人跟（真的帳號）在 test_usage_order.gd（headless）。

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
	var walk: HenWalkSwap = _main._walk   # 雞正在走：走路的視窗疊在最上面
	if is_instance_valid(walk):
		var wimg := walk.get_texture().get_image()
		wimg.convert(Image.FORMAT_RGBA8)
		canvas.blend_rect(wimg, Rect2i(Vector2i.ZERO, wimg.get_size()), walk.position - box.position + Vector2i(pad, pad))
	canvas.save_png(_out.path_join("%s.png" % tag))
	print("[shot] %s.png  %s" % [tag, ", ".join(rects.map(func(r): return "%s+%s" % [r.position, r.size]))])



func _set_pct(c: CoopHen, pct: float) -> void:
	c._on_limits({"pct": pct, "resets_at": Time.get_unix_time_from_system() + 3600.0, "minutes": 300}, {}, false)


## 等 first 排到主視窗旁邊、滑完（最多 12 秒：她得先把最後幾口吃完）。
func _swapped(first: CoopHen) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 12000 and not (_main._coops[0] == first and _main._slide.is_empty()):
		await process_frame
	await _wait(0.3)


## 等每隻都走得了（40% 那隻消風的氣球飛完；還在飛的話會照舊整排滑，這裡要拍的是走路）。
func _settled() -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 15000 and not _main._line().all(func(m): return m.hen.can_walk()):
		await process_frame


## 等雞走到第 t 秒（HenWalkSwap.elapsed），停在那一格存圖、檢查視窗都沒動（窩不動、只有雞走），再讓牠們走完。
func _save_walking(tag: String, t: float, before: Array) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 12000 and not (is_instance_valid(_main._walk) and _main._walk.elapsed() >= t):
		await process_frame
	var walk: HenWalkSwap = _main._walk
	_check(is_instance_valid(walk), "%s：雞正在走（走路的視窗開著）" % tag)
	if not is_instance_valid(walk):
		return
	_main.set_process(false)   # 停在這一格
	_check(_rects() == before, "%s：視窗（窩、血條）都沒動" % tag)
	var facing: Array = []
	for i in walk.walker_count():
		var p: Dictionary = walk.walker_pose(i)
		var dir: float = HenWalkSwap.heading(walk._walkers[i])
		facing.append(p.beat != "walk" or p.flip == (dir < 0.0))
	_check(walk.walker_count() == 2 and not facing.has(false), "%s：兩隻在走、面向走的方向" % tag)
	await _save(tag)
	_main.set_process(true)


func _m_rect(m) -> Rect2i:
	return _main_rect() if m == _main else Rect2i((m as CoopHen).position, (m as CoopHen).size)


func _nest(m) -> int:
	return m.nest_screen_x()


## want = 由右到左應該是誰；right_edge = 隊伍右緣該在哪（-1 = 不檢查）。
func _check_order(tag: String, want: Array, right_edge := -1) -> void:
	var line: Array = _main._line()
	_check(line == want and _main._slide.is_empty(), "%s：順序對、滑完了（%s）" % [tag, ", ".join(line.map(func(m): return "%d%%" % roundi(m.usage_pct())))])
	for i in range(1, want.size()):
		_check(_nest(want[i]) < _nest(want[i - 1]), "%s：第 %d 隻的窩在右邊那隻的左邊（%d < %d）" % [tag, i, _nest(want[i]), _nest(want[i - 1])])
		var r := _m_rect(want[i - 1])
		_check(_main._m_is_beside(want[i], r.position, r.size, want[i - 1].line_anchor()), "%s：第 %d 隻貼著右邊那隻排" % [tag, i])
	if right_edge >= 0:
		_check(_m_rect(want[0]).end.x == right_edge, "%s：主視窗不動（%d == %d）" % [tag, _m_rect(want[0]).end.x, right_edge])
	var top: int = CoopHen.z_order_by_x(_main._z_entries())[-1]
	var top_want: int = DisplayServer.MAIN_WINDOW_ID if want[0] == _main else (want[0] as CoopHen).get_window_id()
	_check(top == top_want, "%s：最右邊那隻疊在最上面" % tag)


func _run() -> void:
	current_scene = _main
	_main._accounts = _main._accounts.filter(func(a): return a.get("main", false) or KEEP.has(a.id))
	_main._sync_coops()
	_main._apply_zoom(1.0)
	await _wait(5.0)
	_check(_main._coops.size() == 2, "兩隻其他帳號的雞（Codex A、Grok）")
	if _main._coops.size() != 2:
		quit(1)
		return
	var codex: CoopHen = _main._coops[0] if _main._coops[0].account.id == KEEP[0] else _main._coops[1]
	var grok: CoopHen = _main._coops[1] if codex == _main._coops[0] else _main._coops[0]
	for c: CoopHen in [codex, grok]:   # 假帳號自己的資料拔掉：% 跟「做完事」都由這裡給
		c.usage.limits_changed.disconnect(c._on_limits)
		c.usage.state_changed.disconnect(c._on_state)
		c.usage.tokens.disconnect(c._on_tokens)
	_set_pct(codex, 50.0)
	_set_pct(grok, 30.0)
	_main._order_task_done(KEEP[0])
	await _wait(1.5)
	var edge := _main_rect().end.x
	_check_order("a 開場 Codex 50 > Grok 30", [_main, codex, grok], edge)
	await _save("a_default")
	_set_pct(codex, 50.0)   # 開場那次「做完事」之後的下一筆 %（還會再看一次）先用掉、等它看完：b 改 % 時才真的沒人做完事
	var w0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - w0 < 12000 and _main._order_pending:
		await process_frame

	_set_pct(codex, 40.0)
	_set_pct(grok, 60.0)
	await _wait(2.0)
	_check(_main._line() == [_main, codex, grok] and _main._slide.is_empty() and not _main._order_pending, "b：% 變了但沒人做完事，不動（不輪詢）")
	await _settled()
	var before := _rects()
	grok._on_state("busy")
	grok._on_state("idle")
	await _save_walking("b1_stand_up", 0.08, before)   # 做完事後她還在吃最後幾口：吃完才換（連吃數完）
	await _save_walking("b2_mid_walk", 0.40, before)
	await _save_walking("b3_crossing", 0.58, before)
	await _save_walking("b4_sit_down", 0.93, before)
	await _swapped(grok)
	_check_order("b Grok 60 > Codex 40", [_main, grok, codex], edge)
	await _save("b_grok_first")

	_set_pct(codex, 90.0)
	await _settled()
	before = _rects()
	codex._on_state("busy")
	codex._on_state("idle")
	await _save_walking("c1_mid_walk", 0.45, before)
	await _swapped(codex)
	_check_order("c Codex 90", [_main, codex, grok], edge)
	await _save("c_codex_back")

	_set_pct(grok, 91.0)
	grok._on_state("busy")
	grok._on_state("idle")
	await _wait(5.0)
	_check_order("d Grok 91 只多 1（不到 %.0f）：不換" % _main.ORDER_MARGIN, [_main, codex, grok], edge)

	grok.position += Vector2i(-160, -120)
	_set_pct(grok, 99.0)
	grok._on_state("busy")
	grok._on_state("idle")
	await _wait(5.0)
	_check(_main._line() == [_main, codex, grok] and _main._slide.is_empty(), "e：Grok 被拖走，99% 做完事也不換")
	await _save("e_dragged")

	print("ALL OK" if _fails == 0 else "FAILED %d" % _fails)
	quit(0 if _fails == 0 else 1)
