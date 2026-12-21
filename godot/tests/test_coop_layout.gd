extends SceneTree
## Compact Coop（2026-12-06 Boss 交接單 .claude/handoffs/2026-12-06-compact-coop-ae.md，David 選 A + E + 右邊的在上面）headless 測試：
##   godot --headless --path godot -s res://tests/test_coop_layout.gd
##   [1] 擠一點的算法（CoopHen.nest_pitch／bar_span）：窩跟窩隔 MIN_NEST_PITCH（162），字長的底欄自己撐開，底欄之間 >= BAR_GAP_X
##   [2] 真的兩隻 CoopHen 排在一起：Lv1–4 × 大小 25/50/100/150/200% × 顯示比例 100/150/200% × 整隻一起放大開／關 × 短／長的字：
##       兩條底欄（實際 px）之間 >= BAR_GAP_X × 倍率、窩隔得剛好；Main 那種底欄（計數格＋≡＋紅點）在右邊也一樣
##   [3] is_beside：擺好沒動 = 排著（底欄變寬也算）；拖走 = 不排
##   [4] 疊順序 CoopHen.z_order_by_x：由左到右（最右邊最後拉 = 在最上面），拖過也照 x，氣泡開著的排最後
##   [5] UsageBar：Weekly／Fable 細條 5 px、custom_text／custom_color、format_tokens_short、讀到 % 換手
##   [6] 血條對齊（2026-12-14 David：「The bars should be aligned」）：一排視窗留一樣高的底欄（strip_min），血條、Weekly 細條的上下緣
##       （螢幕 px）整排同一條線——細條有／沒有 × 字長短（「Antigravity: 5%」「Grok Build: 58%」）× 大小 × 顯示比例
##   [7] 真的 Main ＋兩隻 CoopHen：誰多了／少了細條，下一幀整排一起變高變矮（Main._line_strip），血條離視窗底一樣遠
## 全部在暫存目錄（假的 Antigravity 資料夾），不碰玩家的資料。全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。

const ZOOMS := [0.25, 0.5, 1.0, 1.5, 2.0]
const UIS := [1.0, 1.5, 2.0]
const SHORT := "AG · 8.7M"
const LONG := "Antigravity B · 1.2M tokens"   # 比 BAR_BOX_W 寬很多：要把雞撐開

var _fails := 0
var _tmp := ""


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	_run()


func _run() -> void:
	_tmp = OS.get_user_data_dir().path_join("test_coop_layout")
	if DirAccess.dir_exists_absolute(_tmp):
		OS.move_to_trash(_tmp)
	DirAccess.make_dir_recursive_absolute(_tmp)
	_test_math()
	await _test_windows()
	_test_z_order()
	await _test_bars()
	await _test_align()
	await _test_align_main()
	OS.move_to_trash(_tmp)
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


# ---------------------------------------------------------------- [1]

func _test_math() -> void:
	print("[1] 擠一點：窩隔 MIN_NEST_PITCH、底欄不疊")
	_check(is_equal_approx(CoopHen.MIN_NEST_PITCH, 124.0) and is_equal_approx(CoopHen.BAR_GAP_X, 4.0), "MIN_NEST_PITCH 124、BAR_GAP_X 4")
	var main_span := CoopHen.bar_span(284.0, 154.0, 400.0, 4.0)   # 主視窗：計數格 120 + 間隔 6 + ≡ 28、紅點凸出 4
	_check(main_span == Vector2(77, 81), "主視窗的底欄：窩左 77、右 81（含紅點）（%s）" % main_span)
	var coop_span := CoopHen.bar_span(284.0, 120.0, 400.0)
	_check(coop_span == Vector2(60, 60), "其他雞的底欄：窩左右各 60（%s）" % coop_span)
	_check(is_equal_approx(CoopHen.nest_pitch(1.0, 1.0, main_span.x, coop_span.y), 141.0), "主視窗左邊那隻：77 + 60 + 4 = 141 > 124 → 底欄隔 4")
	_check(is_equal_approx(CoopHen.nest_pitch(1.0, 1.0, coop_span.x, coop_span.y), 124.0), "兩隻其他雞：60 + 60 + 4 = 124 → 窩隔 124")
	_check(is_equal_approx(CoopHen.nest_pitch(1.0, 1.0, 120.0, 90.0), 214.0), "字長的底欄（左伸 120、右伸 90）：撐開到 120 + 90 + 4 = 214")
	_check(is_equal_approx(CoopHen.nest_pitch(2.0, 2.0, 154.0, 60.0), 282.0), "200% 主視窗旁：154 + (60 + 4) × 2 = 282")
	_check(is_equal_approx(CoopHen.nest_pitch(0.5, 1.0, 77.0, 60.0), 141.0), "測試的版面（雞 50%、底欄 100%）：窩 62 不夠、照底欄 141")
	var narrow := CoopHen.bar_span(91.0, 120.0, 120.0)   # 25%：視窗只有底欄寬，底欄夾在視窗裡、不對窩置中
	_check(narrow == Vector2(91, 29), "視窗比底欄窄時照夾過的位置算（%s）" % narrow)
	# 照 beside_pos 的取整（往左 floor），每種組合兩條底欄之間都 >= BAR_GAP_X × k
	var worst := INF
	for pet: float in [0.25, 0.375, 0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 2.5, 3.0, 4.0]:
		for k: float in [1.0, 1.25, 1.5, 2.0, pet]:
			for right_w: float in [120.0, 154.0, 171.0, 260.0]:
				for my_w: float in [120.0, 137.0, 260.0]:
					var right_pos := 2001
					var right_nest := right_pos + 284.37 * pet
					var right_left := right_w / 2.0 * k
					var my_right := my_w / 2.0
					var pitch := CoopHen.nest_pitch(pet, k, right_left, my_right)
					var my_nest_local := 284.37 * pet / k
					var p := floori(right_nest - pitch - my_nest_local * k)
					var gap := (right_nest - right_left) - (p + (my_nest_local + my_right) * k)
					worst = minf(worst, gap - CoopHen.BAR_GAP_X * k)
					var nest_gap := right_nest - (p + my_nest_local * k)
					if nest_gap < CoopHen.MIN_NEST_PITCH * pet - 0.001:
						worst = -INF
	_check(worst >= -0.001, "大小 25–400%% × 倍率 × 底欄寬：底欄間隔 >= BAR_GAP_X × k、窩 >= MIN_NEST_PITCH（最緊多 %.3f px）" % worst)


# ---------------------------------------------------------------- [2]

func _coop(tag: String, order: int) -> CoopHen:
	var home := _tmp.path_join(tag)
	DirAccess.make_dir_recursive_absolute(home.path_join("brain"))
	var cfg := AppConfig.new()
	var c := CoopHen.new()
	c.setup(cfg, {"id": "antigravity|" + tag, "service": "antigravity", "dir": home, "letter": "AB"[order], "order": order,
		"label": "Antigravity " + "AB"[order]})
	get_root().add_child(c)
	return c


## 底欄（實際 px）：x = 左緣、y = 右緣（主視窗那種要加紅點：extra）。
func _bar_px(c: CoopHen, at: Vector2i) -> Vector2:
	var k := c.content_scale_factor
	return Vector2(at.x + c._bar.position.x * k, at.x + (c._bar.position.x + c._bar.size.x) * k)


func _label(c: CoopHen, text: String) -> void:
	c._usage_bar.custom_text = text
	c._usage_bar.set_pct(87.0)


func _test_windows() -> void:
	print("[2] 真的兩隻排在一起：Lv1–4 × 大小 × 顯示比例 × 字長短，底欄不疊、窩隔得剛好")
	var right := _coop("right", 0)
	var left := _coop("left", 1)
	for i in 3:
		await process_frame
	var t0 := Time.get_ticks_msec()
	while not (right._drawn and left._drawn) and Time.get_ticks_msec() - t0 < 3000:
		await process_frame
	_check(right._drawn and left._drawn, "兩隻都畫好了（headless 也會搬進來）")
	var cases := 0
	var bad := []
	var tight := INF
	var pitch_off := 0.0
	for ps in [true, false]:
		for ui in UIS:
			for z in ZOOMS:
				for labels in [[SHORT, SHORT], [LONG, SHORT], [SHORT, LONG], [LONG, LONG]]:
					for lv in [1, 2, 3, 4]:
						for c: CoopHen in [right, left]:
							c.pet_scale = ps
							c.apply_zoom(z, ui)
							c.hen.on_snapshot(lv, 0.0)
						_label(right, labels[0])
						_label(left, labels[1])
						right.position = Vector2i(3000, 900)
						var a := right.line_anchor()
						var p := left.place_beside(right.position, right.size, a.x, a.y)
						right._place_bar()
						left._place_bar()
						cases += 1
						var k := left.content_scale_factor
						var pet := left.world.scale.x * k
						var gap := _bar_px(right, right.position).x - _bar_px(left, p).y
						tight = minf(tight, gap - CoopHen.BAR_GAP_X * k)
						var nest_gap := float(right.nest_screen_x() - left.nest_screen_x())
						var want := CoopHen.nest_pitch(pet, k, right.line_anchor().y, left.bar_extents().y)
						if labels == [SHORT, SHORT] and k == pet:
							pitch_off = maxf(pitch_off, absf(nest_gap - CoopHen.MIN_NEST_PITCH * pet))
						if gap < CoopHen.BAR_GAP_X * k - 0.01 or nest_gap < want - 1.0 or nest_gap > want + 2.0:
							bad.append("ps=%s ui=%.2f z=%.2f %s Lv%d gap=%.2f pitch=%.1f/%.1f" % [ps, ui, z, labels, lv, gap, nest_gap, want])
	_check(bad.is_empty(), "%d 種組合：底欄之間 >= BAR_GAP_X × 倍率（最緊多 %.2f px）、窩照 nest_pitch 排%s" % [cases, tight, "" if bad.is_empty() else "；壞的：\n      " + "\n      ".join(bad.slice(0, 8))])
	_check(pitch_off <= 1.0, "整隻一起放大（真的在玩）、字短：窩剛好隔 124 × 倍率（最多差 %.2f px）" % pitch_off)
	# 100%：Lv4 兩隻胖雞重疊多少（只是印出來看）
	for c: CoopHen in [right, left]:
		c.pet_scale = true
		c.apply_zoom(1.0, 1.0)
		c.hen.on_snapshot(4, 0.0)
	_label(right, SHORT)
	_label(left, SHORT)
	var a1 := right.line_anchor()
	left.place_beside(right.position, right.size, a1.x, a1.y)
	var hr := right.hen_screen_rect()
	var hl := left.hen_screen_rect()
	print("       100%% Lv4：右邊那隻的框 %s、左邊 %s，重疊 %d px（右邊那隻疊在上面）" % [hr, hl, hl.end.x - hr.position.x])
	_check(right.nest_screen_x() - left.nest_screen_x() == 124 or right.nest_screen_x() - left.nest_screen_x() == 125, "100%%：窩中心隔 124（%d）" % (right.nest_screen_x() - left.nest_screen_x()))

	print("[3] is_beside：擺好沒動 = 排著、底欄變寬也算；拖走 = 不排")
	_check(left.is_beside(right.position, right.size, a1.x, a1.y), "剛擺好：排著")
	_label(right, LONG)   # 右邊那條變寬：beside_pos 變了，但誰都沒動
	var a2 := right.line_anchor()
	_check(left.beside_pos(right.position, right.size, a2.x, a2.y) != left.spot(), "（前提）底欄變寬後該擺的位置變了")
	_check(left.is_beside(right.position, right.size, a2.x, a2.y), "底欄變寬：還算排著（Main 接著照新的寬度重排）")
	var p2 := left.place_beside(right.position, right.size, a2.x, a2.y)
	right._place_bar()
	left._place_bar()
	_check(_bar_px(right, right.position).x - _bar_px(left, p2).y >= CoopHen.BAR_GAP_X - 0.01, "重排之後：底欄還是隔 >= 4")
	# 同一幀字的寬度變了＋多一條 Weekly 細條（Antigravity 從照枚數換成真的 %，2026-12-08）：視窗自己從右下角往上長，不算被拖走
	var at3 := left.spot()
	left._on_limits({"pct": 38.0, "resets_at": 0.0, "minutes": 300}, {"pct": 14.0, "resets_at": 0.0, "minutes": 10080}, false)
	_check(left._weekly_bar.visible and left.spot() != at3,
		"（前提）換成 %＋Weekly 細條：視窗長高（位置變了）")
	_check(left.is_beside(right.position, right.size, a2.x, a2.y), "換成 %＋多一條細條同一幀：還算排著（Main 接著重排，底欄不疊）")
	var p3 := left.place_beside(right.position, right.size, a2.x, a2.y)
	left._place_bar()
	_check(_bar_px(right, right.position).x - _bar_px(left, p3).y >= CoopHen.BAR_GAP_X - 0.01, "重排之後：底欄還是隔 >= 4")
	left.position += Vector2i(-160, -120)
	_check(not left.is_beside(right.position, right.size, a2.x, a2.y), "拖走：不排了")
	right.position += Vector2i(40, 0)
	left.position -= Vector2i(-160, -120)
	_check(not left.is_beside(right.position, right.size, a2.x, a2.y), "右邊那隻被拖走：左邊這隻也不算排著（不跟著跑）")
	right.queue_free()
	left.queue_free()
	await process_frame


# ---------------------------------------------------------------- [4]

func _test_z_order() -> void:
	print("[4] 疊順序：由左到右拉，最右邊在最上面")
	var line := [{"id": 0, "x": 1800}, {"id": 11, "x": 1638}, {"id": 12, "x": 1476}]   # 主視窗、往左兩隻（Main._coops 的順序）
	_check(CoopHen.z_order_by_x(line) == [12, 11, 0], "排好的一排：最左先拉、主視窗最後（最上面）（%s）" % str(CoopHen.z_order_by_x(line)))
	var dragged := [{"id": 0, "x": 1800}, {"id": 11, "x": 2100}, {"id": 12, "x": 1476}]   # Codex 被拖到主視窗右邊
	_check(CoopHen.z_order_by_x(dragged) == [12, 0, 11], "拖過：照窩的 x，拖到右邊的那隻在最上面（%s）" % str(CoopHen.z_order_by_x(dragged)))
	var shuffled := [{"id": 12, "x": 1476}, {"id": 0, "x": 1800}, {"id": 11, "x": 1638}]
	_check(CoopHen.z_order_by_x(shuffled) == [12, 11, 0], "傳進來的順序不影響")
	var tip := [{"id": 0, "x": 1800}, {"id": 11, "x": 1638, "front": true}, {"id": 12, "x": 1476}]
	_check(CoopHen.z_order_by_x(tip) == [12, 0, 11], "氣泡開著的那隻排最後（%s）" % str(CoopHen.z_order_by_x(tip)))
	var tie := [{"id": 5, "x": 100}, {"id": 6, "x": 100}, {"id": 7, "x": 50}]
	_check(CoopHen.z_order_by_x(tie) == [7, 5, 6], "x 一樣：照原本的順序")
	_check(CoopHen.z_order_by_x([]) == [], "沒有：空的")
	# 照用量排左右（2026-12-09）：pcts 由右到左，回傳新的由右到左（索引）
	_check(CoopHen.usage_order([20.0, 60.0, 40.0], 2.0) == [1, 2, 0], "用最多的排最右：60、40、20（%s）" % str(CoopHen.usage_order([20.0, 60.0, 40.0], 2.0)))
	_check(CoopHen.usage_order([90.0, 91.0, 40.0], 2.0) == [0, 1, 2], "只多 1（不到 2）：不換")
	_check(CoopHen.usage_order([90.0, 92.5, 40.0], 2.0) == [1, 0, 2], "多 2.5：換")
	_check(CoopHen.usage_order([0.0, 0.0, 0.0], 2.0) == [0, 1, 2] and CoopHen.usage_order([50.0], 2.0) == [0] and CoopHen.usage_order([], 2.0) == [], "都一樣、只有一隻、沒有：照原本的")
	_check(CoopHen.usage_order([10.0, 11.5, 13.0], 2.0) == [2, 1, 0], "一格一格差 1.5、頭尾差 3：整排照 % 重排（%s）" % str(CoopHen.usage_order([10.0, 11.5, 13.0], 2.0)))


# ---------------------------------------------------------------- [5]

func _test_bars() -> void:
	print("[5] UsageBar：細條 5 px、custom_text／custom_color、token 短字、讀到 % 換手")
	var cfg := AppConfig.new()
	var stripe := UsageBar.new()
	stripe.cfg = cfg
	stripe.moment = "weekly_bar"
	stripe.key = SessionUsage.WEEKLY_ALL
	stripe.title = "Weekly"
	stripe.tiers = UsageBar.WEEKLY_TIERS
	stripe.compact_stripe = true
	stripe.custom_minimum_size = Vector2(CoopHen.BAR_BOX_W, UsageBar.STRIPE_H)
	get_root().add_child(stripe)
	stripe.set_text("Weekly: …")
	_check(stripe.get_combined_minimum_size() == Vector2(120, 5), "細條最小 120 × 5（%s）" % stripe.get_combined_minimum_size())
	stripe.set_pct(42.0)
	_check(stripe.get_combined_minimum_size() == Vector2(120, 5), "填上 42% 也不因為字變寬（不寫字）")
	_check(is_equal_approx(UsageBar.STRIPE_H, 5.0) and is_equal_approx(Main_BAR_STRIPE_SEP(), 3.0), "細條 5 px、間隔 3")
	_check(stripe._base_color(1) == Color("#3D9BE9") and stripe._base_color(4) == UsageBar.LEVEL_COLORS[3], "Weekly 藍（weekly_bar B），80% 起紅")
	stripe.queue_free()

	var bar := UsageBar.new()
	bar.cfg = cfg
	bar.title = "Antigravity"
	bar.custom_minimum_size = Vector2(CoopHen.BAR_BOX_W, CoopHen.BAR_H)
	get_root().add_child(bar)
	bar.set_text("Antigravity")
	bar.custom_text = "AG · 140k"
	bar.custom_color = CoopHen.AG_COLOR
	bar.set_pct(14.0)
	_check(bar._label() == "AG · 140k", "%% 模式寫 custom_text（%s）" % bar._label())
	_check(bar._fill_color() == CoopHen.AG_COLOR and bar._base_color(4) == CoopHen.AG_COLOR, "填色固定天藍（不照級數變色）")
	var w_short := bar.get_combined_minimum_size().x
	bar.custom_text = "Antigravity B · 1.2M tokens"
	_check(bar.get_combined_minimum_size().x > w_short and bar.get_combined_minimum_size().x > CoopHen.BAR_BOX_W, "字變長：最小寬跟著變（%.0f → %.0f）" % [w_short, bar.get_combined_minimum_size().x])
	bar.clear_custom()
	_check(bar.custom_text == "" and bar.custom_color.a == 0.0 and bar._label().begins_with("Antigravity: "), "clear_custom：回到「Antigravity: X%%」（%s）" % bar._label())
	_check(bar._base_color(1) == UsageBar.LEVEL_COLORS[0], "危險色回來（Lv1 綠）")
	bar.queue_free()

	var cases := {0: "0", 999: "999", 1000: "1k", 140000: "140k", 999999: "999k", 1000000: "1.0M", 1250000: "1.2M", 8700000: "8.7M", 10000000: "10.0M", -5: "0"}
	var wrong := []
	for n in cases:
		if UsageBar.format_tokens_short(n) != cases[n]:
			wrong.append("%d → %s（要 %s）" % [n, UsageBar.format_tokens_short(n), cases[n]])
	_check(wrong.is_empty(), "format_tokens_short：0 / 140k / 1.2M / 8.7M / 10.0M %s" % ", ".join(wrong))
	_check(CoopHen.token_label("Antigravity", 0) == "AG · 0" and CoopHen.token_label("Antigravity B", 140000) == "AG B · 140k", "血條上的字：「AG · 0」「AG B · 140k」")
	_check(CoopHen.token_label("Codex B", 1250000) == "Codex B · 1.2M", "別家：「Codex B · 1.2M」")
	_check(CoopHen.token_color("antigravity", 1) == CoopHen.AG_COLOR and CoopHen.token_color("codex", 0) == Accounts.feather("codex", 0), "Antigravity 天藍、Codex 照羽毛色")
	_check(CoopHen.token_color("grok", 0).get_luminance() >= 0.35, "Grok 炭黑調亮（深槽上看得到）")
	_check(CoopHen.token_detail("Antigravity", 14, cfg) == "Antigravity · 140,000 / 10.0M (14/1000)", "氣泡：%s" % CoopHen.token_detail("Antigravity", 14, cfg))

	# 真的 CoopHen：沒有 % 時天藍填、讀到 % 換手
	var c := _coop("handoff", 0)
	for i in 3:
		await process_frame
	c._on_tokens(cfg.tokens_per_count * 870)
	var ub: UsageBar = c._usage_bar
	_check(ub.custom_text == "AG A · 8.7M" and ub.custom_color == CoopHen.AG_COLOR and is_equal_approx(ub._target, 87.0), "870 枚：「AG A · 8.7M」天藍填到 87%%（%s %.1f）" % [ub.custom_text, ub._target])
	_check(c.hen.level == 4, "870 枚（87%）：第 4 級")
	_check(c._weekly_bar.compact_stripe and c._weekly_bar.get_combined_minimum_size().y == UsageBar.STRIPE_H, "Weekly 細條 5 px")
	var strip0 := c._bar_strip()
	c._on_limits({"pct": 30.0, "resets_at": 0.0, "minutes": 300}, {"pct": 42.0, "resets_at": 0.0, "minutes": 10080}, false)
	_check(ub.custom_text == "" and ub.custom_color.a == 0.0 and c._meter, "讀到 %：換回「名字: %」")
	_check(c._weekly_bar.visible and c._bar_strip() - strip0 == int(UsageBar.STRIPE_H) + CoopHen.BAR_STRIPE_SEP, "多一條 Weekly 細條：底欄那條只高 8（%d → %d）" % [strip0, c._bar_strip()])
	c.tip_hover_override = 1
	c._tip_tick(Vector2.ZERO)
	_check(c.tip_open() and c._tip_weekly.text.begins_with("Antigravity A weekly 42%"), "滑過：氣泡打開、寫 Weekly 的 %%（%s）" % c._tip_weekly.text)
	c.tip_hover_override = 0
	c._tip_tick(Vector2.ZERO)
	_check(c.tip_open(), "剛離開：還留一下（TIP_LINGER_SEC）")
	await create_timer(CoopHen.TIP_LINGER_SEC + 0.15).timeout
	c._tip_tick(Vector2.ZERO)
	_check(not c.tip_open(), "離開 %.2f 秒後收起來" % CoopHen.TIP_LINGER_SEC)
	c.queue_free()
	await process_frame


# ---------------------------------------------------------------- [6]

## 那個 Control 在螢幕上的上緣、下緣（實際 px）。
func _edges(c: CoopHen, ctl: Control) -> Vector2:
	var r := ctl.get_global_rect()
	var k := c.content_scale_factor
	return Vector2(c.spot().y + r.position.y * k, c.spot().y + r.end.y * k)


const WK := {"pct": 14.0, "resets_at": 0.0, "minutes": 10080}


func _test_align() -> void:
	print("[6] 血條對齊：細條有／沒有 × 字長短 × 大小 × 顯示比例，血條跟細條都在同一條線上")
	var right := _coop("al_right", 0)
	var left := _coop("al_left", 1)
	for i in 3:
		await process_frame
	var t0 := Time.get_ticks_msec()
	while not (right._drawn and left._drawn) and Time.get_ticks_msec() - t0 < 3000:
		await process_frame
	var cases := 0
	var bad := []
	var seen_uneven := false
	for ui in [1.0, 1.1, 1.25, 1.5, 2.0]:
		for z in [0.5, 1.0, 1.5]:
			for stripes in [[false, false], [true, false], [false, true], [true, true]]:
				for titles in [["", "Antigravity"], ["Grok Build", "Antigravity"], ["Antigravity", ""]]:
					var both: Array[CoopHen] = [right, left]
					for i in 2:
						var c := both[i]
						c.pet_scale = true
						c._usage_bar.title = titles[i]
						c._on_limits({"pct": [27.0, 5.0][i], "resets_at": 0.0, "minutes": 300}, WK if stripes[i] else {}, false)
					seen_uneven = seen_uneven or right._bar_strip() != left._bar_strip()
					var strip := maxi(right._bar_strip(), left._bar_strip())   # Main._apply_zoom 做的事
					for c in both:
						c.strip_min = strip
						c.apply_zoom(z, ui)
					right.position = Vector2i(3000, 900)
					var a := right.line_anchor()
					left.place_beside(right.position, right.size, a.x, a.y)
					right._place_bar()
					left._place_bar()
					cases += 1
					var er := _edges(right, right._usage_bar)
					var el := _edges(left, left._usage_bar)
					var why := ""
					if not er.is_equal_approx(el):
						why = "血條 %s ≠ %s" % [er, el]
					elif not is_equal_approx(er.y - er.x, CoopHen.BAR_H * right.content_scale_factor):
						why = "血條高 %.2f" % (er.y - er.x)
					elif right.size.y != left.size.y or right.spot().y != left.spot().y:
						why = "視窗 %s+%s ≠ %s+%s" % [right.spot(), right.size, left.spot(), left.size]
					elif stripes[0] and stripes[1] and not _edges(right, right._weekly_bar).is_equal_approx(_edges(left, left._weekly_bar)):
						why = "細條 %s ≠ %s" % [_edges(right, right._weekly_bar), _edges(left, left._weekly_bar)]
					elif stripes[0] != right._weekly_bar.visible or stripes[1] != left._weekly_bar.visible:
						why = "細條該出沒出"
					if why != "":
						bad.append("ui=%.2f z=%.2f 細條=%s 名字=%s：%s" % [ui, z, stripes, titles, why])
	_check(seen_uneven, "（前提）有一隻有細條、一隻沒有的組合")
	_check(bad.is_empty(), "%d 種組合：血條上下緣、高度、Weekly 細條都對齊（螢幕 px）%s" % [cases, "" if bad.is_empty() else "；壞的：\n      " + "\n      ".join(bad.slice(0, 8))])
	right.queue_free()
	left.queue_free()
	await process_frame


# ---------------------------------------------------------------- [7]

func _test_align_main() -> void:
	print("[7] 真的 Main ＋兩隻：誰多了細條，整排一起變高，血條離視窗底一樣遠")
	var env := {}
	var home := _tmp.path_join("home")
	DirAccess.make_dir_recursive_absolute(home)
	for k in ["HOME", "USERPROFILE", "CLAUDE_CONFIG_DIR", "CODEX_HOME", "GROK_HOME", "ANTIGRAVITY_HOME"]:
		env[k] = OS.get_environment(k)
	OS.set_environment("HOME", home)
	OS.set_environment("USERPROFILE", home)
	OS.set_environment("CLAUDE_CONFIG_DIR", home.path_join(".claude"))
	OS.set_environment("CODEX_HOME", home.path_join(".codex"))
	OS.set_environment("GROK_HOME", home.path_join(".grok"))
	OS.set_environment("ANTIGRAVITY_HOME", home.path_join(".gemini/antigravity"))
	AppConfig._data_arg = _tmp.path_join("data")
	DirAccess.make_dir_recursive_absolute(AppConfig._data_arg)
	for d in ["ag/brain", "grok"]:
		DirAccess.make_dir_recursive_absolute(_tmp.path_join(d))
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	main.auto_order = false
	get_root().add_child(main)
	await create_timer(0.3).timeout
	if main.engine != null:
		main.engine.stop()
	current_scene = main   # Main 只在自己是 current_scene 時開其他的雞
	main.cfg.demo_accounts = true   # 就照 _accounts 這幾隻（不看這台電腦裝了哪幾家）
	main._accounts = [
		{"id": "antigravity|al", "service": "antigravity", "dir": _tmp.path_join("ag"), "letter": "A", "order": 0, "label": "Antigravity"},
		{"id": "grok|al", "service": "grok", "dir": _tmp.path_join("grok"), "letter": "A", "order": 0, "label": "Grok Build"}]
	main._sync_coops()
	_check(main._coops.size() == 2, "兩隻 CoopHen（%d）" % main._coops.size())
	if main._coops.size() == 2:
		var ag: CoopHen = main._coops[0]
		var gk: CoopHen = main._coops[1]
		var t0 := Time.get_ticks_msec()
		while not (ag._drawn and gk._drawn and not main._parked) and Time.get_ticks_msec() - t0 < 6000:
			await process_frame
		var short := {"pct": 5.0, "resets_at": 0.0, "minutes": 300}
		var one := int(UsageBar.STRIPE_H) + CoopHen.BAR_STRIPE_SEP
		# 沒有人有細條
		main.cfg.weekly = {SessionUsage.WEEKLY_ALL: false, SessionUsage.WEEKLY_FABLE: false}
		main._apply_weekly_boxes()
		main._on_session_usage(27.0, 0.0)
		ag._on_limits(short, {}, false)
		gk._on_limits({"pct": 58.0, "resets_at": 0.0, "minutes": 300}, {}, false)
		for i in 3:
			await process_frame
		var base: int = main._bar_strip()
		_check(_main_level(main, "都沒有細條") and main._line_strip() == base, "都沒有細條：整排留 %d" % base)
		# David 的畫面：Antigravity 讀到 %＋Weekly（字的寬度沒變 = 以前不會重排，那隻就高 8 px）
		var w0 := ag.bar_extents()
		ag._on_limits(short, WK, false)
		_check(ag._usage_bar._label().begins_with("Antigravity: ") and ag.bar_extents() == w0, "（前提）「%s」＋Weekly 細條、底欄寬度沒變" % ag._usage_bar._label())
		for i in 3:
			await process_frame
		_check(main._line_strip() == base + one and _main_level(main, "只有 Antigravity 有細條"), "只有 Antigravity 有細條：整排留 %d，主視窗、Grok 下面空一條" % main._line_strip())
		# 主視窗也有 Weekly：一樣高，不用再長
		main.cfg.weekly[SessionUsage.WEEKLY_ALL] = true
		main._apply_weekly_boxes()
		for i in 3:
			await process_frame
		_check(main._line_strip() == base + one and _main_level(main, "主視窗＋Antigravity 有細條"), "主視窗也有 Weekly：還是 %d" % main._line_strip())
		_check(is_equal_approx(main._weekly[SessionUsage.WEEKLY_ALL].box.get_global_rect().position.y - main._usage_bar.get_global_rect().position.y,
			ag._weekly_bar.get_global_rect().position.y - ag._usage_bar.get_global_rect().position.y), "Weekly 細條在血條下面一樣遠")
		# 主視窗 Weekly＋Fable 兩條、Antigravity 收掉
		main.cfg.weekly[SessionUsage.WEEKLY_FABLE] = true
		main._apply_weekly_boxes()
		ag._on_limits(short, {}, false)
		for i in 3:
			await process_frame
		_check(main._line_strip() == base + one * 2 and _main_level(main, "主視窗兩條、別隻沒有"), "主視窗兩條、別隻沒有：整排留 %d" % main._line_strip())
		# 全部收掉：縮回去
		main.cfg.weekly = {SessionUsage.WEEKLY_ALL: false, SessionUsage.WEEKLY_FABLE: false}
		main._apply_weekly_boxes()
		for i in 3:
			await process_frame
		_check(main._line_strip() == base and _main_level(main, "全部收掉"), "全部收掉：縮回 %d" % base)
		# 有細條的那隻收掉了（設定頁關掉那家）：主視窗自己縮回去
		gk._on_limits({"pct": 58.0, "resets_at": 0.0, "minutes": 300}, WK, false)
		for i in 3:
			await process_frame
		_check(main._strip_applied == base + one, "（前提）Grok 有細條：%d" % main._strip_applied)
		main._accounts = []
		main._sync_coops()
		for i in 3:
			await process_frame
		_check(main._coops.is_empty() and main._strip_applied == base, "那隻收掉：主視窗縮回 %d（%d）" % [base, main._strip_applied])
	main.queue_free()
	await process_frame
	for k in env:
		if String(env[k]) == "":
			OS.unset_environment(k)
		else:
			OS.set_environment(k, env[k])


## 主視窗跟每隻 CoopHen：留一樣高的底欄、視窗一樣高、上緣對齊、血條離視窗底一樣遠、一樣高（介面座標；headless 沒有真的主視窗，
## 主視窗的螢幕 px 由 tests/coop_compact_shot.gd 開視窗量）。
func _main_level(main: Node, tag: String) -> bool:
	var strip: int = main._line_strip()
	var mbar: Rect2 = main._usage_bar.get_global_rect()
	var from_bottom: float = main._win_size().y - mbar.position.y
	var ok: bool = main._strip_applied == strip and is_equal_approx(from_bottom, strip - main.BAR_MARGIN) and is_equal_approx(mbar.size.y, main.BAR_H)
	var why := "" if ok else "主視窗 strip %d/%d、血條離底 %.2f、高 %.2f" % [main._strip_applied, strip, from_bottom, mbar.size.y]
	var top := -1
	for c: CoopHen in main._coops:
		var r := c._usage_bar.get_global_rect()
		var cb := float(c.size.y) / c.content_scale_factor - r.position.y
		if c.strip_h() != strip or not is_equal_approx(cb, from_bottom) or not is_equal_approx(r.size.y, mbar.size.y) or c.size.y != main._coops[0].size.y:
			ok = false
			why += "；%s strip %d、血條離底 %.2f、高 %.2f、視窗高 %d" % [c.account.label, c.strip_h(), cb, r.size.y, c.size.y]
		if top >= 0 and c.spot().y != top:
			ok = false
			why += "；%s 上緣 %d ≠ %d" % [c.account.label, c.spot().y, top]
		top = c.spot().y
	if not ok:
		print("       %s：%s" % [tag, why])
	return ok


func Main_BAR_STRIPE_SEP() -> float:
	return float((load("res://scripts/Main.gd") as GDScript).get_script_constant_map()["BAR_STRIPE_SEP"])
