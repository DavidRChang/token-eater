extends SceneTree
## 演出手感（juice pass 1）的 headless 測試：Juice 預設組解析、雞的變胖／消風演出狀態機、戴配件、底欄血條。
##   godot --headless --path godot --fixed-fps 60 -s res://tests/test_juice.gd
## --fixed-fps 讓補間照遊戲時間跑、不等真實時間（幾秒跑完）；超時一律以遊戲時間算。
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。

## 吃到一半按合成：空中最後一枚落地後，嘴裡那枚吞完（HenRig.swallow 最長 0.4 秒，Hen._coin_arrived）再加幾格 deferred 就要開演。
const FEAST_AFTER_LAND_SEC := 0.5
const CROWD_SEED := 7   # 一次 8 枚那段固定硬幣亂數（Juice coins 的 seed）：每次跑都是同一批遠近，不會偶爾 8 枚剛好都是遠的

var _fails := 0
var _world: Node2D
var _hen: Hen
var _cfg: AppConfig


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_presets()
	_test_beats()
	await _test_hen()
	await _test_think()
	await _test_alive()
	await _test_queue_hold()
	await _test_fx()
	await _test_rig_fx()
	await _test_evolve()
	await _test_balloon()
	await _test_transform()
	await _test_prize()
	await _test_styles()
	await _test_egg()
	await _test_feast()
	await _test_coins()
	await _test_combo()
	await _test_nibble()
	_test_bar()
	_test_weekly_bar()
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


# ---------------------------------------------------------------- Juice

func _test_presets() -> void:
	print("[1] Juice.preset / equip_changes")
	var c := AppConfig.new()
	_check(Juice.preset(null, "level_up").name == "D" and Juice.preset(null, "usage_bar").name == "B" and Juice.preset(null, "deflate").name == "D" and Juice.preset(null, "equip").name == "F", "沒設定 → David 挑的（血條 B，變胖、消風 D，換裝 F）")
	_check(Juice.preset(null, "combo").name == "B", "沒設定 → 連吃計數器 B（2026-11-10 David 挑的：里程碑換色＋叮）")
	_check(Juice.preset(null, "weekly_bar").name == "B", "沒設定 → Weekly／Fable 小血條是 David 挑的 B（自己的顏色）")
	c.juice = {"level_up": "c"}
	_check(Juice.preset(c, "level_up").name == "C", "小寫組名也認得")
	c.juice = {"level_up": "off", "deflate": "Off"}
	_check(Juice.preset(c, "level_up").get("legacy", false) and Juice.preset(c, "deflate").get("legacy", false), "off = 改版前（legacy）")
	c.juice = {"equip": "Z"}
	_check(Juice.preset(c, "equip").name == "F", "不認得的組名退回預設（F）")
	_check(Juice.named("deflate", "A").name == "A" and Juice.named("deflate", "nope").name == "D", "named()：指定組名，不認得退回預設")
	_check(Juice.outfit_diff({"hat": "a", "face": "b"}, {"hat": "c", "neck": "d", "skin": "s"}) == [
		{"slot": "hat", "from": "a", "to": "c"}, {"slot": "face", "from": "b", "to": ""},
		{"slot": "neck", "from": "", "to": "d"}, {"slot": "skin", "from": "", "to": "s"}], "outfit_diff：換、脫、戴、皮膚，照 hat→face→neck→skin")
	c.juice = {"level_up": {"preset": "A", "pop_scale": [0.9, 1.3], "sparkles": 2}}
	var p := Juice.preset(c, "level_up")
	_check(p.name == "A" and p.pop_scale == Vector2(0.9, 1.3) and int(p.sparkles) == 2, "字典覆寫：陣列轉 Vector2、數字蓋上去")
	_check(Juice.LEVEL_UP["A"].pop_scale == Vector2(0.99, 1.06), "覆寫不會改到常數表")
	_check(Juice.equip_changes({}, {"hat": "a"}) == ["hat"], "equip_changes：新戴")
	_check(Juice.equip_changes({"hat": "a"}, {"hat": "a"}).is_empty(), "equip_changes：沒變")
	_check(Juice.equip_changes({"hat": "a", "face": "b"}, {"neck": "d", "hat": "c", "face": "b"}) == ["hat", "neck"], "equip_changes：只算換掉的、照 hat→face→neck")
	_check(Juice.equip_changes({"hat": "a"}, {}).is_empty(), "equip_changes：卸下不算")


func _test_beats() -> void:
	print("[2] Hen.deflate_beats")
	_check(Hen.deflate_beats(4, 1, 1) == [1], "A：一拍直接到底")
	_check(Hen.deflate_beats(4, 1, 2) == [2, 1], "B：4→2→1")
	_check(Hen.deflate_beats(4, 1, 99) == [3, 2, 1], "C：每級一拍")
	_check(Hen.deflate_beats(4, 2, 2) == [3, 2], "B：4→3→2")
	_check(Hen.deflate_beats(2, 1, 2) == [1], "只降一級")
	_check(Hen.deflate_beats(1, 1, 2).is_empty(), "from == to：沒有拍（呼）")


# ---------------------------------------------------------------- Hen

func _make_hen() -> void:
	if _world:
		_world.queue_free()
		await process_frame
	_cfg = AppConfig.load_default()
	_cfg.juice = {"level_up": "C", "deflate": "C", "equip": "C"}   # [3]–[11] 是照 C 寫的；D 的測試自己改
	_world = Node2D.new()
	root.add_child(_world)
	_hen = Hen.new()
	var q := CoinQueue.new()
	q.name = "CoinQueue"
	_hen.add_child(q)
	_hen.position = Vector2(284, 464)
	_world.add_child(_hen)
	_hen.setup(_cfg)
	_hen.queue.eat_base_sec = 0.05   # CoinQueue 照真實時間咬，--fixed-fps 下遊戲時間跑得比較快：咬快一點
	_hen.queue.burst_drain_sec = 0.2
	_hen.set_home(Vector2(288, 464))
	var fx := JuiceFx.new()
	_world.add_child(fx)
	fx.setup(_hen.texture_for)
	_hen.fx = fx


func _dt() -> float:
	return root.get_process_delta_time()


## 等到 cond() 成立（遊戲時間 timeout 秒內，且至少等真實時間 1.5 秒：CoinQueue 照真實時間咬，--fixed-fps 下格子跑得比真實時間快很多）；
## 每格順便記下看過的狀態。
func _wait(cond: Callable, timeout: float, seen: Array = []) -> bool:
	var t := 0.0
	var real0 := Time.get_ticks_msec()
	while t < timeout or Time.get_ticks_msec() - real0 < 1500:
		if seen.is_empty() or seen[-1] != _hen.state:
			seen.append(_hen.state)
		if cond.call():
			return true
		await process_frame
		t += _dt()
	return false


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## 等遊戲時間 sec 秒（至少一格；有／沒有 --fixed-fps 60 都對齊補間與 _process 時間）。
func _wait_sec(sec: float) -> void:
	var t := 0.0
	while t < sec:
		await process_frame
		t += _dt()


## 姿勢對齊畫面上那一級：尺寸、坐點、不歪、皮膚色。
func _at_rest(tag: String) -> void:
	var lv := _hen.shown_level()
	var want := Vector2.ONE * Hen.BASE_SCALE * float(_hen._scales[lv - 1])
	_check(_hen.scale.is_equal_approx(want) and _hen.position.is_equal_approx(_hen._rest_pos()) and is_zero_approx(_hen.rotation), "%s：Lv%d 尺寸／坐點／不歪都對齊（scale %s）" % [tag, lv, _hen.scale])
	_check(_hen.self_modulate.is_equal_approx(Color.WHITE) or (_hen._glow != null and _hen._glow.is_running()), "%s：沒卡在閃白" % tag)


func _test_hen() -> void:
	print("[3] 雞：變胖")
	await _make_hen()
	_check(_hen.has_rig(), "rig 模式（rig/ 素材齊）")
	_hen.on_snapshot(1, 0.0)
	_check(_hen.state == "idle" and _hen.shown_level() == 1, "快照 Lv1")
	var seen: Array = []
	_hen.on_fatness(2, 0.3)
	_check(_hen.shown_level() == 1, "on_fatness 只記目標，畫面還沒變")
	var ok: bool = await _wait(func() -> bool: return _hen.state == "idle" and _hen.shown_level() == 2, 5.0, seen)
	_check(ok and "level_up" in seen, "演完 level_up 回 idle、畫面 Lv2（看過的狀態 %s）" % [seen])
	_at_rest("變胖")

	print("[4] 雞：連升到 Lv4（一級一級演）、金光")
	seen = []
	var levels: Array = []
	_hen.on_fatness(4, 0.85)
	ok = await _wait(func() -> bool:
		if levels.is_empty() or levels[-1] != _hen.shown_level():
			levels.append(_hen.shown_level())
		return _hen.state == "idle" and _hen.shown_level() == 4, 8.0, seen)
	_check(ok and levels == [2, 3, 4], "連升經過 %s" % [levels])
	_check(_hen._glow != null and _hen._glow.is_running(), "Lv4 金光開著")
	_at_rest("連升")

	print("[5] 雞：消風 + fatness(1) 同一格（以前會先縮回舊尺寸再跳小）")
	var last := [Vector2.ZERO]   # lambda 抓的是值：用陣列才帶得出來
	_hen.on_deflate(0)
	_hen.on_fatness(1, 0.02)
	seen = []
	ok = await _wait(func() -> bool:
		if _hen.state == "deflate":
			last[0] = _hen.scale
		return _hen.state == "idle" and _hen.shown_level() == 1, 8.0, seen)
	var want1 := Vector2.ONE * Hen.BASE_SCALE * float(_hen._scales[0])
	_check(ok and "deflate" in seen, "演完 deflate 回 idle、畫面 Lv1（%s）" % [seen])
	_check(last[0].distance_to(want1) < want1.length() * 0.05, "最後一格就在 Lv1 尺寸附近（%s vs %s），不會再一口氣跳小" % [last[0], want1])
	_at_rest("消風")

	print("[6] 雞：吃到一半升級 → 先吃完再演")
	seen = []
	_hen.queue.feed(2)
	_hen.on_fatness(2, 0.3)
	ok = await _wait(func() -> bool: return _hen.state == "idle" and _hen.shown_level() == 2, 8.0, seen)
	var i_eat := seen.find("eat")
	var i_up := seen.find("level_up")
	_check(ok and i_eat >= 0 and i_up > i_eat, "eat → level_up → idle（%s；flying %d、佇列 %d／busy %s、rig busy %s）" % [
		seen, _hen._flying, _hen.queue.size(), _hen.queue._busy, _hen._rig.busy])

	print("[7] 雞：演到一半來快照 → 不卡")
	_hen.on_fatness(3, 0.6)
	ok = await _wait(func() -> bool: return _hen.state == "level_up", 2.0)
	await _frames(3)
	_hen.on_snapshot(4, 0.9)
	_check(ok and _hen.state == "idle" and _hen.shown_level() == 4 and _hen.level == 4, "快照收掉演出、定在 Lv4")
	_at_rest("快照中斷")
	await _wait_sec(0.5)
	_check(_hen.state == "idle", "被殺掉的補間沒有把狀態拉回演出")

	print("[8] 雞：演到一半離線 → 醒來接著演")
	_hen.on_snapshot(1, 0.0)
	_hen.on_fatness(3, 0.6)
	ok = await _wait(func() -> bool: return _hen.state == "level_up", 2.0)
	await _frames(3)
	_hen.on_offline()
	_check(ok and _hen.state == "sleep", "離線 → 睡")
	await _wait_sec(0.17)
	_hen.on_online()
	ok = await _wait(func() -> bool: return _hen.state == "idle" and _hen.shown_level() == 3, 8.0)
	_check(ok, "上線後演完剩下的，畫面 Lv3")

	print("[9] 雞：啄地中消風（啄地的 done 以前會在消風中途把狀態改回 idle）")
	_hen.on_tick(1)
	_check(_hen.state == "peck", "tick → 啄地")
	_hen.on_deflate(0)
	_hen.on_fatness(1, 0.02)
	ok = await _wait(func() -> bool: return _hen.state == "deflate", 1.0)
	var t0 := 0.0
	var stayed := true
	while t0 < 0.45:
		await process_frame
		t0 += _dt()
		if _hen.state != "deflate":
			stayed = false
	_check(ok and stayed, "0.45 秒後還在 deflate")
	ok = await _wait(func() -> bool: return _hen.state == "idle" and _hen.shown_level() == 1, 8.0)
	_check(ok, "消風演完")

	print("[10] 雞：off 走改版前的樣子（也走修好的路徑）")
	_hen.cfg.juice = {"level_up": "off", "deflate": "off"}
	_hen.on_fatness(2, 0.3)
	ok = await _wait(func() -> bool: return _hen.state == "idle" and _hen.shown_level() == 2, 5.0)
	_check(ok, "off 變胖演完")
	_at_rest("off 變胖")
	_hen.on_deflate(0)
	_hen.on_fatness(1, 0.0)
	ok = await _wait(func() -> bool: return _hen.state == "idle" and _hen.shown_level() == 1, 5.0)
	_check(ok, "off 消風演完")
	_at_rest("off 消風")
	_hen.cfg.juice = {"level_up": "C", "deflate": "C", "equip": "C"}

	print("[11] 戴配件：掉到一半換級 → 落在新一級的錨點")
	var rig: HenRig = _hen._rig
	_hen.set_accessory("hat", PrizeArt.make_accessory_texture("hat", Color(0.9, 0.3, 0.3), Hen.K), {})
	_hen.play_equip([{"slot": "hat", "from": "", "to": "hat_x"}])
	await _frames(4)
	_check(rig._slot_fx.has("hat"), "掉落中（_slot_fx 有 hat）")
	rig.set_level(3)
	ok = await _wait(func() -> bool: return not rig._slot_fx.has("hat"), 3.0)
	await _frames(2)
	var hat: Node2D = rig._hat
	_check(ok and hat.position.is_equal_approx(rig._slot_rest["hat"]) and hat.scale.is_equal_approx(Vector2.ONE) and is_equal_approx(hat.modulate.a, 1.0), "帽子在 Lv3 錨點、原尺寸、不透明（%s vs %s）" % [hat.position, rig._slot_rest["hat"]])
	rig.set_level(_hen.shown_level())
	_hen.set_accessory("hat", null)
	_check(rig.hat_top_global() == INF, "拆掉帽子 → 沒有帽頂")
	_world.queue_free()
	_world = null
	await process_frame


# ---------------------------------------------------------------- HenRig 大演出：變白、試穿鬼影、變出來、化掉

func _test_rig_fx() -> void:
	print("[15] rig：變白、等變身的先藏著、變出來、化掉、身體範圍、收藏頁的試穿小預覽")
	await _make_hen()
	var rig: HenRig = _hen._rig
	_check(rig.body_box(1).position.x <= -95.0 and rig.body_box(4).size.x >= 245.0, "身體範圍量得到（Lv1 %s、Lv4 %s）" % [rig.body_box(1), rig.body_box(4)])
	_hen.set_accessory("hat", PrizeArt.make_accessory_texture("hat", Color(0.9, 0.3, 0.3), Hen.K), {})
	rig.set_white(1.0)
	_check(rig.material != null and rig._hat.material != null, "變白：rig 跟帽子都掛上著色器")
	rig.reset_show_fx()
	_check(rig.material == null and rig._hat.material == null, "收尾：著色器全拿掉（平常畫法不變）")
	rig.set_slot_await("hat", true)
	await process_frame
	_check(is_zero_approx(rig._hat.modulate.a), "按了穿上、等變身的那件先藏著（變身那刻才揭曉）")
	rig.set_level(3)
	await process_frame
	_check(is_zero_approx(rig._hat.modulate.a), "換級後還藏著")
	rig.reset_show_fx()
	await process_frame
	_check(is_equal_approx(rig._hat.modulate.a, 1.0) and rig._hat.material == null, "演出收尾：露出來、沒有著色器")
	_check(_hen.capture_leaving("hat") and rig.leaving_count() == 1, "複製一份舊帽子")
	var done := [false]
	rig.dissolve_leaving("hat", 0.3, func() -> void: done[0] = true)
	var ok: bool = await _wait(func() -> bool: return done[0], 2.0)
	await process_frame
	_check(ok and rig.leaving_count() == 0, "舊帽子化成星屑後收掉")
	var landed := [false]
	rig.materialize("hat", 0.1, 30.0, func() -> void: landed[0] = true)
	ok = await _wait(func() -> bool: return landed[0] and not rig._slot_fx.has("hat"), 3.0)
	_check(ok and is_equal_approx(rig._hat.modulate.a, 1.0) and rig._hat.material == null and rig._hat.position.is_equal_approx(rig._slot_rest["hat"]), "變出來：落定、褪回原色、拿掉著色器")
	var pv := OutfitPreview.new()
	root.add_child(pv)
	pv.show_look({"dir": _hen.rig_dir(), "level": 4, "tint": Color(1.0, 0.9, 0.6),
		"acc": {"hat": {"tex": PrizeArt.make_accessory_texture("hat", Color(0.2, 0.6, 0.9), Hen.K), "placement": {}}}})
	await process_frame
	var prig: HenRig = pv._rig
	var drawn: Rect2 = pv._holder.get_transform() * prig.content_box(4)
	var frame := Rect2(Vector2.ZERO, OutfitPreview.SIZE * OutfitPreview.SS).grow(1.0)
	_check(pv.visible and prig.level == 4 and prig._accessories.has("hat") and frame.encloses(drawn), "收藏頁小預覽：Lv4、戴著帽子、整隻（含帽子）在框裡（%s）" % drawn)
	pv.show_look({})
	_check(not pv.visible, "收藏頁小預覽：畫不出骨架就藏起來")
	pv.queue_free()
	_world.queue_free()
	_world = null
	await process_frame


# ---------------------------------------------------------------- 大演出：進化

func _test_evolve() -> void:
	print("[16] 進化（level_up D）：一次跨好幾級就一級一級進化、純白剪影、尾巴不出框、硬幣等演完再吃")
	await _make_hen()
	_hen.cfg.juice = {"level_up": "D"}
	_hen.on_snapshot(1, 0.0)
	var bites := [0]
	_hen.queue.bite.connect(func(_i: float, _r: int) -> void: bites[0] += 1)
	var levels := {}
	var white_max := 0.0
	var tail_max := 0.0
	var bites_in_show := -1
	var prev_state := _hen.state
	var t := 0.0
	var fed := false
	var starts := [0]   # 用訊號數：一場演完、下一場同一格接著開始，逐格看狀態會漏掉
	_hen.state_changed.connect(func(st: String) -> void:
		if st == "level_up":
			starts[0] += 1)
	_hen.on_fatness(2, 0.3)
	var real0 := Time.get_ticks_msec()
	while t < 30.0 or Time.get_ticks_msec() - real0 < 6000:   # 中間吃那 3 口照真實時間咬
		await process_frame
		t += _dt()
		if t > 0.3 and _hen.level < 4:
			_hen.on_fatness(4, 0.85)   # 血條還在填：0.3 秒後又跨過 50%、80%
		if t > 1.0 and not fed:
			_hen.queue.feed(3)
			fed = true
		prev_state = _hen.state
		levels[_hen._rig.level] = true
		white_max = maxf(white_max, _hen._rig.white())
		if _hen.state == "level_up":
			tail_max = maxf(tail_max, _hen.position.x + HenRig.TAIL_CELL[_hen.shown_level() - 1] * _hen.scale.x)
		elif fed and bites_in_show < 0:
			bites_in_show = bites[0]
		if _hen.state == "idle" and _hen.shown_level() == 4 and fed:
			break
	var seen_lv: Array = levels.keys()
	seen_lv.sort()
	_check(starts[0] == 3 and seen_lv == [1, 2, 3, 4], "Lv1→Lv4 進化三次、每一級都出現（%s，進了 %d 次）" % [seen_lv, starts[0]])
	_check(white_max >= 0.99 and _hen._rig.white() == 0.0, "整隻變成純白剪影，演完褪回原色（最白 %.2f）" % white_max)
	_check(tail_max <= 402.5, "尾巴一直貼著視窗右緣（最右 %.1f）" % tail_max)
	_at_rest("進化")
	_check(bites_in_show == 0, "演出中餵的 3 口一口都沒咬（%d）" % bites_in_show)
	var r0 := Time.get_ticks_msec()
	while bites[0] < 3 and Time.get_ticks_msec() - r0 < 3000:
		await process_frame
	_check(bites[0] == 3, "演完才把 3 口吃掉（%d）" % bites[0])
	_check(_hen.fx.live_count("hen") >= 0 and not _hen.queue.held(), "佇列放開了")
	_world.queue_free()
	_world = null
	await process_frame


# ---------------------------------------------------------------- 大演出：放掉的氣球

## 跑一趟氣球（Lv4→Lv1），每格檢查外框在視窗內、位置沒有跳；remove_egg_at > 0：飛到那一刻把蛋拿走。
func _balloon_run(tag: String, lifted: bool, remove_egg_at := -1.0) -> void:
	await _make_hen()
	_hen.cfg.juice = {"deflate": "D"}
	_hen.set_accessory("hat", PrizeArt.make_accessory_texture("hat", Color(0.4, 0.3, 0.9), Hen.K), {})
	_hen.on_snapshot(4, 0.9)
	if lifted:
		_hen.egg_lift = 168.0
		_hen.set_lifted(true, false)
	var c0 := _hen._body_center_world().x   # 鼓起來要以窩為中心（2026-10-17 David 第六輪）：身體中心不往左跑
	var infl := {"sum": 0.0, "n": 0, "wide": 0.0}
	var splat := {"sum": 0.0, "n": 0}   # 摔扁、彈回：Lv1 放得下，腳底留在坐點
	var sx0 := _hen.scale.x
	_hen.on_deflate(0)
	_hen.on_fatness(1, 0.02)
	var worst := 0.0
	var max_jump := 0.0
	var prev := _hen.position   # 飛的時候比身體中心（腳底那點在快轉時會繞著身體甩，不算跳）；其他時候比腳底（落地壓成餅那格身體中心會往下掉）
	var prev_c := _hen._body_center_world()
	var t := 0.0
	var started := false
	var removed := false
	var zig := {"l": 0.0, "r": 0.0, "cross": 0, "side": 0.0}   # 盪下來那段（頂點之後、落地之前）身體中心在落點左右多遠、穿過落點幾次
	while t < 12.0:
		await process_frame
		t += _dt()
		if _hen.state == "deflate":
			started = true
			var inflating: bool = not _hen._bal.has("pos")   # 還在鼓（起飛時才記起點）
			if inflating:
				infl.sum += _hen._body_center_world().x - c0
				infl.n += 1
				infl.wide = maxf(infl.wide, _hen.scale.x / sx0)
			elif _hen._bal.has("drop") and not _hen._pos_owned:
				splat.sum += _hen.position.x - _hen._rest_pos().x
				splat.n += 1
			var b := _hen.visual_box_world()
			var right := b.end.x
			if not _hen._pos_owned:
				# 窩裡（尾巴錨點）：右邊最外面是尾巴尖，不是轉過的外框角（那個角是空的）
				var lv := _hen.shown_level()
				var tail := _hen.position + (Vector2(HenRig.TAIL_CELL[lv - 1], _hen._rig.body_box(lv).position.y * 0.38) * _hen.scale).rotated(_hen.rotation)
				right = tail.x
			if inflating:
				right = 0.0   # 鼓起來時 Lv3/4 的尾巴照 David 挑的 Wide 超出視窗右緣（第七輪），右邊不算
			worst = maxf(worst, maxf(maxf(-b.position.x, right - 402.5), maxf(-b.position.y, b.end.y - 501.0)))
			if _hen._pos_owned:
				max_jump = maxf(max_jump, _hen._body_center_world().distance_to(prev_c))
				if _hen._bal.has("flop") and _hen._bal.flop.has("hang"):
					var off := _hen._body_center_world().x - _hen._balloon_land().x
					if zig.get("first", INF) == INF:
						zig.first = off   # 頂點：在窩的正上方
					zig.l = minf(zig.l, off)
					zig.r = maxf(zig.r, off)
					var sd := signf(off) if absf(off) > 3.0 else 0.0
					if sd != 0.0 and zig.side != 0.0 and sd != zig.side:
						zig.cross += 1
					if sd != 0.0:
						zig.side = sd
			else:
				max_jump = maxf(max_jump, _hen.position.distance_to(prev))
			if remove_egg_at > 0.0 and not removed and t > remove_egg_at:
				_hen.set_lifted(false)
				removed = true
		prev = _hen.position
		prev_c = _hen._body_center_world()
		if started and _hen.state == "idle":
			break
	_check(started and _hen.state == "idle" and _hen.shown_level() == 1, "%s：演完回 idle、Lv1" % tag)
	_check(worst <= 0.5, "%s：每一格外框都在視窗內（最多超出 %.1f px）" % [tag, worst])
	_check(max_jump < 40.0, "%s：沒有一格跳超過 40 px（飛的時候看身體中心；最大 %.1f）" % [tag, max_jump])
	_check(absf(float(zig.get("first", INF))) < 3.0, "%s：往上噴到窩的正上方（偏 %.1f px）" % [tag, float(zig.get("first", INF))])
	_check(splat.n > 10 and absf(splat.sum / splat.n) < 1.0, "%s：摔扁、彈回也在窩的正中間（平均偏 %.1f px）" % [tag, splat.sum / maxf(splat.n, 1)])
	_check(infl.wide > 1.2, "%s：鼓起來是 Wide，寬也長（最寬 ×%.2f）" % [tag, infl.wide])
	_check(infl.n > 10 and absf(infl.sum / infl.n) < 6.0, "%s：以窩為中心鼓起來（身體中心平均偏 %.1f px）" % [tag, infl.sum / maxf(infl.n, 1)])
	_check(zig.l < -10.0 and zig.r > 10.0 and zig.cross >= 2, "%s：落地前左右盪（衝過窩再拉回來）：窩左 %.0f、右 %.0f px，穿過 %d 次" % [tag, -zig.l, zig.r, zig.cross])
	_check(is_zero_approx(_hen.rotation) and _hen.scale.x > 0.0 and not _hen._pos_owned, "%s：站正、沒鏡射、位置還給錨點" % tag)
	_at_rest(tag)
	await process_frame
	_check(_hen.fx.live_count("hen") == 0 and not _hen.queue.held(), "%s：特效收乾淨、佇列放開" % tag)
	_world.queue_free()
	_world = null
	await process_frame


func _test_balloon() -> void:
	print("[17] 放掉的氣球（deflate D）")
	await _balloon_run("在窩裡", false)
	await _balloon_run("坐在蛋上", true)
	await _balloon_run("飛到一半蛋被拿走", true, 2.5)


# ---------------------------------------------------------------- 大演出：變身

func _test_transform() -> void:
	print("[18] 變身（equip D）：脫掉的化掉、穿上的變出來、轉圈時 hit_rect 不會變負的、吃到一半按穿上")
	await _make_hen()
	_hen.cfg.juice = {"equip": "D"}
	var rig: HenRig = _hen._rig
	var tex_face := PrizeArt.make_accessory_texture("face", Color(0.2, 0.2, 0.2), Hen.K)
	var tex_hat := PrizeArt.make_accessory_texture("hat", Color(0.9, 0.3, 0.6), Hen.K)
	_hen.set_accessory("face", tex_face, {})
	await _frames(2)
	_check(_hen.will_transform(), "D、醒著、看得到：會演變身")
	_check(_hen.capture_leaving("face"), "換之前把墨鏡複製一份")
	_hen.set_accessory("hat", tex_hat, {})
	_hen.set_accessory("face", null)
	var r := _hen.play_equip([{"slot": "hat", "from": "", "to": "hat_x"}, {"slot": "face", "from": "face_x", "to": ""}])
	_check(r == "transform" and _hen.transform_busy(), "play_equip → 排一場變身")
	var seen: Array = []
	var neg := [false]
	var mirrored := [false]
	var ok: bool = await _wait(func() -> bool:
		if _hen.hit_rect().size.x < 0.0 or _hen.hit_rect().size.y < 0.0:
			neg[0] = true
		if _hen.scale.x < 0.0:
			mirrored[0] = true
		return _hen.state == "idle" and not _hen.transform_busy() and "transform" in seen, 12.0, seen)
	_check(ok, "演完回 idle（%s）" % [seen])
	_check(mirrored[0] and not neg[0], "轉圈時有鏡射過、hit_rect 一直是正的")
	_check(is_equal_approx(rig._hat.modulate.a, 1.0) and rig._hat.material == null and rig.material == null, "帽子變出來：不透明、著色器拿掉")
	_check(rig.leaving_count() == 0, "墨鏡化完收掉")
	_check(_hen.scale.x > 0.0, "收尾面向左")
	_at_rest("變身")
	print("    吃到一半按「穿上」")
	_hen.queue.eat_base_sec = 0.3
	_hen.queue.feed(3)
	await _frames(3)
	_check(_hen.state == "eat", "在吃")
	var bites := [0]
	_hen.queue.bite.connect(func(_i: float, _r: int) -> void: bites[0] += 1)
	_hen.set_accessory("hat", PrizeArt.make_accessory_texture("hat", Color(0.3, 0.8, 0.4), Hen.K), {})
	_hen.play_equip([{"slot": "hat", "from": "hat_x", "to": "hat_y"}])
	# 同下面合成那段：硬幣飛行時間是亂數（彈兩次的可到 1.7 秒），看「空中那幾枚一落地就變身、不等佇列吃完」，不用固定 1 秒（2026-12-06）
	var t0 := 0.0
	var landed := -1.0
	while _hen.state != "transform" and t0 < 3.0:
		await process_frame
		t0 += _dt()
		if landed < 0.0 and _hen._flying == 0:
			landed = t0
	var left: int = _hen.queue.size()
	_check(_hen.state == "transform" and landed >= 0.0 and t0 - landed <= FEAST_AFTER_LAND_SEC and left > 0,
		"飛到一半的硬幣落地就開始變身（%.2f 秒落地、%.2f 秒變身，佇列還剩 %d 枚沒吃）" % [landed, t0, left])
	var during: int = bites[0]
	ok = await _wait(func() -> bool: return _hen.state != "transform", 12.0)
	_check(ok and during == bites[0], "變身中一口都沒咬")
	var r0 := Time.get_ticks_msec()
	while _hen.queue.size() > 0 and Time.get_ticks_msec() - r0 < 4000:
		await process_frame
	_check(_hen.queue.size() == 0 and not _hen.queue.held(), "變身完把剩下的吃掉、佇列放開")
	_world.queue_free()
	_world = null
	await process_frame


# ---------------------------------------------------------------- 合成：吞下去再生出來（craft A，2026-10-18/19 David）

func _test_feast() -> void:
	print("[30] 合成 A：張嘴接十件、吞完演元氣彈、生一顆合成蛋（只生一次）、收尾對齊；吃到一半按合成；演到一半、還沒開演就離線都照樣生")
	await _make_hen()
	var p := Juice.preset(null, "craft")
	_check(p.name == "A" and String(p.style) == "feast" and Juice.preset(null, "craft").has("legendary"), "沒設定 → craft A（吞下去再生出來），每個成品稀有度一組")
	_check(_hen.can_feast() and not _hen.feast_busy(), "醒著、看得到：可以演")
	var ready := [0]
	var laid: Array = []
	_hen.request_feast(p, "legendary", Color("#c060ff"), func() -> void: ready[0] += 1, func(at: Vector2) -> void: laid.append(at))
	_check(_hen.feast_busy() and not _hen.can_feast(), "排進去了：feast_busy（收藏頁鎖著）、不能再排一場")
	var ok: bool = await _wait(func() -> bool: return _hen.state == "craft" and ready[0] == 1, 2.0)
	_check(ok, "開演、叫一次 ready（材料起飛）")
	await _frames(6)
	_check(_hen._rig._beak_open, "張著嘴等")
	for i in 10:
		_hen.feast_gulp(i, 10)
		await _frames(4)
	_check(_hen._feast.get("magic", false), "第十件吞下去 → 魔法")
	_hen.feast_gulp(10, 10)   # 多來一件（不該有）：不理
	var seen: Array = []
	var white := [0.0]
	var widest := [0.0]
	var kinds := {}
	ok = await _wait(func() -> bool:
		white[0] = maxf(white[0], _hen._rig.white())
		widest[0] = maxf(widest[0], _hen.scale.x / (Hen.BASE_SCALE * float(_hen._scales[_hen.shown_level() - 1])))
		for n in _hen.fx.get_children():
			if n is FxShape:
				kinds[n.kind] = true
		return laid.size() == 1, 6.0, seen)
	_check(ok, "生蛋了（%s）" % [seen])
	_check(kinds.has("lightning") and not kinds.has("converge"), "傳說：身上冒電（超級賽亞人 2）、沒有往身上螺旋收的星星（%s）" % [kinds.keys()])
	_check(kinds.has("gather") and kinds.has("core") and not kinds.has("magic_circle") and not kinds.has("strike"),
		"元氣彈：光球吸進肚子、肚子裡一團光；沒有魔法陣（跟換裝太像）；傳說沒有天雷")
	_check(white[0] > 0.2, "魔法那段越來越白（最白 %.2f）" % white[0])
	_check(widest[0] > 1.08, "吞完鼓起來、抖、往前嘔的時候最寬（%.2f 倍）" % widest[0])
	if ok:
		_check(laid[0].distance_to(_hen.position) < 30.0, "蛋從她腳底下生出來（%s，她在 %s）" % [laid[0], _hen.position])
	ok = await _wait(func() -> bool: return _hen.state == "idle" and not _hen.feast_busy(), 4.0)
	_check(ok and laid.size() == 1 and ready[0] == 1, "演完回 idle、只生一次")
	_check(not _hen._rig._beak_open and is_zero_approx(_hen._rig.white()), "嘴閉上、不白了")
	_at_rest("合成")
	_check(not _hen.queue.held(), "佇列放開")

	print("    神話：天雷（像雷神索爾集雷）")
	laid.clear()
	_hen.request_feast(p, "mythic", Color("#ffb000"), func() -> void: pass, func(at: Vector2) -> void: laid.append(at))
	ok = await _wait(func() -> bool: return _hen.state == "craft", 2.0)
	for i in 10:
		_hen.feast_gulp(i, 10)
		await _frames(2)
	var strikes := [0]
	var bolts_n := [0]
	ok = await _wait(func() -> bool:
		for n in _hen.fx.get_children():
			if n is FxShape and n.kind == "strike" and not n.has_meta("seen"):
				n.set_meta("seen", true)
				strikes[0] += 1
			elif n is FxShape and n.kind == "lightning":
				bolts_n[0] = maxi(bolts_n[0], int(n.p.n))
		return laid.size() == 1, 10.0)
	var my: Dictionary = p.mythic
	_check(ok and strikes[0] == int(my.strikes) and bolts_n[0] > int(p.legendary.lightning),
		"神話：天上劈下 %d 道雷（要 %d）、身上的電比傳說多（%d 道）" % [strikes[0], int(my.strikes), bolts_n[0]])
	ok = await _wait(func() -> bool: return _hen.state == "idle" and not _hen.feast_busy(), 6.0)
	_check(ok, "神話演完回 idle")
	_at_rest("神話合成")

	print("    吃到一半按合成")
	_hen.queue.eat_base_sec = 0.3
	_hen.queue.feed(3)
	await _frames(3)
	_check(_hen.state == "eat", "在吃")
	var bites := [0]
	_hen.queue.bite.connect(func(_i: float, _r: int) -> void: bites[0] += 1)
	laid.clear()
	_hen.request_feast(p, "rare", Color("#4aa3ff"), func() -> void: pass, func(at: Vector2) -> void: laid.append(at))
	# 好幾枚一起來的硬幣（Juice coins A）每枚飛 0.3–0.9 秒、彈兩次的又高又慢（0.8–1.7 秒），亂數沒固定：
	# 不能用固定的「1 秒內」，要看的是「空中那幾枚一落地就開演、不等佇列裡剩下的吃完」（2026-12-06 修 --fixed-fps 60 的偶發 FAIL）。
	var t0 := 0.0
	var landed := -1.0   # 空中那幾枚全部落地（_flying 0）的時刻
	while _hen.state != "craft" and t0 < 3.0:
		await process_frame
		t0 += _dt()
		if landed < 0.0 and _hen._flying == 0:
			landed = t0
	var left: int = _hen.queue.size()
	_check(_hen.state == "craft" and landed >= 0.0 and t0 - landed <= FEAST_AFTER_LAND_SEC and left > 0,
		"飛到一半的硬幣落地就開演（%.2f 秒落地、%.2f 秒開演，佇列還剩 %d 枚沒吃）" % [landed, t0, left])
	var during: int = bites[0]
	for i in 10:
		_hen.feast_gulp(i, 10)
		await _frames(2)
	var rare_bolts := [false]
	ok = await _wait(func() -> bool:
		for n in _hen.fx.get_children():
			rare_bolts[0] = rare_bolts[0] or (n is FxShape and n.kind == "lightning")
		return _hen.state != "craft", 8.0)
	_check(ok and during == bites[0] and laid.size() == 1, "合成中一口都沒咬、生一次")
	_check(not rare_bolts[0], "稀有：不冒電")
	var r0 := Time.get_ticks_msec()
	while _hen.queue.size() > 0 and Time.get_ticks_msec() - r0 < 4000:
		await process_frame
	_check(_hen.queue.size() == 0 and not _hen.queue.held(), "演完把剩下的吃掉、佇列放開")

	print("    演到一半被打斷（離線）")
	laid.clear()
	_hen.request_feast(p, "mythic", Color("#ffb000"), func() -> void: pass, func(at: Vector2) -> void: laid.append(at))
	ok = await _wait(func() -> bool: return _hen.state == "craft", 2.0)
	for i in 4:
		_hen.feast_gulp(i, 10)
	_hen.on_offline()
	_check(ok and laid.size() == 1 and _hen.state == "sleep" and not _hen.feast_busy(), "離線：蛋照樣生出來一次、雞去睡")
	_hen.on_online()
	await _frames(3)
	_check(not _hen.queue.held(), "醒來佇列放開")

	print("    還沒開演就離線")
	laid.clear()
	_hen.queue.feed(2)
	await _frames(3)
	_hen.request_feast(p, "rare", Color("#4aa3ff"), func() -> void: pass, func(at: Vector2) -> void: laid.append(at))
	var pending := _hen.state != "craft"
	_hen.on_offline()
	_check(pending and laid.size() == 1 and not _hen.feast_busy(), "在吃的時候排進去、馬上離線：不等她醒，蛋直接生出來")
	_hen.on_online()

	print("    窩裡有合成蛋：平常的蛋時間到了先不生，合成蛋開掉才生")
	await _wait(func() -> bool: return _hen.state == "idle", 3.0)
	_hen.nest_busy = true
	var laid_eggs := [0]
	_hen.egg_laid.connect(func() -> void: laid_eggs[0] += 1)
	_hen.on_egg()
	ok = await _wait(func() -> bool: return _hen.state == "nest_lay", 1.0)
	_check(not ok and laid_eggs[0] == 0, "nest_busy：不生")
	_hen.nest_freed()
	ok = await _wait(func() -> bool: return laid_eggs[0] == 1, 4.0)
	_check(ok, "nest_freed：接著生平常的蛋")
	_world.queue_free()
	_world = null
	await process_frame


# ---------------------------------------------------------------- 變身的另外三種（E 煙霧、F 光柱、G 布幕）

func _test_styles() -> void:
	print("[20] 變身 E／F／G：換帽子＋戴墨鏡，演完雞看得到、配件都在、舊的收乾淨、佇列放開")
	for v in ["E", "F", "G"]:
		await _make_hen()
		_hen.cfg.juice = {"equip": v}
		var rig: HenRig = _hen._rig
		_hen.set_accessory("hat", PrizeArt.make_accessory_texture("hat", Color(0.9, 0.3, 0.6), Hen.K), {})
		await _frames(2)
		_check(_hen.will_transform(), "%s：會演變身" % v)
		_hen.capture_leaving("hat")
		_hen.set_accessory("hat", PrizeArt.make_accessory_texture("hat", Color(0.3, 0.3, 0.9), Hen.K), {})
		_hen.set_accessory("face", PrizeArt.make_accessory_texture("face", Color(0.1, 0.1, 0.1), Hen.K), {})
		_hen.play_equip([{"slot": "hat", "from": "hat_a", "to": "hat_b"}, {"slot": "face", "from": "", "to": "face_b"}])
		var seen: Array = []
		var hidden := [false]
		var ok: bool = await _wait(func() -> bool:
			hidden[0] = hidden[0] or not rig.visible
			return _hen.state == "idle" and not _hen.transform_busy() and "transform" in seen, 12.0, seen)
		_check(ok, "%s：演完回 idle（%s）" % [v, seen])
		_at_rest(v)   # 剛演完（還沒開始呼吸）
		if v != "F":
			_check(hidden[0], "%s：換裝那段雞藏在雲／布幕後面" % v)
		await _wait_sec(1.4)
		var flung := 0
		for n in _world.get_children():
			if n is Node2D and n.z_index == 6:
				flung += 1
		_check(rig.visible and is_equal_approx(rig._hat.modulate.a, 1.0) and is_equal_approx(rig._face.modulate.a, 1.0) and rig.leaving_count() == 0 and flung == 0,
			"%s：雞看得到、帽子墨鏡都在、舊帽子收掉（甩出去的剩 %d）" % [v, flung])
		_check(not _hen.queue.held() and _hen.fx.live_count("hen") == 0, "%s：佇列放開、特效收乾淨" % v)
	_world.queue_free()
	_world = null
	await process_frame


# ---------------------------------------------------------------- 金蛋（egg）

## 放一顆蛋（跟 Main._spawn_egg 一樣：窩 (284, 480) 凹洞上、雞的窩座 (288, 464)、雞屁股坐在蛋尖上），回傳 [蛋, 原本的 scale]。
func _egg_run(preset: Dictionary) -> Array:
	var e: Egg = load("res://scenes/Egg.tscn").instantiate()
	e.texture = _hen.texture_for("egg_gold_2.png")
	e.position = Vector2(284.0, 458.0)
	e.scale = Vector2.ONE * 3.0 / Hen.K
	_world.add_child(e)
	e.setup_juice(preset, _hen.fx)
	_hen.egg_lift = 168.0
	return [e, e.scale]


## 雞的頭（頸關節）低下去幾度（正 = 喙往下）。
func _neck_deg() -> float:
	return rad_to_deg(_hen._rig._neck.rotation)


func _test_egg() -> void:
	print("[21] 金蛋（egg D）：彈出來、自己搖、滑鼠移上去雞嚇一跳跟著晃、破殼敲三下再炸開；off 照舊")
	await _make_hen()
	var d := Juice.preset(null, "egg")
	_check(d.name == "D" and d.style == "juicy", "預設是 D")
	var r := _egg_run(d)
	var e: Egg = r[0]
	var base: Vector2 = r[1]
	var jolts := [0]
	_hen.set_lifted(true, false)
	var rest_y := _hen._rest_pos().y
	var hen_top := [rest_y]
	e.jolted.connect(func(_s: float) -> void: jolts[0] += 1)
	e.jolted.connect(_hen.egg_jolt)   # 跟 Main._spawn_egg 一樣
	e.tilted.connect(_hen.ride_egg.bind(e.position, e.p))
	e.hovered.connect(_hen.egg_hover.bind(e.p))
	await process_frame   # 清掉載入 Egg.tscn 的那格長 delta
	e.pop_in()
	var s0 := e.scale
	await _frames(2)
	_check(s0.y > base.y * 0.25 and s0.y < base.y and not e.scale.is_equal_approx(s0), "彈出來：一開始小小的（%s → %s）" % [s0, e.scale])
	await _wait_sec(0.7)
	_check(e.scale.is_equal_approx(base), "彈完回原尺寸")
	var rocked := [false]
	var t0 := 0.0
	while t0 < 2.5:
		await process_frame
		t0 += _dt()
		rocked[0] = rocked[0] or absf(e.rotation) > deg_to_rad(2.0)
		hen_top[0] = minf(hen_top[0], _hen.position.y)
	_check(rocked[0], "生出來兩秒就照敲的樣子晃一下")
	_check(jolts[0] >= 1 and hen_top[0] < rest_y - 5.0, "晃一下時坐在上面的雞被頂起來（最高 %.0f，坐點 %.0f）" % [hen_top[0], rest_y])
	await _wait_sec(0.5)
	_check(is_equal_approx(_hen.position.y, rest_y), "雞落回坐點")
	_check(is_zero_approx(_hen.rotation) and is_equal_approx(_hen.position.x, _hen._rest_pos().x), "晃完雞跟著站正、回到坐點")
	# 滑鼠移上去：蛋一直抖（2026-10-17 David 第五輪：雞也要有反應）→ 嚇一跳、低頭盯著蛋、跟著蛋晃；移開就抬頭、坐正
	var seat_x := _hen._rest_pos().x
	var tail_rest := _hen._tail_x(seat_x, 0.0)
	var hv := {"top": rest_y, "neck": 0.0, "rot": 0.0, "dx_l": 0.0, "dx_r": 0.0, "tail": tail_rest}
	e.set_hover(true)
	var th := 0.0
	while th < 1.0:
		await process_frame
		th += _dt()
		hv.top = minf(hv.top, _hen.position.y)
		hv.neck = maxf(hv.neck, _neck_deg())
		hv.rot = maxf(hv.rot, absf(rad_to_deg(_hen.rotation)))
		hv.dx_l = minf(hv.dx_l, _hen.position.x - seat_x)
		hv.dx_r = maxf(hv.dx_r, _hen.position.x - seat_x)
		hv.tail = maxf(hv.tail, _hen._tail_x(_hen.position.x, _hen.rotation))
	_check(hv.top < rest_y - 4.0, "滑鼠移上去：雞嚇一跳被頂起來（最高 %.0f，坐點 %.0f）" % [hv.top, rest_y])
	_check(hv.neck > float(d.watch_deg) * 0.8 and _neck_deg() > float(d.watch_deg) * 0.8, "低頭盯著蛋（最多 %.1f°，現在 %.1f°）" % [hv.neck, _neck_deg()])
	_check(hv.rot > 0.8 and hv.dx_l < -2.0 and hv.dx_r > 2.0, "蛋一直抖，雞跟著左右晃（歪 %.1f°、挪 %.1f～%.1f px）" % [hv.rot, hv.dx_l, hv.dx_r])
	_check(hv.tail <= maxf(tail_rest, 398.0) + 0.5, "晃的時候尾巴不比坐好時更出視窗（%.1f）" % hv.tail)
	e.set_hover(false)
	await _wait_sec(0.5)
	_check(is_zero_approx(_hen.rotation) and is_equal_approx(_hen.position.x, seat_x) and absf(_neck_deg()) < 0.5,
		"滑鼠移開：雞坐正、抬頭（歪 %.2f°、頭 %.1f°）" % [rad_to_deg(_hen.rotation), _neck_deg()])
	# Lv4：尾巴本來就貼著視窗右緣，跟著晃也不能再往外（往右的那半邊整隻往左挪回來）
	_hen.on_snapshot(4, 0.9)
	await _frames(2)
	var seat4 := _hen._rest_pos().x
	var tail4 := _hen._tail_x(seat4, 0.0)
	var lv4 := {"tail": tail4, "moved": 0.0}
	e.set_hover(true)
	var t4 := 0.0
	while t4 < 0.6:
		await process_frame
		t4 += _dt()
		lv4.tail = maxf(lv4.tail, _hen._tail_x(_hen.position.x, _hen.rotation))
		lv4.moved = maxf(lv4.moved, absf(_hen.position.x - seat4))
	e.set_hover(false)
	await _wait_sec(0.5)
	_check(lv4.tail <= maxf(tail4, 398.0) + 0.5 and lv4.moved > 1.0,
		"Lv4 跟著晃：尾巴不比坐好時更出去（最多 %.1f，坐好 %.1f），還是有晃（%.1f px）" % [lv4.tail, tail4, lv4.moved])
	_hen.on_snapshot(1, 0.1)
	await _frames(2)
	_check(is_equal_approx(_hen.position.x, seat_x) and is_zero_approx(_hen.rotation), "回 Lv1 坐正")
	var before: int = jolts[0]
	var times := {"burst": -1.0, "hatched": -1.0}
	var t := [0.0]
	e.burst.connect(func() -> void: times["burst"] = t[0])
	e.hatched.connect(func() -> void: times["hatched"] = t[0])
	e.hatch(_hen.texture_for("egg_hatch_6.png", false))
	while times["hatched"] < 0.0 and t[0] < 5.0:
		await process_frame
		t[0] += _dt()
	var knocks := 0.0
	for k in 3:
		knocks += float(d.knock_sec) + float(d.knock_gap[k])
	var want_burst := knocks + float(d.squeeze_sec)
	var want_done := want_burst + 0.3 + float(d.hold_sec)
	_check(absf(times["burst"] - want_burst) < 0.06 and absf(times["hatched"] - want_done) < 0.08,
		"敲三下 %.2f 秒後炸開（要 %.2f）、%.2f 秒演完（要 %.2f）" % [times["burst"], want_burst, times["hatched"], want_done])
	_check(e.frame == 5 and e.scale.is_equal_approx(base) and is_zero_approx(e.rotation), "最後是半個殼、原尺寸、站正")
	_check(jolts[0] - before == 3, "敲三下各晃一次，雞跟著被頂（%d）" % (jolts[0] - before))
	_check(is_zero_approx(_hen.rotation) and is_equal_approx(_hen.position.x, seat_x), "敲完雞跟著蛋站正")
	_check(e._aura.is_empty() and is_zero_approx(e._glow.core), "金蛋：沒有合成蛋那圈色光，背後的光照舊")
	e.queue_free()
	# 合成蛋（2026-10-19）：光是成品的稀有度色、貼著蛋的那圈不減，再加貼著輪廓的色光；敲殼一下比一下大，殼炸開那下收掉
	var craft := Juice.preset(null, "craft")
	var ep := d.duplicate()
	ep["glow_alpha"] = craft.egg_glow_alpha
	ep["glow_scale"] = float(craft.egg_glow_scale)
	ep["glow_core"] = float(craft.egg_glow_core)
	ep["aura"] = craft.egg_aura
	var blue := Color("#4aa3ff")
	var e3: Egg = load("res://scenes/Egg.tscn").instantiate()
	e3.texture = _hen.texture_for("egg_gold_2.png")
	e3.tint = blue
	e3.position = Vector2(284.0, 458.0)
	e3.scale = Vector2.ONE * 3.0 / Hen.K
	_world.add_child(e3)
	e3.setup_juice(ep, _hen.fx)
	await _frames(2)
	var inner: Dictionary = e3._aura.back()
	var col: Color = (inner.mat as ShaderMaterial).get_shader_parameter("aura_color")
	_check(e3._aura.size() == (craft.egg_aura as Array).size() and e3._glow.c_out == blue and col.r == blue.r and col.b == blue.b
		and e3._glow.core > 0.0, "合成蛋：%d 層稀有度色的光貼著輪廓、背後的光也是那個顏色" % e3._aura.size())
	var rest_s := (inner.node as Node2D).scale.x
	var aura := {"max": 0.0, "burst": false}
	e3.burst.connect(func() -> void: aura["burst"] = true)
	e3.hatch(_hen.texture_for("egg_hatch_6.png", false))
	var t3 := 0.0
	while not aura["burst"] and t3 < 3.0:
		aura["max"] = maxf(aura["max"], (inner.node as Node2D).scale.x)
		await process_frame
		t3 += _dt()
	_check(aura["max"] > rest_s + 0.02, "敲殼時色光一下比一下大（%.3f → %.3f）" % [rest_s, aura["max"]])
	_check(e3._aura.all(func(l: Dictionary) -> bool: return not (l.node as Node2D).visible), "殼炸開那下色光收掉")
	e3.queue_free()
	var r2 := _egg_run(Juice.named("egg", "off"))
	var e2: Egg = r2[0]
	var done := [-1.0]
	var t2 := [0.0]
	e2.hatched.connect(func() -> void: done[0] = t2[0])
	e2.hatch(_hen.texture_for("egg_hatch_6.png", false))
	while done[0] < 0.0 and t2[0] < 4.0:
		await process_frame
		t2[0] += _dt()
	_check(absf(done[0] - 1.2) < 0.06, "off：逐格破殼 %.2f 秒（改版前 1.2）" % done[0])
	_world.queue_free()
	_world = null
	await process_frame


# ---------------------------------------------------------------- 獎品揭曉（prize）

## 演一張卡（遊戲時間），記下 revealed / landed 第幾秒、卡有沒有一直在視窗內、有沒有蓋章、雞跳多高。
## click_at >= 0：第幾秒點一下（fast = 下一件來了）。
func _reveal_run(prizes: PrizeTable, item_id: String, preset: Dictionary, via := "egg", click_at := -1.0, fast := false) -> Dictionary:
	var rv := PrizeReveal.new()
	rv.fx = _hen.fx
	rv.hen = _hen
	rv.target = func() -> Vector2: return Vector2(290.0, 520.0)
	_world.add_child(rv)
	var out := {"revealed": -1.0, "landed": -1.0, "inside": true, "neg": false, "stamped": false, "hidden_at_start": false,
		"start_y": _hen.position.y, "hen_top": _hen.position.y}
	var t := [0.0]
	rv.revealed.connect(func() -> void: out["revealed"] = t[0])
	rv.landed.connect(func() -> void: out["landed"] = t[0])
	rv.start(prizes.by_id[item_id], prizes, Vector2(284.0, 442.0), via, "NEW", preset)
	var card := rv.card
	out["hidden_at_start"] = not card.visible
	var clicked := false
	while out["landed"] < 0.0 and t[0] < 12.0:
		if click_at >= 0.0 and t[0] >= click_at and not clicked:
			clicked = true
			rv.dismiss(fast)
		if is_instance_valid(card):
			var hr := card.hit_rect()
			out["neg"] = out["neg"] or hr.size.x < 0.0 or hr.size.y < 0.0
			if rv.phase() == "shown":
				out["inside"] = out["inside"] and Rect2(0.0, 0.0, 400.0, 500.0).encloses(hr)
				for l in card.find_children("*", "Label", true, false):
					out["stamped"] = out["stamped"] or l.text == "NEW"
		out["hen_top"] = minf(out["hen_top"], _hen.position.y)
		await process_frame
		t[0] += _dt()
	return out


func _test_prize() -> void:
	print("[19] 獎品揭曉（prize D）：各稀有度的時間、蓋章、點卡跳過、合成、off、母雞跳")
	await _make_hen()
	var prizes := PrizeTable.new(AppConfig.repo_root().path_join("prizes.json"))
	var pick := {}
	for id in prizes.by_id:
		var rar := String(prizes.by_id[id].get("rarity", ""))
		if not pick.has(rar):
			pick[rar] = id
	var d := Juice.preset(null, "prize")
	_check(d.name == "D" and d.style == "reveal", "預設是 D（揭曉）")
	for rar in ["common", "rare", "legendary", "mythic"]:
		var r: Dictionary = d[rar]
		var o := await _reveal_run(prizes, pick[rar], d)
		var swap := 0.5
		if r.slowmo:
			swap = 0.75 + 0.25 * 0.05 / 0.55   # 慢動作：最後 25% 才翻過側面
		var want_rev := float(r.flip_at) + float(r.flip_sec) * swap
		var want_land := float(r.flip_at) + float(r.flip_sec) + float(r.hold_sec) + float(d.fly_sec)
		_check(absf(o.revealed - want_rev) < 0.08 and absf(o.landed - want_land) < 0.12,
			"%s：%.2f 秒翻開（要 %.2f）、%.2f 秒飛到（要 %.2f）" % [rar, o.revealed, want_rev, o.landed, want_land])
		_check(o.inside and not o.neg and o.stamped, "%s：停著時整張在視窗內、蓋了 NEW" % rar)
		_check(_hen.fx.live_count("prize") == 0, "%s：飛走時特效一起收" % rar)
		if rar == "mythic":
			_check(o.hen_top < o.start_y - 10.0, "神話：母雞跳起來（最高 %.0f，原本 %.0f）" % [o.hen_top, o.start_y])
		elif rar == "common":
			_check(o.hen_top >= o.start_y - 0.5, "普通：母雞不跳")
	await _wait_sec(0.7)
	_check(is_equal_approx(_hen.position.y, _hen._rest_pos().y), "跳完落回坐點")
	var m: Dictionary = d.mythic
	var o := await _reveal_run(prizes, pick.mythic, d, "egg", 0.6)
	_check(absf(o.revealed - 0.7) < 0.06 and absf(o.landed - (0.6 + 0.2 + float(d.skip_hold) + float(d.fly_sec))) < 0.1,
		"還沒翻就點：馬上翻（%.2f 秒）、只停一下就飛（%.2f 秒）" % [o.revealed, o.landed])
	o = await _reveal_run(prizes, pick.rare, d, "egg", 1.6)
	_check(absf(o.landed - (1.6 + float(d.fly_sec))) < 0.06, "翻了再點：馬上飛走（%.2f 秒）" % o.landed)
	o = await _reveal_run(prizes, pick.mythic, d, "egg", 0.3, true)
	_check(o.revealed >= 0.0 and o.revealed <= o.landed and absf(o.landed - (0.3 + float(d.fly_sec))) < 0.06, "下一件來了：直接翻開飛走（%.2f 秒）" % o.landed)
	o = await _reveal_run(prizes, pick.legendary, d, "craft")
	var shift := float(d.craft_sec) + 0.2 - float(d.burst_sec)
	var lg: Dictionary = d.legendary
	_check(o.hidden_at_start and absf(o.revealed - (float(lg.flip_at) + shift + float(lg.flip_sec) * 0.5)) < 0.08,
		"合成：先匯聚（卡片藏著），晚 %.2f 秒翻開（%.2f 秒）" % [shift, o.revealed])
	var off := Juice.named("prize", "off")
	o = await _reveal_run(prizes, pick.rare, off)
	_check(o.revealed < 0.05 and absf(o.landed - (float(off.hold_sec) + float(off.fly_sec))) < 0.1, "off：一出來就是正面，%.1f 秒後飛走" % o.landed)
	_check(m.ray_layers == 2 and Juice.PRIZE["D"]["mythic"]["hold_sec"] == 3.5, "常數表沒被改到")
	var c := AppConfig.new()
	c.juice = {"prize": {"preset": "D", "mythic": {"hold_sec": 5.0}}}
	var q := Juice.preset(c, "prize")
	_check(float(q.mythic.hold_sec) == 5.0 and float(q.mythic.flip_at) == 1.75 and Juice.PRIZE["D"]["mythic"]["hold_sec"] == 3.5, "覆寫某一個稀有度的一個數字：其他照舊、常數表不動")
	_world.queue_free()
	_world = null
	await process_frame


# ---------------------------------------------------------------- JuiceFx geometry / zoom / live registry

func _test_fx() -> void:
	print("[14] 特效層：視窗邊緣、縮放、演出中斷一起收")
	_check(is_equal_approx(JuiceFx.edge_dist(Vector2(300, 250), Vector2.RIGHT), 100.0) and is_equal_approx(JuiceFx.edge_dist(Vector2(300, 250), Vector2.UP), 250.0), "edge_dist：右 100、上 250")
	_check(is_equal_approx(JuiceFx.edge_dist(Vector2(300, 250), Vector2(1, -1).normalized()), 100.0 * sqrt(2.0)), "edge_dist：斜的照走到邊的長度")
	_check(JuiceFx.edge_dist(Vector2(450, 250), Vector2.LEFT) == 0.0, "edge_dist：在視窗外回 0")
	var world := Node2D.new()
	root.add_child(world)
	var fx := JuiceFx.new()
	world.add_child(fx)
	var ray: FxShape = fx.rays(Vector2(288, 330), [Color.WHITE], 16, 170.0, 0.1, 1.0, 0.2)
	var inside := true
	for i in 64:
		var d := Vector2.RIGHT.rotated(TAU * i / 64)
		var tip: Vector2 = ray.position + d * ray._dir_len(d, 170.0, 14.0)
		inside = inside and Rect2(4, 4, 392, 492).has_point(tip)
	_check(inside, "光芒每個方向的長度都停在視窗內（右邊短、左上長）")
	_check(fx.live_count("hen") == 1, "光芒記在 hen 底下")
	fx.confetti(Vector2(200, 300), 10, Vector2.UP, 40.0, 1.0)
	fx.aura(Vector2(200, 300), Color.WHITE, Color.WHITE, 100.0, 0.1, 0.5, 0.1, "prize")
	fx.stop_live("hen", 0.1)
	_check(fx.live_count("hen") == 0 and fx.live_count("prize") == 1, "stop_live(hen) 只收雞的，獎品卡的留著")
	world.scale = Vector2(2, 2)
	var before := fx.get_child_count()
	fx.confetti(Vector2(200, 300), 10, Vector2.UP, 40.0, 1.0)
	var c2: CPUParticles2D = fx.get_child(fx.get_child_count() - 1)
	_check(fx.get_child_count() == before + 1 and is_equal_approx(c2.gravity.y, 760.0) and is_equal_approx(c2.damping_min, 520.0), "200%% 縮放：彩紙的重力、阻力跟著乘 2（%s）" % [c2.gravity])
	world.queue_free()
	await process_frame


# ---------------------------------------------------------------- CoinQueue hold

func _test_queue_hold() -> void:
	print("[13] 佇列 hold：演出／離線時不咬，放開才在期限內吃完")
	var q := CoinQueue.new()
	q.eat_base_sec = 0.01
	q.burst_drain_sec = 0.05
	root.add_child(q)
	var bites := [0]
	q.bite.connect(func(_i: float, _r: int) -> void: bites[0] += 1)
	q.hold("show")
	q.feed(3)
	await process_frame
	await process_frame
	_check(bites[0] == 0 and q.size() == 3 and q.held() and not q.is_empty(), "hold 住：餵 3 口一口都不咬（%d）" % bites[0])
	q.hold("sleep")
	q.release("show")
	await process_frame
	_check(bites[0] == 0 and q.held(), "還有別的原因（sleep）就繼續 hold")
	q.release("sleep")
	_check(bites[0] == 0, "放開的那一刻不咬（呼叫端常常還在演出狀態）")
	var t0 := Time.get_ticks_msec()
	while bites[0] < 3 and Time.get_ticks_msec() - t0 < 2000:
		await process_frame
	_check(bites[0] == 3 and q.size() == 0, "放開後積的 3 口都吃掉（%d）" % bites[0])
	q.queue_free()
	await _test_nap_wake_deflate()


## 2026-11-19（錄 ads/sync_short 時抓到）：最後一口之後佇列還「忙」約一個間隔；這時額度用完睡著，hold 把它凍住，
## 醒來 _to_idle 看佇列沒空就不演，消風一直等到下一餐。現在佇列在雞閒著時清空也會演積著的。
func _test_nap_wake_deflate() -> void:
	print("[13b] 吃完最後一口馬上睡著（額度用完）、睡著時重置：醒來就消風，不等下一餐")
	await _make_hen()
	_hen.on_snapshot(4, 1.0)
	_hen.queue.eat_base_sec = 0.6   # 最後一口之後佇列要再等 0.6 秒才算空
	_hen.queue.burst_drain_sec = 5.0
	_hen.queue.feed(1)
	_check(_hen.queue.size() == 0 and not _hen.queue.is_empty(), "咬了最後一口：佇列 0 枚、但還在等下一口的間隔")
	_hen.set_nap("limit", true)
	_check(_hen.state == "sleep", "睡著")
	_hen.on_deflate(0)
	_hen.on_fatness(1, 0.04)
	await _wait_sec(0.17)
	_check(_hen.state == "sleep" and _hen.shown_level() == 4, "睡著時重置：先不演（%s Lv%d）" % [_hen.state, _hen.shown_level()])
	_hen.set_nap("limit", false)
	var ok := await _wait(func() -> bool: return _hen.state == "deflate", 2.0)
	_check(ok, "醒來就消風（%s）" % _hen.state)
	ok = await _wait(func() -> bool: return _hen.state == "idle" and _hen.shown_level() == 1, 8.0)
	_check(ok, "消完停在 Lv1（%s Lv%d）" % [_hen.state, _hen.shown_level()])
	_world.queue_free()
	_world = null
	await process_frame


# ---------------------------------------------------------------- UsageBar

var _reached: Array = []


func _step(bar: UsageBar, sec: float) -> void:
	var t := 0.0
	while t < sec:
		bar._process(1.0 / 60.0)
		t += 1.0 / 60.0


func _test_bar() -> void:
	print("[12] 底欄血條")
	var bar := UsageBar.new()
	bar.cfg = AppConfig.new()   # 分界 0 / .25 / .5 / .8
	bar.size = Vector2(120, 28)
	bar.level_reached.connect(func(lv: int) -> void: _reached.append(lv))
	bar.set_text("123")
	_check(bar._label() == "123", "引擎計數：只有字")
	bar.set_pct(18.0, true)
	_check(bar._fill == 0.0, "起床：從空的開始填")
	_step(bar, 3.0)
	_check(is_equal_approx(bar._fill, 18.0) and _reached.is_empty(), "起床填到 18%%、不發訊號（%s）" % [_reached])
	bar.set_pct(30.0)
	_check(bar._ghost == 30.0 and bar._fill == 18.0 and bar._hit_t == 0.0, "被打：殘影立刻到 30、填色還沒動、開始抖")
	_step(bar, 0.2)
	_check(is_equal_approx(bar._fill, 18.0), "hold 0.3 秒內填色不動")
	_step(bar, 2.5)
	_check(is_equal_approx(bar._fill, 30.0) and _reached == [2], "填到 30%%、跨 25%% 發一次 level_reached(2)（%s）" % [_reached])
	bar.set_pct(40.0)
	_step(bar, 0.5)
	var mid := bar._fill
	bar.set_pct(60.0)
	_step(bar, 0.05)
	_check(mid > 30.0 and mid < 40.0 and bar._fill > mid, "填到一半再被打：接著填、不重新等（%.1f → %.1f）" % [mid, bar._fill])
	_step(bar, 3.0)
	_check(is_equal_approx(bar._fill, 60.0) and _reached == [2, 3], "到 60%%、跨 50%% 發 level_reached(3)（%s）" % [_reached])
	_check(bar._fill_color().is_equal_approx(UsageBar.LEVEL_COLORS[2]), "60% 是橘色")
	bar.set_pct(100.0)
	_step(bar, 4.0)
	_check(bar._fill_level == 5 and _reached == [2, 3, 4], "100%%：第 5 級（閃）、只多發 level_reached(4)（%s）" % [_reached])
	var c1 := bar._fill_color()
	_step(bar, 0.25)
	_check(not bar._fill_color().is_equal_approx(c1), "100%% 紅色在閃（%s → %s）" % [c1, bar._fill_color()])
	bar.set_pct(2.0)
	_step(bar, 4.0)
	_check(is_equal_approx(bar._fill, 2.0) and _reached == [2, 3, 4] and bar._ghost == bar._fill, "往下退到 2%：不發訊號、沒有殘影")
	_check(bar._fill_color().is_equal_approx(UsageBar.LEVEL_COLORS[0]), "退回綠色")
	bar.cfg.juice = {"usage_bar": "off"}
	bar.set_pct(55.0)
	_check(bar._fill == 55.0 and _reached == [2, 3, 4, 2, 3], "off：一讀到就到、立刻發訊號（%s）" % [_reached])
	bar.free()


## 填到停下來為止（最多 sec 秒）：回傳停下來那一步之後反光的計時（-1 = 沒停）。
func _step_until_settled(bar: UsageBar, sec: float) -> float:
	var t := 0.0
	while t < sec:
		var moving := bar._fill != bar._target
		bar._process(1.0 / 60.0)
		t += 1.0 / 60.0
		if moving and bar._fill == bar._target:
			return bar._glint_t
	return -1.0


func _test_weekly_bar() -> void:
	print("[12b] Weekly／Fable 小血條")
	var bar := UsageBar.new()
	bar.cfg = AppConfig.new()
	bar.cfg.fatness_ratios = [0.0, 0.1, 0.2, 0.3]   # 分界不看肥度設定
	bar.cfg.juice = {"weekly_bar": "A"}   # 先驗 A 的危險色（預設是 David 挑的 B，後面驗）
	bar.moment = "weekly_bar"
	bar.key = SessionUsage.WEEKLY_FABLE
	bar.title = "Fable"
	bar.tiers = UsageBar.WEEKLY_TIERS
	bar.size = Vector2(120, 24)
	bar.set_text("Fable: …")
	_check(bar._label() == "Fable: …", "讀到之前：「Fable: …」")
	bar.set_pct(40.0)
	_check(bar._fill == 0.0, "第一筆：從空的開始填")
	var g := _step_until_settled(bar, 4.0)
	_check(is_equal_approx(bar._fill, 40.0) and bar._label() == "Fable: 40%", "填到 40%%：「%s」" % bar._label())
	_check(g >= 0.0 and g < 0.05 and not bar._glint_down, "填完那刻反光開始掃（%.3f）" % g)
	_check(bar._fill_color().is_equal_approx(UsageBar.LEVEL_COLORS[1]), "A：40%% 黃色（分界固定 25／50／80）")
	bar.set_pct(41.0)
	_check(bar._ghost == 41.0 and bar._hit_t == 0.0, "+1%%：殘影、抖一下")
	g = _step_until_settled(bar, 3.0)
	_check(g >= 0.0 and g < 0.05, "填完又反光一次")
	_step(bar, 1.0)
	_check(not bar.is_processing(), "反光掃完就停（不白跑 _process）")
	bar.set_pct(55.0)
	_step(bar, 3.0)
	_check(bar._fill_color().is_equal_approx(UsageBar.LEVEL_COLORS[2]), "A：跨 50%% 變橘")
	bar.cfg.juice = {}   # 預設 = B
	bar.set_pct(60.0)
	_step(bar, 3.0)
	_check(bar._fill_color().is_equal_approx(Color("#9C6ADE")), "B：Fable 紫色（%s）" % bar._fill_color())
	bar.set_pct(70.0)
	_step(bar, 0.6)
	var cross_before := bar._cross_t
	_step(bar, 2.0)
	_check(bar._cross_t > cross_before, "B：跨級但顏色沒變：不漸變、不彈")
	bar.set_pct(85.0)
	_step(bar, 3.0)
	_check(bar._fill_color().is_equal_approx(UsageBar.LEVEL_COLORS[3]), "B：80%% 起變紅")
	bar.key = SessionUsage.WEEKLY_ALL
	bar.set_pct(30.0)
	g = _step_until_settled(bar, 4.0)
	_check(bar._fill_color().is_equal_approx(Color("#3D9BE9")) and g >= 0.0 and bar._glint_down and bar._ghost == bar._fill,
		"B：Weekly 藍色；往下退（重置）沒殘影、退完掃整條")
	bar.cfg.juice = {"weekly_bar": "off"}
	bar.set_pct(55.0)
	_check(bar._fill == 55.0 and bar._label() == "Fable: 55%", "off：改版前的字格「%s」" % bar._label())
	bar.free()


# ---------------------------------------------------------------- 想事情（think）

## 泡泡的範圍（World）：k = 1 本體；1.25 = 彈出來、啵的時候會脹到的範圍。
func _think_rect(b: FxShape, k := 1.0) -> Rect2:
	var half: Vector2 = b.p.get("size", Vector2(30.0, 21.0))
	return Rect2(b.position - half * k, half * 2.0 * k)


## 這段時間頭轉到過的最小／最大角度（度；負 = 喙往上）。
func _neck_range(sec: float) -> Vector2:
	var r := Vector2(INF, -INF)
	var t := 0.0
	while t < sec:
		await process_frame
		t += _dt()
		r = Vector2(minf(r.x, _neck_deg()), maxf(r.y, _neck_deg()))
	return r


## 等到泡泡自己收掉（噗完或縮完 free）；回傳 [收掉了沒, 有沒有噗]。泡泡會自己 free：lambda 只抓 WeakRef。
func _bubble_gone(b: FxShape, timeout: float) -> Array:
	var wb: WeakRef = weakref(b)
	var poof := [false]
	var ok: bool = await _wait(func() -> bool:
		var o: Object = wb.get_ref()
		poof[0] = poof[0] or (o != null and (o as FxShape).p.has("done_at"))
		return o == null, timeout)
	return [ok, poof[0]]


## 等她把佇列吃完、回到 idle；回傳 [吃完了沒, 吃的時候有沒有冒想事情的泡泡]（噗的小雲不算：那是泡泡在散）。
## timeout 是真實時間（秒）：CoinQueue 照真實時間咬，--fixed-fps 下遊戲時間跑得比真實時間快很多。
func _eat_all(timeout: float) -> Array:
	var bubble := false
	var ate := false
	var real0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - real0 < int(timeout * 1000.0):
		if _hen.state == "eat":
			ate = true
			bubble = bubble or _hen.think_mode() != ""
		if ate and _hen.state == "idle" and _hen.queue.is_empty() and _hen._flying == 0:
			return [true, bubble]
		await process_frame
	return [false, bubble]


func _particles() -> int:
	var n := 0
	for ch in _hen.fx.get_children():
		if ch is CPUParticles2D:
			n += 1
	return n


func _test_think() -> void:
	print("[31] 想事情（think，2026-10-19 David 挑 C 定案）：點點 → 第一則回覆燈泡、噗 → 吃；之後的回覆噗 → 吃；停下來問你「?」→ 回了燈泡 → 噗 → 吃")
	var dflt := Juice.preset(null, "think")
	_check(dflt.name == "C" and dflt.bubble and dflt.ponder, "預設 C（泡泡＋抬頭）")
	_check(not Juice.THINK.has("A") and not Juice.THINK.has("B"), "第一輪的 A、B 拿掉了")
	var ups: Array = dflt.ponder_up_deg
	_check(maxf(float(ups[0]), float(ups[1])) <= HenRig.PONDER_UP_MAX, "抬頭不超過 %.0f°（再大肉垂會裂）" % HenRig.PONDER_UP_MAX)
	await _make_hen()
	_cfg.juice["think"] = "C"
	_hen.queue.nibble_enabled = false   # 這段照一則回覆一口氣吃完來數口數；想事情慢慢啄（留尾巴、先借）見 [34]
	_hen.on_snapshot(2, 0.3)
	await _frames(2)
	var bites := [0]
	_hen.queue.bite.connect(func(_i: float, _r: int) -> void: bites[0] += 1)

	_hen.set_claude_state("busy")
	await _frames(2)
	_check(_hen.think_mode() == "dots" and _hen.fx.live_count("think") == 1, "Claude 在忙 → 冒點點泡泡")
	var b: FxShape = _hen._think_fx
	var counts: Array = []
	var tt := 0.0
	while tt < 2.6:
		await process_frame
		tt += _dt()
		var n := b.think_dot_count()
		if counts.is_empty() or counts[-1] != n:
			counts.append(n)
	_check(counts.slice(0, 5) == [3, 4, 5, 6, 3], "點點一顆一顆變多 3 → 6 再回到 3（%s）" % [counts])
	_check(b._th_vis > 0.9 and b.position.x < _hen._think_head.x and b.position.y < _hen._think_head.y,
		"泡泡看得到、在頭的左上（%s，頭頂前緣 %s）" % [b.position, _hen._think_head])
	_hen.fx.stop_live("hen")
	await _wait_sec(0.35)
	_check(is_instance_valid(b) and b.fade_from < 0.0, "收 hen 的特效（演出收尾）不會收到泡泡")
	var nr: Vector2 = await _neck_range(10.0)
	_check(nr.x < -2.5 and nr.x >= -HenRig.PONDER_UP_MAX - 0.01 and nr.y <= HenRig.PONDER_NOD_MAX,
		"想事情的時候抬頭想了一下，不超過 5°（%.1f° ～ %.1f°）" % [nr.x, nr.y])

	var parts := _particles()
	_hen.think_reply(1)   # 跟遊戲一樣：tick 先到、count 後到
	_hen.queue.feed(3)
	_check(_hen.think_mode() == "bulb" and _hen.queue.held(), "這一趟第一則回覆 → 燈泡、硬幣先等")
	await _wait_sec(0.35)
	_check(bites[0] == 0 and b.p.get("mode") == "bulb" and b._th_bulb > 0.9, "燈泡亮著的時候一口都不咬")
	var g: Array = await _bubble_gone(b, 3.0)
	_check(g[0] and g[1] and _particles() == parts, "燈泡亮完 →「噗」散掉（不冒星星）")
	var e: Array = await _eat_all(6.0)
	_check(e[0] and bites[0] == 3 and not e[1], "噗完才吃、三口都吃到；吃的時候不冒泡泡")
	var ok: bool = await _wait(func() -> bool: return _hen.think_mode() == "dots", 3.0)
	_check(ok, "吃完 Claude 還在忙 → 點點泡泡又冒出來")

	var b2: FxShape = _hen._think_fx
	await _wait_sec(0.5)
	_hen.think_reply(1)
	_hen.queue.feed(2)
	_check(_hen.think_mode() == "land" and _hen.queue.held(), "之後的回覆 → 點點停一下、硬幣先等")
	await _wait_sec(0.2)
	_check(b2._th_bulb < 0.01 and b2._th_dots > 0.9 and bites[0] == 3, "不是第一則：不換燈泡、還沒咬")
	g = await _bubble_gone(b2, 3.0)
	e = await _eat_all(6.0)
	_check(g[1] and e[0] and bites[0] == 5 and not e[1], "直接噗 → 吃（兩口）")

	ok = await _wait(func() -> bool: return _hen.think_mode() == "dots", 3.0)
	var b3: FxShape = _hen._think_fx
	await _wait_sec(0.5)
	_hen.think_reply(1)
	_hen.queue.feed(2)
	await _wait_sec(0.1)
	_hen.set_claude_state("waiting")
	await _wait_sec(0.25)
	_check(ok and _hen.think_mode() == "ask" and b3.p.get("mode") == "ask" and b3._th_ask > 0.9 and _hen.queue.held(),
		"回覆剛到就停下來問你 → 換成「?」、硬幣繼續等（%s）" % _hen.think_mode())
	await _wait_sec(1.5)
	_check(bites[0] == 5 and _hen.think_mode() == "ask" and not _hen._rig.ponder_active(), "等你回的時候：一口都不咬、不抬頭")
	_hen.set_claude_state("busy")
	await _frames(2)
	_check(_hen.think_mode() == "bulb", "你回了 → 燈泡")
	g = await _bubble_gone(b3, 3.0)
	e = await _eat_all(6.0)
	_check(g[1] and e[0] and bites[0] == 7, "燈泡 → 噗 → 吃剛剛等著的兩口")

	ok = await _wait(func() -> bool: return _hen.think_mode() == "dots", 3.0)
	_hen.set_claude_state("waiting")
	await _wait_sec(0.17)
	var b4: FxShape = _hen._think_fx
	_check(ok and _hen.think_mode() == "ask" and _hen.queue.held(), "在想的時候停下來問你 →「?」")
	_hen.queue.feed(1)
	_hen.set_claude_state("idle")
	g = await _bubble_gone(b4, 4.0)
	e = await _eat_all(6.0)
	_check(g[0] and not g[1] and e[0] and bites[0] == 8 and not _hen._held, "Claude 不做了 →「?」安靜縮掉、照吃")

	_hen.think_reply(1)
	_check(_hen.think_mode() == "" and not _hen._held, "閒著來一則回覆（沒有泡泡）：不 hold、照吃")

	_hen.queue.eat_base_sec = 0.3   # 這段吃慢一點：吃到一半才問
	_hen.queue.burst_drain_sec = 4.0
	_hen.set_claude_state("busy")
	ok = await _wait(func() -> bool: return _hen.think_mode() == "dots", 3.0)
	_hen.queue.feed(8)   # 別的 session 的硬幣（沒等到 tick）：點點噗掉、照吃
	ok = await _wait(func() -> bool: return _hen.state == "eat", 3.0) and ok
	await _frames(2)
	_check(ok and _hen.think_mode() == "", "沒等到回覆就有硬幣在吃 → 點點收掉")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 600:
		await process_frame
	_hen.set_claude_state("waiting")
	await _frames(2)
	var before: int = bites[0]
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 900:
		await process_frame
	_check(_hen.think_mode() == "ask" and _hen.queue.held() and bites[0] <= before + 1 and not _hen.queue.is_empty(),
		"吃到一半停下來問你 →「?」、剩下的先等（%d → %d）" % [before, bites[0]])
	_hen.set_claude_state("busy")
	e = await _eat_all(8.0)
	_check(e[0] and bites[0] == 16, "你回了 → 燈泡 → 噗 → 吃完剩下的（%d）" % bites[0])
	_hen.queue.eat_base_sec = 0.05
	_hen.queue.burst_drain_sec = 0.2

	var ok_dots: bool = await _wait(func() -> bool: return _hen.think_mode() == "dots", 3.0)
	_hen.think_reply(1)
	var mode_after := _hen.think_mode()
	_hen.on_fatness(3, 0.6)
	var ok_up: bool = await _wait(func() -> bool: return _hen.state == "level_up", 3.0)
	await _frames(2)
	var shown: FxShape = _hen._think_fx
	_check(ok_dots and ok_up and mode_after == "land" and not _hen._held and _hen.think_mode() != "land" and _hen.think_alpha() == 0.0
		and (shown == null or shown._th_vis < 0.05),
		"回覆到了、還沒噗就開始演變胖 → 收掉、硬幣放開；演出時看不到泡泡（點點 %s、回覆後 %s、演了 %s、現在 %s、hold %s）" % [
			ok_dots, mode_after, ok_up, _hen.think_mode(), _hen._held])
	ok = await _wait(func() -> bool: return _hen.state == "idle" and _hen.shown_level() == 3, 8.0)
	_at_rest("想事情中變胖")
	ok = await _wait(func() -> bool: return _hen.think_mode() == "dots", 4.0) and ok
	_check(ok, "演完、吃完：點點泡泡回來")

	var b5: FxShape = _hen._think_fx
	await _wait_sec(0.5)
	_hen.on_offline()
	await _wait_sec(0.35)
	_check(_hen.think_alpha() == 0.0 and b5._th_vis < 0.05, "睡著：泡泡藏起來")
	_hen.on_online()
	await _wait_sec(0.35)
	_check(b5._th_vis > 0.9, "醒來：泡泡回來")
	_hen.visible = false
	await _wait_sec(0.35)
	_check(b5._th_vis < 0.05, "雞藏起來（待機畫面）：泡泡也藏")
	_hen.visible = true
	await _frames(2)
	_check(b5._th_pop < 0.1, "雞出來：泡泡重新彈出來")

	var img := Image.create(int(16 * Hen.K), int(56 * Hen.K), false, Image.FORMAT_RGBA8)
	img.fill(Color(0.4, 0.3, 0.9))
	var tall := ImageTexture.create_from_image(img)
	var bad: Array = []
	for lv in range(1, 5):
		for lifted in [false, true]:
			for hat in [null, tall]:
				_hen.on_snapshot(lv, 0.1)
				_hen.set_lifted(lifted, false)
				_hen.set_accessory("hat", hat, {})
				await _wait_sec(0.7)
				var r := _think_rect(b5, 1.25)
				var hr := _hen.slot_rect_world("hat")
				var tag := "Lv%d%s%s" % [lv, "＋蛋" if lifted else "", "＋高帽" if hat else ""]
				if not JuiceFx.BOUNDS.encloses(r):
					bad.append("%s 出框 %s" % [tag, r])
				if hat != null and hr.has_area() and _think_rect(b5).intersects(hr):
					bad.append("%s 碰到帽子 %s / %s" % [tag, _think_rect(b5), hr])
				if b5.position.x >= _hen._rest_pos().x:
					bad.append("%s 不在雞的左邊" % tag)
	_check(bad.is_empty(), "四級 × 蛋 × 高帽：泡泡都在視窗裡、不碰帽子、在雞的左邊 %s" % [bad])
	_hen._use_rig = false
	var sheet_c := _hen._think_layout()
	_hen._use_rig = true
	_check(JuiceFx.BOUNDS.has_point(sheet_c), "沒有 rig（sprite sheet 退路）也算得出位置（%s）" % sheet_c)
	_hen.set_accessory("hat", null)
	_hen.set_lifted(false, false)
	_hen.on_snapshot(2, 0.3)
	_hen.set_claude_state("idle")
	await _wait_sec(2.5)
	_check(_hen.think_mode() == "" and _hen.fx.live_count("think") == 0, "Claude 閒著 → 泡泡收掉、發呆")

	var rig: HenRig = _hen._rig
	rig.ponder(30.0, 0.05, 0.5, 0.05, 30.0)
	var cap: Vector2 = await _neck_range(1.0)
	_check(cap.x >= -HenRig.PONDER_UP_MAX - 0.01 and cap.y <= HenRig.PONDER_NOD_MAX + 0.01, "HenRig.ponder 夾住角度（%.1f° ～ %.1f°）" % [cap.x, cap.y])
	rig.peck(0.4, func() -> void: pass)
	rig.ponder(4.0, 0.2, 0.2, 0.2)
	_check(not rig.ponder_active(), "頭沒擺正（在啄）就不抬頭")
	await _wait_sec(0.7)

	_cfg.juice["think"] = "off"
	_hen.set_claude_state("busy")
	await _wait_sec(0.17)
	_check(_hen.think_mode() == "" and _hen.fx.live_count("think") == 0, "off：什麼都不做")
	_hen.set_claude_state("idle")
	_cfg.juice.erase("think")


# ---------------------------------------------------------------- 硬幣（Juice coins）

## 2026-10-20 David：只有一枚照舊（大小、路線都剛好）；好幾枚一起來，每枚遠近、進場高度與角度、彈 0／1／2 次都不一樣，一定進嘴、不出視窗。
func _test_coins() -> void:
	print("[32] 硬幣彈進嘴（coins）：只有一枚照舊；好幾枚每枚不一樣、一定進嘴、不出視窗、速度不變慢")
	var c := AppConfig.new()
	_check(Juice.preset(null, "coins").name == "A", "沒設定 → A")
	c.juice = {"coins": "off"}
	_check(Juice.preset(c, "coins").get("off", false), "off = 每枚都照只有一枚的飛法")
	await _make_hen()
	var p := Juice.preset(_cfg, "coins")
	_hen._seed_coins({"seed": 11})
	for lv in [1, 2, 3, 4]:
		for on_egg in [false, true]:
			_hen.on_snapshot(lv, 0.0)
			_hen.set_lifted(on_egg, false)
			await process_frame
			var where := "Lv%d%s" % [lv, "（坐在蛋上）" if on_egg else ""]
			var beak := _hen._beak_point()
			var lone_bad := 0
			var lone_moved := 0
			for i in 300:
				var plan := _hen._coin_plan(false, p)
				var from: Vector2 = plan.pts[0]
				if float(plan.d0) != 1.0 or (plan.ts as Array).size() != 1 or from.y < -75.0 or from.y > -15.0 \
						or _coin_problem(plan, beak, false) != "":
					lone_bad += 1
				for j in 51:
					var t := j / 50.0
					var old := _old_bounce_point(from, plan.pts[1], plan.arcs[0], plan.arcs[1], plan.ts[0], t)
					if _hen.coin_point(plan, t).distance_to(old) > 0.0001:
						lone_moved += 1
			_check(lone_bad == 0, "%s 只有一枚：原本大小、彈一次、起點 -75..-15 格、進嘴（%d 條不對）" % [where, lone_bad])
			_check(lone_moved == 0, "%s 只有一枚：路線跟原本的 bounce_point 一模一樣（%d 點不同）" % [where, lone_moved])
			var bounces := [0, 0, 0]
			var bad: Array = []
			var d_rng := Vector2(INF, -INF)
			var y_rng := Vector2(INF, -INF)
			var k := Hen.K * _hen.scale.y
			var hop_bad := 0
			var f_rng := Vector2(INF, -INF)
			for i in 2000:
				var plan := _hen._coin_plan(true, p)
				var ts: Array = plan.ts
				bounces[ts.size()] += 1
				if ts.size() == 2:   # 彈兩次：中間那跳 72–96 px 高、在空中至少 0.6 秒，整枚比一般的慢
					var hop_px := float(plan.arcs[1]) * k
					var hang := (float(ts[1]) - float(ts[0])) * float(plan.flight)
					if hop_px < 71.9 or hop_px > 96.1 or hang < 0.599 or float(plan.flight) < 0.8:
						hop_bad += 1
				else:
					f_rng = Vector2(minf(f_rng.x, plan.flight), maxf(f_rng.y, plan.flight))
				d_rng = Vector2(minf(d_rng.x, plan.d0), maxf(d_rng.y, plan.d0))
				var wy: float = _hen.position.y + (plan.pts[0] as Vector2).y * k
				y_rng = Vector2(minf(y_rng.x, wy), maxf(y_rng.y, wy))
				var why := _coin_problem(plan, beak, true)
				if why != "" and bad.size() < 3:
					bad.append(why)
			_check(bad.is_empty(), "%s 好幾枚：起點對、終點在嘴、x 不往回走、整枚在視窗裡、0.3–0.9 秒（彈兩次 0.8–1.7）、不彈的不砸下來 %s" % [where, bad])
			_check(hop_bad == 0, "%s 彈兩次又高又慢：中間那跳 72–96 px、在空中 ≥ 0.6 秒、整枚 ≥ 0.8 秒（%d 條不對）" % [where, hop_bad])
			_check(f_rng.x < 0.36 and f_rng.y > 0.84, "%s 其他好幾枚的速度有快有慢（%.2f～%.2f 秒）" % [where, f_rng.x, f_rng.y])
			_check(bounces[0] > 140 and bounces[0] < 260 and bounces[2] > 140 and bounces[2] < 260,
				"%s 彈 0／1／2 次 ≈ 10%%／80%%／10%%（2026-10-20 David：各 10%%；%s / 2000）" % [where, bounces])
			_check(d_rng.x < 0.65 and d_rng.y > 1.5, "%s 遠近有遠有近（%.2f～%.2f 倍）" % [where, d_rng.x, d_rng.y])
			_check(y_rng.x < 80.0 and y_rng.y > _hen.home.y - 60.0, "%s 進場高度從視窗頂附近到地面附近（World y %.0f～%.0f）" % [where, y_rng.x, y_rng.y])

	# 真的吃：一枚 → 原本大小；一次 8 枚 → 每枚遠近不一樣、近的畫在遠的前面；off → 全部原本大小
	_hen.set_lifted(false, false)
	_hen.on_snapshot(1, 0.0)
	await _wait(func() -> bool: return _hen.state == "idle", 2.0)
	var one: Array = await _feed_coins(1)
	_check(one[2] and one[0].keys() == [1.0], "一次一枚：原本大小（%s）" % [one[0].keys()])
	# 遠近是對數均勻亂數：沒固定 seed 時約 1% 的機率 8 枚剛好都偏遠（或都偏近），--fixed-fps 60 下偶爾 FAIL（2026-12-06）。
	# 固定 seed（同審片用的 Juice coins seed）：每次同一批，照樣驗「好幾枚有遠有近、近的畫在前面、吃得完」。
	_cfg.juice["coins"] = {"preset": "A", "seed": CROWD_SEED}
	var many: Array = await _feed_coins(8)
	_cfg.juice.erase("coins")
	var ds: Array = many[0].keys()
	_check(many[2] and ds.size() >= 4 and ds.min() < 0.95 and ds.max() > 1.05, "一次 8 枚：每枚遠近不一樣（%s）、吃完" % [ds])
	_check(many[1] == 0, "近的畫在遠的前面（順序錯 %d 次）" % many[1])
	_cfg.juice["coins"] = "off"
	var off: Array = await _feed_coins(6)
	_check(off[2] and off[0].keys() == [1.0], "off：一次 6 枚也都是原本大小（%s）" % [off[0].keys()])
	_cfg.juice.erase("coins")


func _test_combo() -> void:
	print("[33] 連吃計數器（combo）：第 3 口跳出來、之後不飄「+1」、吃完收掉重算、token 換算、進化／Claude 在想不斷、睡著立刻收、off、B 里程碑")
	var was_locale := TranslationServer.get_locale()
	Lang.apply("en")
	_check(ComboCounter.token_text(270000, "en") == "+270,000 tokens", "英文：+270,000 tokens（%s）" % ComboCounter.token_text(270000, "en"))
	Lang.apply("zh")
	_check(ComboCounter.token_text(270000, "zh") == "+27 萬 token", "中文：+27 萬 token（%s）" % ComboCounter.token_text(270000, "zh"))
	_check(ComboCounter.token_text(25000, "zh") == "+2.5 萬 token", "中文不整除留一位：+2.5 萬 token")
	# 日文、韓文（2026-11-27）：也用萬（万／만）；Lang.current() 認得出來，連吃那行跟著翻
	_check(Lang.apply("ja") == "ja" and Lang.current() == "ja" and Lang.t("連吃") == "コンボ", "日文：apply／current／翻譯表（%s）" % Lang.t("連吃"))
	_check(ComboCounter.token_text(270000, "ja") == "+27万トークン", "日文：+27万トークン（%s）" % ComboCounter.token_text(270000, "ja"))
	# 韓文載入時字跟字之間插了 WJ（只在空白換行，Lang.keep_words），比對前拿掉
	_check(Lang.apply("ko") == "ko" and Lang.current() == "ko" and Lang.t("連吃").replace(Lang.WJ, "") == "콤보", "韓文：apply／current／翻譯表（%s）" % Lang.t("連吃"))
	_check(ComboCounter.token_text(25000, "ko").replace(Lang.WJ, "") == "+2.5만 토큰", "韓文不整除留一位：+2.5만 토큰（%s）" % ComboCounter.token_text(25000, "ko"))
	_check(Lang.keep_words("나비넥타이, Claude가 %d개") == "나|비|넥|타|이|, Claude|가 %d|개".replace("|", Lang.WJ), "韓文只在空白換行：字跟字、字跟英數標點之間插 WJ（%s）" % Lang.keep_words("나비넥타이, Claude가 %d개").replace(Lang.WJ, "|"))
	_check(Lang.apply("zh") == "zh" and Lang.current() == "zh" and Lang.t("連吃") == "連吃", "切回中文：原文")
	_check(Lang.resolve("auto") in ["en", "zh", "ja", "ko"], "auto 一定解析成四種之一（%s）" % Lang.resolve("auto"))
	Lang.apply("en")
	await _make_hen()
	_hen.on_snapshot(1, 0.0)
	await _wait(func() -> bool: return _hen.state == "idle", 2.0)
	var combo := ComboCounter.new()
	_world.add_child(combo)
	combo.setup(_hen, _cfg)
	var hid: Array = []
	var hits: Array = []
	_hen.queue.bite.connect(func(_i: float, _r: int) -> void: hid.append(combo.bite()))
	combo.milestone.connect(func(n: int, _tier: int, _pitch: float) -> void: hits.append(n))
	var reset := func() -> bool: return combo.count == 0 and _hen.state != "eat" and not combo.showing()

	_hen.queue.feed(2)
	await _wait(func() -> bool: return hid.size() == 2 and reset.call(), 10.0)
	_check(hid == [false, false] and not combo._block.visible, "兩枚：不跳、兩口都飄「+1」（%s）" % [hid])

	hid.clear()
	var seen := [false]
	_hen.queue.feed(8)
	await _wait(func() -> bool:
		seen[0] = seen[0] or combo.showing()
		return hid.size() == 8, 10.0)
	_check(hid == [false, false, true, true, true, true, true, true], "八枚一批：第 3 口跳出來，之後不飄「+1」（%s）" % [hid])
	_check(combo._num.text == "×8" and combo._tokens.text == "+80,000 tokens" and combo._label.text == "COMBO",
		"字：COMBO / ×8 / +80,000 tokens（%s / %s / %s）" % [combo._label.text, combo._num.text, combo._tokens.text])
	await _wait(func() -> bool: return combo._tw == null or not combo._tw.is_running(), 1.0)
	var r: Rect2 = combo._block.get_global_transform() * Rect2(-combo._block_size() / 2.0, combo._block_size())
	_check(JuiceFx.BOUNDS.grow(1.0).encloses(r), "整塊在視窗裡（%s）" % [r])
	var box := _hen.visual_box_world()
	_check(r.end.y <= box.position.y + 0.06 * box.size.y + 1.0 and r.get_center().x > box.get_center().x,
		"Lv1 上面有位子：坐在她上面、尾巴那側，不蓋臉（底 %.0f，框頂 %.0f）" % [r.end.y, box.position.y])
	_check(abs(combo._block.rotation_degrees - 6.0) < 0.01, "歪 6°")
	await _wait(reset, 10.0)
	_check(reset.call() and combo.count == 0, "吃完 hold 一下就收、歸零")
	await _wait(func() -> bool: return not combo._block.visible, 2.0)
	_check(not combo._block.visible, "收完藏起來")

	hid.clear()
	_hen.queue.feed(1)
	await _wait(func() -> bool: return hid.size() == 1 and reset.call(), 10.0)
	_check(hid == [false], "下一批一枚：重算，只飄「+1」")

	# 2026-12-03 Daniel：進化不斷連吃；雞在想事情（Claude 還在做事）也不斷
	hid.clear()
	_hen.queue.feed(4)
	await _wait(func() -> bool: return hid.size() == 4, 10.0)
	_hen.queue.hold("test")   # 想事情的燈泡／等著變身：口先記著
	_hen.queue.feed(2)
	await _wait(func() -> bool: return combo.count == 0, 2.0)
	_check(combo.count == 4 and combo.showing() and not combo._dimmed, "佇列 hold 住、還有口等著吃：不收、不淡（×%d）" % combo.count)
	_hen.queue.release("test")
	await _wait(func() -> bool: return hid.size() == 6, 10.0)
	_check(combo.count == 6 and hid.count(false) == 2, "放開接著數到 ×6（%s）" % [hid])
	await _wait(reset, 10.0)

	hid.clear()
	_cfg.juice["level_up"] = "D"
	_hen.queue.feed(5)
	await _wait(func() -> bool: return hid.size() == 5, 10.0)
	_hen.on_fatness(2, 0.3)   # 吃完那一批、她一閒下來就進化（跟遊戲裡一樣）
	await _wait(func() -> bool: return _hen.state == "level_up", 3.0)
	await _frames(2)
	_check(_hen.state == "level_up" and combo.count == 5 and not combo.showing(), "進化開演：字收起來、口數記著（%s，×%d）" % [_hen.state, combo.count])
	_hen.queue.feed(4)   # 演出中來的下一則回覆：hold 著，演完再吃
	var ev := {"broke": false}
	await _wait(func() -> bool:
		ev.broke = ev.broke or combo.count == 0
		return hid.size() == 9, 20.0)
	_check(not ev.broke and combo.count == 9 and combo.showing() and combo._num.text == "×9" and hid.slice(5) == [true, true, true, true],
		"進化演完：彈回來接著數到 ×9、不飄「+1」（斷過 %s、%s、%s）" % [ev.broke, combo._num.text, hid.slice(5)])
	_check(combo._num_ls.font_color.is_equal_approx(Juice.COMBO["B"].num_color), "彈回來還沒到 ×10：金色")
	await _wait(reset, 10.0)
	_hen.on_snapshot(1, 0.0)
	_cfg.juice["level_up"] = "C"
	await _wait(func() -> bool: return _hen.state == "idle", 2.0)

	# 2026-12-07 Daniel：Claude 在想的時候她一兩顆慢慢啄（CoinQueue 留尾巴＋先借），連吃一直亮著；借滿、在問你才淡
	hid.clear()
	var q := _hen.queue
	q.nibble_min_sec = 0.12   # 慢慢啄照真實時間：測試啄快一點
	q.nibble_max_sec = 0.16
	q.nibble_pair_chance = 0.0
	q.borrow_max = 2
	_hen.set_claude_state("busy")
	q.feed(4)
	var dim_seen := [false]
	await _wait(func() -> bool:
		dim_seen[0] = dim_seen[0] or combo._dimmed
		return hid.size() == 6 and not q.is_nibbling(), 10.0)
	_check(combo.count == 6 and q.borrowed() == 2 and combo.showing() and not dim_seen[0],
		"Claude 還在想：吃完那一陣接著慢慢啄（留的 3 枚＋先借 2 枚 = ×%d），一直亮著（淡過 %s）" % [combo.count, dim_seen[0]])
	await _wait(func() -> bool: return combo.count == 0, 3.0)
	_check(combo.count == 6 and hid.size() == 6 and combo.showing() and combo._dimmed and combo._block.modulate.a < 0.6,
		"借滿了：不再啄、3 秒也不收，淡一點等著（×%d，透明度 %.2f）" % [combo.count, combo._block.modulate.a])
	_hen.set_claude_state("waiting")
	await _wait(func() -> bool: return combo.count == 0, 2.0)
	_check(combo.count == 6 and combo.showing(), "Claude 在問你（?）：也不收")
	_hen.set_claude_state("busy")
	q.feed(3)   # 先借的 2 枚從這則扣：只多吃 1 枚
	await _wait(func() -> bool: return hid.size() == 7, 10.0)
	_check(combo.count == 7 and combo._num.text == "×7" and hid.slice(4) == [true, true, true] and not combo._dimmed and q.borrowed() == 0,
		"下一則回覆：先扣借的、接著數到 ×7、亮回來、不飄「+1」（%s、%s、借 %d）" % [combo._num.text, hid.slice(4), q.borrowed()])
	_hen.set_claude_state("idle")
	await _wait(reset, 10.0)
	_check(reset.call() and q.borrowed() == 0, "Claude 閒下來、她吃完：收掉歸零、借的清掉")

	hid.clear()
	_hen.set_claude_state("busy")
	q.feed(4)
	await _wait(func() -> bool: return hid.size() == 4, 10.0)
	_hen.set_nap("offline", true)
	await _frames(2)
	_check(combo.count == 0 and not combo.showing(), "睡著（離線）：Claude 還在忙也立刻收")
	_hen.set_nap("offline", false)
	_hen.set_claude_state("idle")
	await _wait(reset, 10.0)
	q.nibble_min_sec = 2.0
	q.nibble_max_sec = 4.0
	q.nibble_pair_chance = 0.35
	q.borrow_max = 10

	_cfg.juice["combo"] = "off"
	hid.clear()
	_hen.queue.feed(6)
	await _wait(func() -> bool: return hid.size() == 6 and reset.call(), 10.0)
	_check(hid.count(true) == 0 and not combo._block.visible, "off：不跳、每口都飄「+1」")

	_cfg.juice["combo"] = "B"
	hid.clear()
	_hen.queue.feed(12)
	await _wait(func() -> bool: return hid.size() == 12, 10.0)
	await _wait(func() -> bool: return combo._num_ls.font_color.is_equal_approx(Juice.COMBO["B"].tier_colors[0]), 2.0)
	_check(hits == [10] and combo._num_ls.font_color.is_equal_approx(Juice.COMBO["B"].tier_colors[0]),
		"B：×12 已過 ×10 里程碑（2026-11-16 加回 ×10／×25／×50）：叮一次、數字換第一個顏色（%s）" % [hits])
	var tiers: Array = []
	for n in [9, 10, 24, 25, 49, 50, 99, 100, 199, 200, 900, 999, 1000]:
		tiers.append(ComboCounter.tier_for(n, Juice.COMBO["B"].milestones, Juice.COMBO["B"].milestone_every))
	_check(tiers == [-1, 0, 0, 1, 1, 2, 2, 3, 3, 4, 11, 11, 12],
		"里程碑：×10、×25、×50，之後每 100 口（×9…×1000 → %s）" % [tiers])
	_check(ComboCounter.tier_for(250, [], 100) == 1 and ComboCounter.tier_for(30, [10, 25, 50, 100], 0) == 1
		and ComboCounter.tier_for(150, [10, 100], 100) == 1, "只給一串／只給每 N 口／那串裡 >= N 的不重算")
	await _wait(reset, 10.0)
	hits.clear()
	for k in 205:   # 一口一口直接餵（真的吃 205 口要好幾秒）
		combo.bite()
	await _wait(func() -> bool: return combo._num_ls.font_color.is_equal_approx(Juice.COMBO["B"].tier_colors[4]), 2.0)
	_check(hits == [10, 25, 50, 100, 200], "B：×10、×25、×50、×100、×200 各發一次 milestone（%s）" % [hits])
	_check(combo._num_ls.font_color.is_equal_approx(Juice.COMBO["B"].tier_colors[4]), "B：×200 換第五個里程碑的顏色（%s）" % combo._num_ls.font_color)
	var steps: Array = Juice.COMBO["B"].ding_steps
	var pitches: Array = []
	for tier in steps.size() + 3:
		pitches.append(ComboCounter.ding_pitch(steps, tier))
	var rising := true
	for k in range(1, steps.size()):
		rising = rising and pitches[k] > pitches[k - 1]
	var top: float = pitches[steps.size() - 1]
	_check(is_equal_approx(pitches[0], 1.0) and is_equal_approx(pitches[3], pow(2.0, 5.0 / 12.0))
		and is_equal_approx(pitches[5], pow(2.0, 9.0 / 12.0)) and rising
		and is_equal_approx(top, 4.0) and is_equal_approx(pitches[-1], top),
		"cha-ching：×10 是原音 do，do re mi fa so la（×100 = fa、×300 = la）爬兩個八度、一個比一個高，到頂就停在高音 do（%s）" % [pitches.map(func(v: float) -> String: return "%.3f" % v)])
	var tc: Array = Juice.COMBO["B"].tier_colors
	var distinct := true
	for i in tc.size():
		for j in range(i + 1, tc.size()):
			distinct = distinct and not (tc[i] as Color).is_equal_approx(tc[j])
	_check(tc.size() == 12 and distinct and int(Juice.COMBO["B"].rainbow_from) == tc.size(),
		"B：×10 到 ×900 十二個不同顏色，×1000 起彩虹（%d 個）" % tc.size())
	for k in 795:   # 接著吃到 ×1000
		combo.bite()
	await _wait(func() -> bool: return combo._tw_color == null or not combo._tw_color.is_running(), 1.0)
	var mat := combo._num.material as ShaderMaterial
	_check(hits.size() == 13 and hits[-1] == 1000 and combo._rainbow and mat != null
		and is_equal_approx(float(mat.get_shader_parameter("hz")), 1.0) and is_zero_approx(float(mat.get_shader_parameter("flash")))
		and combo._num_ls.font_color.is_equal_approx(Color.WHITE),
		"B：×1000 起跑馬燈彩虹（shader，一秒一圈，白閃完 flash 0）")
	await _wait(reset, 10.0)
	for k in 3:
		combo.bite()
	_check(not combo._rainbow and combo._num.material == null and combo._num_ls.font_color.is_equal_approx(Juice.COMBO["B"].num_color),
		"下一批：彩虹拿掉，從金色重來")
	await _wait(reset, 10.0)
	_cfg.juice.erase("combo")
	combo.queue_free()
	TranslationServer.set_locale(was_locale)


# ---------------------------------------------------------------- 想事情慢慢啄（CoinQueue nibble）

## 等到 cond() 成立，最多真實時間 sec 秒（CoinQueue 照真實時間咬）；回傳最後一次 cond()。
func _wait_real(cond: Callable, sec: float) -> bool:
	var real0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - real0 < int(sec * 1000.0):
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _idle_real(sec: float) -> void:
	await _wait_real(func() -> bool: return false, sec)


## 單獨一個佇列，慢慢啄用測試的快數字（0.12–0.16 秒啄一次、不成對、固定 seed）。
func _nibble_queue(borrow: int) -> CoinQueue:
	var q := CoinQueue.new()
	q.eat_base_sec = 0.01
	q.burst_drain_sec = 0.05
	q.nibble_min_sec = 0.12
	q.nibble_max_sec = 0.16
	q.nibble_pair_chance = 0.0
	q.borrow_max = borrow
	q._nibble_rng.seed = 7
	root.add_child(q)
	return q


func _test_nibble() -> void:
	print("[34] 想事情慢慢啄（2026-12-07 Daniel；David 挑真的尾巴＋先借）：留 3 枚慢慢啄、先借下一則扣回來、空的一趟不借、問你停、做完吃完清、點點不噗、演出照演")
	var q := _nibble_queue(4)
	var bl: Array = []   # 每口 {nib: 慢慢啄的?, left: 佇列剩幾枚, t: 真實毫秒}
	q.bite.connect(func(_i: float, r: int) -> void: bl.append({"nib": q.last_bite_was_nibble(), "left": r, "t": Time.get_ticks_msec()}))
	var drains := [0]
	q.drained.connect(func() -> void: drains[0] += 1)
	var is_nib := func(e: Dictionary) -> bool: return e.nib
	var not_nib := func(e: Dictionary) -> bool: return not e.nib

	q.set_work_state("busy")
	await _idle_real(0.5)
	_check(bl.is_empty() and q.borrowed() == 0 and q.is_empty() and not q.is_nibbling(), "空的一趟（還沒有回覆）：一口都不借（%d 口）" % bl.size())

	q.feed(10)
	_check(bl.size() == 1 and not bl[0].nib, "AI 在忙來一則 10 枚：馬上咬第一口")
	await _wait_real(func() -> bool: return q.is_nibbling(), 1.0)
	_check(bl.size() == 7 and bl.all(not_nib) and q.size() == 3 and q.is_empty() and not q.is_burst_active(),
		"很快吃 7 口、留 3 枚慢慢啄；慢慢啄時佇列算空（雞能閒著、演出能插隊）（%d 口、剩 %d）" % [bl.size(), q.size()])
	await _wait_real(func() -> bool: return not q.is_nibbling(), 3.0)
	var nibs := bl.slice(7)
	# 時間戳在佇列的 print 之後才記：stdout 慢一下會把一口挪後、下一口的間隔看起來短一點；所以每口 >= 60 ms（很快吃是 10 ms）、加起來 >= 6 × 110
	var gaps_ok := nibs.size() == 7
	var nib_gaps: Array = []
	for i in range(1, nibs.size()):
		nib_gaps.append(int(nibs[i].t) - int(nibs[i - 1].t))
		gaps_ok = gaps_ok and nib_gaps[-1] >= 60
	gaps_ok = gaps_ok and int(nibs[-1].t) - int(nibs[0].t) >= 660
	var lefts := nibs.map(func(e: Dictionary) -> int: return e.left)
	_check(bl.size() == 14 and nibs.all(is_nib) and lefts == [2, 1, 0, 0, 0, 0, 0] and q.borrowed() == 4 and gaps_ok,
		"先啄完留的 3 枚、再先借 4 枚（borrow_max）就停；照 0.12–0.16 秒的節奏啄（%s、借 %d、間隔 %s ms）" % [lefts, q.borrowed(), nib_gaps])
	var n := bl.size()
	await _idle_real(0.4)
	_check(bl.size() == n and q.is_empty() and not q.is_nibbling(), "借滿：不再啄")

	q.feed(12)   # 借的 4 枚扣掉：這則只多 8 枚
	_check(q.borrowed() == 0 and bl.size() == n + 1 and not bl[-1].nib, "下一則 12 枚：先扣借的 4 枚、馬上咬")
	await _wait_real(func() -> bool: return q.is_nibbling(), 1.0)
	_check(q.size() == 3 and bl.size() == n + 5, "扣完剩 8 枚：很快吃 5 口、留 3 枚（%d 口、剩 %d）" % [bl.size() - n, q.size()])
	q.set_work_state("idle")
	await _wait_real(func() -> bool: return q.size() == 0 and q.is_empty(), 1.0)
	_check(bl.size() == 22 and bl.slice(-3).all(not_nib) and q.borrowed() == 0 and not q._task_ate,
		"AI 做完：留的 3 枚照平常的速度吃完；10 + 12 枚一共剛好 22 口（%d）；這一趟清掉" % bl.size())

	q.set_work_state("busy")
	await _idle_real(0.4)
	_check(bl.size() == 22 and q.borrowed() == 0, "做完再開新的一趟、還沒回覆：不借（上一趟不留帳）")

	q.feed(5)
	await _wait_real(func() -> bool: return q.is_nibbling(), 1.0)
	q.set_work_state("waiting")
	n = bl.size()
	await _idle_real(0.5)
	_check(bl.size() == n and q.size() == 3 and not q.is_nibbling() and q.is_empty(), "AI 在問你：不啄、留的 3 枚等著、佇列算空（%d → %d 口）" % [n, bl.size()])
	q.set_work_state("busy")
	var ok: bool = await _wait_real(func() -> bool: return bl.size() > n, 1.0)
	_check(ok and bl[-1].nib and q.size() == 2, "你回了：接著慢慢啄（剩 %d）" % q.size())
	var d0: int = drains[0]
	n = bl.size()
	q.set_work_state("idle")
	await _wait_real(func() -> bool: return q.size() == 0 and q.is_empty(), 1.0)
	_check(bl.size() == n + 2 and bl.slice(n).all(not_nib) and q.borrowed() == 0 and drains[0] > d0,
		"AI 做完：剩下的 2 枚照平常的速度吃完、drained")

	q.nibble_enabled = false
	n = bl.size()
	q.set_work_state("busy")
	q.feed(5)
	await _wait_real(func() -> bool: return q.is_empty(), 1.0)
	await _idle_real(0.3)
	_check(bl.size() == n + 5 and bl.slice(n).all(not_nib) and q.borrowed() == 0,
		"nibble_enabled = false：跟改版前一樣，5 口很快吃完、不留不借（%d 口）" % (bl.size() - n))
	q.queue_free()

	q = _nibble_queue(6)
	q.nibble_min_sec = 0.25   # 兩次之間拉開、兩枚之間很短：stdout 晃一下也分得出來
	q.nibble_max_sec = 0.3
	q.nibble_pair_chance = 1.0
	q.nibble_pair_gap_sec = 0.02
	var ts: Array = []
	var mid_pair := [false]
	q.bite.connect(func(_i: float, _r: int) -> void:
		ts.append(Time.get_ticks_msec())
		mid_pair[0] = mid_pair[0] or (q.last_bite_was_nibble() and not q.is_empty()))
	q.set_work_state("busy")
	q.feed(1)
	await _wait_real(func() -> bool: return q.borrowed() == 6 and not q.is_nibbling(), 3.0)
	var gaps: Array = []
	for i in range(1, ts.size()):
		gaps.append(ts[i] - ts[i - 1])
	var paired := gaps.size() == 6
	for i in gaps.size():
		paired = paired and (int(gaps[i]) >= 150 if i % 2 == 0 else int(gaps[i]) < 150)
	_check(paired and mid_pair[0], "一次啄兩枚：兩枚隔一下下、兩次之間隔 0.25 秒上下；兩枚中間佇列不算空（間隔 %s ms）" % [gaps])
	q.queue_free()

	# 雞：點點泡泡、演出、睡著、問你、做完
	await _make_hen()
	_cfg.juice["think"] = "C"
	_cfg.juice["level_up"] = "D"   # 進化 hold 住佇列：演的時候不啄，演完接著啄
	_hen.on_snapshot(2, 0.3)
	await _frames(2)
	var hq := _hen.queue
	hq.nibble_min_sec = 1.15   # 要比單枚硬幣飛行（0.4–0.65s）＋吞嚥（≤ 0.4s）長，沒開 --fixed-fps 時啄與啄之間才回得到 idle
	hq.nibble_max_sec = 1.25
	hq.nibble_pair_chance = 0.0
	hq.borrow_max = 500   # 這段一直有得啄
	hq._nibble_rng.seed = 11
	var hl: Array = []   # 每口是不是慢慢啄的
	hq.bite.connect(func(_i: float, _r: int) -> void: hl.append(hq.last_bite_was_nibble()))
	_hen.set_claude_state("busy")
	ok = await _wait_real(func() -> bool: return _hen.think_mode() == "dots", 2.0)
	_hen.think_reply(1)   # 跟遊戲一樣：tick 先到、count 後到
	hq.feed(10)
	ok = await _wait_real(func() -> bool: return hl.count(false) == 7 and hq.is_nibbling(), 4.0) and ok
	_check(ok and hq.size() == 3 and hl.count(false) == 7, "雞：在想 → 燈泡噗完很快吃 7 口、留 3 枚慢慢啄（剩 %d）" % hq.size())
	ok = await _wait_real(func() -> bool: return _hen.think_mode() == "dots" and is_instance_valid(_hen._think_fx), 4.0)
	var b: FxShape = _hen._think_fx
	var n0 := hl.size()
	var ate_nib := [false]
	ok = await _wait_real(func() -> bool:
		ate_nib[0] = ate_nib[0] or (_hen.state == "eat" and _hen._eat_is_nibble)
		return hl.size() >= n0 + 3, 6.0) and ok
	_check(ok and ate_nib[0] and hl.slice(n0).all(func(v: bool) -> bool: return v) and _hen._think_fx == b and _hen.think_mode() == "dots"
		and b.fade_from < 0.0 and not b.p.has("done_at"),
		"慢慢啄的時候點點泡泡一直在、不噗（又啄了 %d 口、吃過慢慢啄的 %s、泡泡 %s）" % [hl.size() - n0, ate_nib[0], _hen.think_mode()])

	_hen.on_fatness(3, 0.6)
	ok = await _wait_real(func() -> bool: return _hen.state == "level_up", 4.0)
	_check(ok and hq.held(), "慢慢啄的時候要進化：照演、佇列 hold 住（%s）" % _hen.state)
	n = hl.size()
	ok = await _wait(func() -> bool: return _hen.state == "idle" and _hen.shown_level() == 3, 10.0)
	_check(ok and hl.size() == n, "演的時候不啄（%d 口）" % (hl.size() - n))
	ok = await _wait_real(func() -> bool: return hl.size() > n and hl[-1], 3.0)
	_check(ok, "演完接著慢慢啄")

	_hen.on_deflate(0)
	_hen.on_fatness(1, 0.04)
	ok = await _wait_real(func() -> bool: return _hen.state == "deflate", 4.0)
	_check(ok, "慢慢啄的時候重置：照消風（%s）" % _hen.state)
	ok = await _wait(func() -> bool: return _hen.state == "idle" and _hen.shown_level() == 1, 10.0)
	_check(ok, "消完停在 Lv1（%s Lv%d）" % [_hen.state, _hen.shown_level()])

	_hen.set_nap("offline", true)
	n = hl.size()
	await _idle_real(1.5)
	_check(_hen.state == "sleep" and hl.size() == n, "慢慢啄的時候睡著：馬上睡、不啄（%s）" % _hen.state)
	_hen.set_nap("offline", false)
	ok = await _wait_real(func() -> bool: return hl.size() > n, 3.0)
	_check(ok and _hen.state != "sleep", "醒來接著啄")

	_hen.set_claude_state("waiting")
	await _wait_sec(0.17)
	n = hl.size()
	await _idle_real(1.5)
	_check(_hen.think_mode() == "ask" and hl.size() == n and not hq.is_nibbling(), "在問你：「?」、不啄（%s，%d 口）" % [_hen.think_mode(), hl.size() - n])

	_hen.set_claude_state("idle")
	ok = await _wait_real(func() -> bool: return _hen.state == "idle" and hq.size() == 0 and hq.is_empty() and _hen._flying == 0, 3.0)
	_check(ok and hq.borrowed() == 0 and not hq._task_ate and not hq.is_nibbling(), "AI 做完：吃完、借的清掉（借 %d）" % hq.borrowed())
	_world.queue_free()
	_world = null
	await process_frame


## 一條飛行計畫哪裡不對（"" = 都對）：起點、終點在嘴、x 不往回走、整枚（半徑 × 遠近）在視窗裡、飛行時間、不彈的那枚不往下砸。
## 只有一枚的老路線 Lv2 的彈點可能落在嘴後面一點點（BOUNCE_X_MIN 20 < 嘴 21），所以 x 只查好幾枚的。
func _coin_problem(plan: Dictionary, beak: Vector2, crowd: bool) -> String:
	var flight := float(plan.flight)
	var span := Vector2(Hen.FLIGHT_MIN_SEC, Hen.FLIGHT_MAX_SEC)   # 只有一枚：原本的 0.4–0.65
	if crowd:
		span = Vector2(0.3, 0.9)   # 好幾枚：範圍放寬（2026-10-20 David）
		if (plan.ts as Array).size() == 2:
			span = Vector2(0.8, 1.7)   # 彈兩次的又高又慢
	if flight < span.x - 0.001 or flight > span.y + 0.001:
		return "飛行 %.2f 秒" % flight
	if _hen.coin_point(plan, 0.0).distance_to(plan.pts[0]) > 0.01:
		return "起點不對"
	if _hen.coin_point(plan, 1.0).distance_to(beak) > 0.01:
		return "終點不在嘴"
	var k := Hen.K * _hen.scale.y
	var prev := INF
	for i in 121:
		var t := i / 120.0
		var pt := _hen.coin_point(plan, t)
		if crowd and pt.x > prev + 0.01:
			return "x 往回走（t %.2f）" % t
		prev = pt.x
		var w := _hen.position + Vector2(-pt.x, pt.y) * k
		var r := 5.6 * Hen.coin_depth(plan, t) * k
		if w.y - r < -0.5 or w.y + r > 500.5:   # 左邊不查：只有一枚的從左緣上冒出來、好幾枚的從左緣外飛進來，之後 x 只會往雞走
			return "出視窗（t %.2f：%s）" % [t, w]
	if (plan.ts as Array).is_empty():
		var te := float(plan.entry_u) if _hen._use_rig and _hen._rig.has_mouth_entry() else 1.0
		var a := _hen.coin_point(plan, te - 0.04)
		var b := _hen.coin_point(plan, te)
		if b.y - a.y > (a.x - b.x) * tan(deg_to_rad(30.0)):
			return "不彈的那枚往下砸（%.0f°）" % rad_to_deg(atan2(b.y - a.y, a.x - b.x))
	return ""


## 餵 n 枚、等吃完：回傳 [看到的起飛遠近（{0.01 取整: true}）, 近遠畫的順序錯了幾次, 吃完了沒]。
func _feed_coins(n: int) -> Array:
	var depths := {}
	var misorder := 0
	var ate := false
	_hen.queue.feed(n)
	var real0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - real0 < 8000:
		var last := -INF
		for o in _hen._coin_layer.get_children():
			if _hen._coin_u.has(o):
				var d := float(o.get_meta("depth", 1.0))
				depths[snappedf(d, 0.01)] = true
				if d < last:
					misorder += 1
				last = maxf(last, d)
		ate = ate or _hen.state == "eat"
		if ate and _hen.state == "idle" and _hen.queue.is_empty() and _hen._flying == 0:
			return [depths, misorder, true]
		await process_frame
	return [depths, misorder, false]


## 原本的 Hen.bounce_point（2026-10-20 換成 coin_point 之前的算法，照抄）：只有一枚的計畫要跟它一模一樣。
func _old_bounce_point(from: Vector2, hit: Vector2, arc_a: float, arc_b: float, seg: float, t: float) -> Vector2:
	var p: Vector2
	if t < seg:
		var u := t / seg
		p = from.lerp(hit, u)
		p.y -= arc_a * 4.0 * u * (1.0 - u)
	else:
		var u := (t - seg) / (1.0 - seg)
		if _hen._use_rig and _hen._rig.has_mouth_entry():
			var entry := _hen._rig.mouth_entry_point()
			if u < Hen.ENTRY_U:
				var v := u / Hen.ENTRY_U
				p = hit.lerp(entry, v)
				p.y -= arc_b * 4.0 * v * (1.0 - v)
			else:
				p = entry.lerp(_hen._beak_point(), (u - Hen.ENTRY_U) / (1.0 - Hen.ENTRY_U))
			return p
		p = hit.lerp(_hen._beak_point(), u)
		p.y -= arc_b * 4.0 * u * (1.0 - u)
	return p


# ---------------------------------------------------------------- 閒著的小動作（2026-12-12）

func _hearts() -> int:
	return (_hen.fx as JuiceFx).heart_count()


func _test_alive() -> void:
	print("[35] 閒著的小動作（2026-12-12 Feel Alive）：眨眼、歪頭、摸摸冒愛心；一離開 idle 馬上收")
	_check(Hen.BLINK_SEC == 0.13 and Hen.BLINK_EVERY == [4.0, 9.0] and Hen.TILT_EVERY == [8.0, 16.0], "眨 0.13 秒、每 4–9 秒；歪頭每 8–16 秒")
	_check(Hen.TILT_DEG[0] >= 4.0 and Hen.TILT_DEG[1] <= 6.0 and Hen.TILT_HOLD == [1.0, 1.8], "歪 4–6 度、停 1.0–1.8 秒")
	await _make_hen()
	_hen.on_snapshot(2, 0.3)
	await _frames(3)
	var rig: HenRig = _hen._rig
	_check(_hen.has_rig() and _hen.state == "idle" and _hen.alive_ok(), "醒著閒著：可以做小動作")
	_check(rig.can_blink(), "Lv2 有自己的閉眼頭")
	await _frames(2)
	_check(_hen._blink_in >= 4.0 - 0.1 and _hen._blink_in <= 9.0 and _hen._tilt_in >= 4.0 - 0.1 and _hen._tilt_in <= 16.0, "排好時間（眨 %.1f、歪 %.1f 秒後）" % [_hen._blink_in, _hen._tilt_in])
	var other := Hen.new()
	_check(other._alive_rng.seed != _hen._alive_rng.seed, "每隻自己的亂數種子：不會一起眨")
	other.free()

	# 眨眼：0.13 秒閉眼的頭、再換回來；帽子不動
	var open_tex: Texture2D = rig._head.texture
	_hen._blink_in = 0.03
	var ok := await _wait(func() -> bool: return _hen.alive_blinking(), 0.5)
	_check(ok and rig._head.texture == rig._heads_sleep[2] and rig._head.texture != open_tex, "時間到：換閉眼的頭")
	_check(is_zero_approx(rig._neck.rotation) and _hen.state == "idle", "眨眼不動頭、還是 idle")
	var t := 0.0
	while _hen.alive_blinking() and t < 1.0:
		await process_frame
		t += _dt()
	_check(t >= 0.08 and t <= 0.2 and rig._head.texture == open_tex, "%.2f 秒後睜開（0.13）" % t)
	_check(_hen._blink_in >= 3.8 and _hen._blink_in <= 9.0, "下一次 4–9 秒後（%.1f）" % _hen._blink_in)

	# 歪頭：4–6 度以內、慢慢轉、停 1–1.8 秒、轉回正
	_hen._tilt_in = 0.03
	ok = await _wait(func() -> bool: return _hen.alive_tilting(), 0.5)
	_check(ok, "時間到：開始歪頭")
	var peak := 0.0
	var prev := rad_to_deg(rig._neck.rotation)
	var jump := 0.0
	t = 0.0
	while _hen.alive_tilting() and t < 4.0:
		await process_frame
		t += _dt()
		var d := rad_to_deg(rig._neck.rotation)
		jump = maxf(jump, absf(d - prev))
		prev = d
		peak = maxf(peak, absf(d))
	_check(peak >= 3.9 and peak <= 6.01, "歪到 %.1f 度（4–6）" % peak)
	_check(jump <= 0.6, "一格最多轉 %.2f 度：平順" % jump)
	_check(t >= 0.45 + 1.0 + 0.55 - 0.1 and t <= 0.45 + 1.8 + 0.55 + 0.1, "整個 %.2f 秒（進 0.45＋停 1.0–1.8＋回 0.55）" % t)
	_check(is_zero_approx(rig._neck.rotation) and _hen.state == "idle", "轉回正、還是 idle")
	_check(not rig.busy, "不佔 busy：硬幣來了照吃")
	for i in 40:   # 往上被夾住（肉垂不裂）
		rig.end_idle_tilt()
		rig.idle_tilt(-9.0, 0.01, 0.05, 0.01)
		await _frames(3)
		peak = maxf(0.0, -rad_to_deg(rig._neck.rotation))
		if peak > 0.0:
			break
	_check(peak <= HenRig.IDLE_TILT_UP_MAX + 0.01 and peak > 0.0, "往上最多 %.0f 度（%.1f）" % [HenRig.IDLE_TILT_UP_MAX, peak])
	rig.end_idle_tilt()
	_check(is_zero_approx(rig._neck.rotation) and not _hen.alive_tilting(), "end_idle_tilt()：馬上擺正")

	# 歪到一半、閉著眼時來硬幣：馬上收，吃的動作照常
	_hen._tilt_in = 0.01
	await _wait(func() -> bool: return _hen.alive_tilting(), 0.5)
	await _wait_sec(0.3)
	_hen._blink_in = 0.0
	_hen._blink_left = 0.0
	await _wait(func() -> bool: return _hen.alive_blinking(), 0.3)
	_check(_hen.alive_tilting() and _hen.alive_blinking() and not is_zero_approx(rig._neck.rotation), "歪著頭、閉著眼")
	var seen: Array = []
	_hen.state_changed.connect(func(st: String) -> void:
		if st == "eat":
			seen.append([_hen.alive_blinking(), _hen.alive_tilting(), rig._neck.rotation]))
	_hen.queue.feed(3)
	ok = await _wait(func() -> bool: return not seen.is_empty(), 2.0)
	_check(ok and seen[0][0] == false and seen[0][1] == false and is_zero_approx(seen[0][2]), "進 eat 那一刻：眼睛睜開、頭擺正（%s）" % str(seen))
	_check(not _hen.alive_ok(), "吃東西時不做小動作")
	ok = await _wait(func() -> bool: return _hen.state == "idle" and _hen.queue.is_empty(), 6.0)
	_check(ok and not _hen.alive_blinking() and not _hen.alive_tilting(), "吃完回 idle：乾乾淨淨")

	# 想事情、「?」：不眨不歪（抬頭想事情是 ponder 的事）
	_cfg.juice["think"] = "C"
	_hen._tilt_in = 0.01
	await _wait(func() -> bool: return _hen.alive_tilting(), 0.5)
	_hen.set_claude_state("busy")
	await _frames(2)
	_check(not _hen.alive_ok() and not _hen.alive_tilting() and not _hen.alive_blinking(), "Claude 在忙：歪頭收掉")
	await _wait_sec(0.3)
	_hen._blink_in = 0.0
	_hen._tilt_in = 0.0
	await _wait_sec(0.4)
	_check(not _hen.alive_blinking() and not _hen.alive_tilting(), "想事情時不眨不歪")
	_hen.set_claude_state("waiting")
	await _wait_sec(0.4)
	_check(_hen.think_mode() == "ask" and not _hen.alive_ok() and not _hen.alive_blinking() and not _hen.alive_tilting(), "「?」等你：不眨不歪")
	_hen.set_claude_state("idle")
	ok = await _wait(func() -> bool: return _hen.think_mode() == "" and _hen.alive_ok(), 4.0)
	_check(ok, "Claude 閒下來、泡泡收了：又可以了")
	await _wait(func() -> bool: return rig.head_at_rest(), 2.0)

	# 睡著：馬上收，睡著不眨不歪、摸也不理
	_hen._tilt_in = 0.01
	await _wait(func() -> bool: return _hen.alive_tilting(), 0.5)
	_hen._blink_in = 0.0
	await _wait(func() -> bool: return _hen.alive_blinking(), 0.3)
	_hen.set_nap("limit", true)
	_check(_hen.state == "sleep" and not _hen.alive_blinking() and not _hen.alive_tilting() and is_zero_approx(rig._neck.rotation), "睡著：眨眼、歪頭馬上收")
	_check(rig._head.texture == rig._heads_sleep[2], "睡著的頭是閉眼的")
	_hen._blink_in = 0.0
	_hen._tilt_in = 0.0
	await _wait_sec(0.4)
	_check(not _hen.alive_blinking() and not _hen.alive_tilting() and rig._head.texture == rig._heads_sleep[2], "睡著不眨不歪")
	var n0 := _hearts()
	_check(not _hen.pet() and _hearts() == n0, "睡著：摸她不理、不冒愛心")
	_hen.set_nap("limit", false)
	ok = await _wait(func() -> bool: return _hen.state == "idle", 2.0)
	_check(ok and rig._head.texture == rig._heads[2], "醒來：睜眼")

	# 走去別的窩（HenWalkSwap）：收掉、不演
	_hen._tilt_in = 0.01
	await _wait(func() -> bool: return _hen.alive_tilting(), 0.5)
	_hen.set_walk_hidden(true)
	_check(not _hen.alive_tilting() and is_zero_approx(rig._neck.rotation) and not _hen.alive_ok() and not _hen.pet(), "走去別的窩：馬上收、不演、摸不到")
	_hen.set_walk_hidden(false)

	# 升級演出：馬上收
	_hen._tilt_in = 0.01
	await _wait(func() -> bool: return _hen.alive_tilting(), 0.5)
	_hen._blink_in = 0.0
	await _wait(func() -> bool: return _hen.alive_blinking(), 0.3)
	var at_show: Array = []
	_hen.state_changed.connect(func(st: String) -> void:
		if st == "level_up":
			at_show.append(_hen.alive_blinking() or _hen.alive_tilting()))
	_hen.on_fatness(3, 0.6)
	ok = await _wait(func() -> bool: return not at_show.is_empty(), 2.0)
	_check(ok and at_show[0] == false, "升級演出一開始：眨眼、歪頭都收了")
	_check(not _hen.pet(), "演出中摸她不理")
	_hen._blink_in = 0.0
	await _frames(5)
	_check(not _hen.alive_blinking(), "演出中不眨")
	ok = await _wait(func() -> bool: return _hen.state == "idle" and _hen.shown_level() == 3, 10.0)
	_check(ok, "升到 Lv3、回 idle")
	await _wait(func() -> bool: return rig.head_at_rest(), 2.0)
	_at_rest("升級後")

	# 摸摸：愛心往上飄、淡掉、自己收；瞇眼、小彈一下、落回坐點
	await _wait(func() -> bool: return _hen.alive_ok(), 2.0)
	n0 = _hearts()
	var rest_y := _hen.position.y
	_check(_hen.pet(), "閒著摸她：有反應")
	_check(_hearts() == n0 + 1, "冒一顆愛心")
	var heart: Node2D = null
	for c in _hen.fx.get_children():
		if c is JuiceFx.Heart:
			heart = c
	var y0 := heart.position.y
	_check(absf(heart.position.x - _hen.head_point().x) <= 8.0 and y0 <= _hen.head_point().y, "在頭頂上方")
	_check(_hen.alive_blinking(), "開心瞇眼")
	_check(not _hen.pet() or _hearts() == n0 + 1, "連點太快：不疊一堆愛心")
	await _wait_sec(0.08)
	_check(_hen.position.y < rest_y - 2.0, "小彈一下（%.1f px）" % (rest_y - _hen.position.y))
	await _wait_sec(0.4)
	_check(is_instance_valid(heart) and heart.position.y < y0 - 12.0, "愛心往上飄（%.0f px）" % (y0 - heart.position.y))
	_check(not _hen.alive_blinking() and rig._head.texture == rig._heads[3], "瞇完睜開")
	await _wait_sec(0.25)
	_check(is_instance_valid(heart) and heart.modulate.a < 0.7, "愛心淡掉中（%.2f）" % (heart.modulate.a if is_instance_valid(heart) else -1.0))
	await _wait_sec(0.5)
	_check(_hearts() == n0, "愛心飄完自己收")
	_check(_hen.position.is_equal_approx(_hen._rest_pos()) and is_zero_approx(_hen.rotation) and is_zero_approx(rig._neck.rotation), "摸完：落回坐點、頭擺正")
	# 吃東西時摸：只冒愛心，不搶頭、不彈
	_hen.queue.feed(4)
	await _wait(func() -> bool: return _hen.state == "eat", 2.0)
	n0 = _hearts()
	_check(_hen.pet() and _hearts() == n0 + 1 and not _hen.alive_blinking(), "吃東西時摸：只冒愛心、不瞇眼")
	ok = await _wait(func() -> bool: return _hen.state == "idle" and _hen.queue.is_empty(), 6.0)
	_check(ok, "照樣吃完")
	# 沒有特效層（測試、極簡）：不出錯
	var keep: JuiceFx = _hen.fx
	_hen.fx = null
	await _wait_sec(0.2)
	_check(_hen.pet(), "沒有特效層：摸她不出錯")
	_hen.fx = keep
	await _wait_sec(1.2)
	_world.queue_free()
	_world = null
	await process_frame
