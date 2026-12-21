extends SceneTree
## 照用量排左右（2026-12-09 David）headless 測試：主視窗永遠最右，換的是「主視窗跟哪個帳號」。
##   godot --headless --path godot -s res://tests/test_usage_order.gd
## 全部在暫存目錄（同 test_agents）：兩個假的 Codex 資料夾（.codex = Codex A、.codex2 = Codex B），Claude 關掉（不打端點）。
## [1] 開場：A 55%、B 30% → 主視窗跟 A
## [2] B 變 80%、沒人做完事：不換（不輪詢）
## [3] B 做完一件事：雞走過去（或滑完）主視窗改跟 B（%、胖瘦直接帶過去，不蓋被子），旁邊那隻變成 A（也直接帶過去）
## [4] A 81%（只多 1）做完事：不換
## [5] 正在拖：先不換，放開後一秒內補換
## [6] 「回到右下角」：不用等做完事，馬上照 % 重排（不滑）
## [7] 少一隻、多一隻：照 % 排
## [8] Claude 住旁邊的視窗：專屬的東西跟著她；[9] 換視窗時連吃不斷
## [10]–[15] 雞自己走過去（2026-12-10）：走路圖四級都在、面向走的方向、窩不動、走的時候照吃連吃不斷、被打斷收乾淨、
##   [14] 小馬／白兔／章魚用自己的走路圖走（可以跟雞混著走）、沒有走路圖的角色包退回整排滑；
##   寵物穿在帳號上（2026-12-10 per-hen-outfits）：走到另一個窩之後還是牠（牠的家也跟過去），不會留在右邊
## [16] 走到一半窩「噗」一下變成走過來那隻的家（2026-12-11 NestMorph）：家不一樣才變、坐下之前變完、家一樣不動、被打斷收乾淨
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。

var _fails := 0
var _tmp := ""
var _env := {}


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	_run()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _until(cond: Callable, sec: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await process_frame
	return cond.call()


static func _day_dir(home: String, unix: float) -> String:
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var d := Time.get_date_dict_from_unix_time(int(unix) + bias)
	return home.path_join("sessions/%04d/%02d/%02d" % [d.year, d.month, d.day])


static func _iso(unix: float) -> String:
	return Time.get_datetime_string_from_unix_time(int(unix)) + ".000Z"


static func _tc(total: int, pct: float) -> String:
	var now := Time.get_unix_time_from_system()
	var info := {"total_token_usage": {"total_tokens": total}, "last_token_usage": {"total_tokens": 100}}
	var limits := {"limit_id": "codex", "primary": {"used_percent": pct, "window_minutes": 300, "resets_at": int(now + 3600)},
		"secondary": {"used_percent": 12.0, "window_minutes": 10080, "resets_at": int(now + 86400 * 3)}}
	return JSON.stringify({"timestamp": _iso(now), "type": "event_msg", "payload": {"type": "token_count", "info": info, "rate_limits": limits}})


static func _append(path: String, lines: Array) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f: FileAccess
	if FileAccess.file_exists(path):
		f = FileAccess.open(path, FileAccess.READ_WRITE)
		f.seek_end()
	else:
		f = FileAccess.open(path, FileAccess.WRITE)
	for l in lines:
		f.store_string(String(l) + "\n")
	f.close()


func _new_rollout(dir: String, pct: float) -> String:
	var now := Time.get_unix_time_from_system()
	var p := _day_dir(dir, now).path_join("rollout-t.jsonl")
	_append(p, [JSON.stringify({"timestamp": _iso(now - 60), "type": "session_meta", "payload": {"id": "t", "timestamp": _iso(now - 60)}}), _tc(1000, pct)])
	return p


func _run() -> void:
	_tmp = OS.get_user_data_dir().path_join("test_usage_order")
	if DirAccess.dir_exists_absolute(_tmp):
		OS.move_to_trash(_tmp)
	DirAccess.make_dir_recursive_absolute(_tmp)
	for k in ["HOME", "USERPROFILE", "CLAUDE_CONFIG_DIR", "CODEX_HOME", "GROK_HOME", "ANTIGRAVITY_HOME"]:
		_env[k] = OS.get_environment(k)
	var home := _tmp.path_join("home")
	DirAccess.make_dir_recursive_absolute(home)
	OS.set_environment("HOME", home)
	OS.set_environment("USERPROFILE", home)
	OS.set_environment("CLAUDE_CONFIG_DIR", home.path_join(".claude"))
	OS.set_environment("CODEX_HOME", home.path_join(".codex"))
	OS.set_environment("GROK_HOME", home.path_join(".grok"))
	OS.set_environment("ANTIGRAVITY_HOME", home.path_join(".gemini/antigravity"))
	await _test(home)
	for k in _env:
		if String(_env[k]) == "":
			OS.unset_environment(k)
		else:
			OS.set_environment(k, _env[k])
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


func _test(home: String) -> void:
	var ra := _new_rollout(home.path_join(".codex"), 55.0)
	var rb := _new_rollout(home.path_join(".codex2"), 30.0)
	AppConfig._data_arg = _tmp.path_join("data")
	DirAccess.make_dir_recursive_absolute(AppConfig._data_arg)
	var f := FileAccess.open(AppConfig._data_arg.path_join("window.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"agents": {"claude": false, "codex": true}, "agents_picked": true, "hen_count": {"codex": 2}}))
	f.close()
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(main)
	await _wait(0.3)
	current_scene = main   # 真的在玩
	main._sync_coops()

	print("[1] 開場")
	_check(main._coops.size() == 1, "兩隻 Codex：主視窗一隻、旁邊一隻")
	if main._coops.size() != 1:
		return
	var a_id := String(main._main_acct.id)
	var b_id := String(main._coops[0].account.id)
	var ready: bool = await _until(func(): return main._session_live and main._coops[0]._meter and not main._parked, 6.0)   # 開場搬進畫面（_unpark）也會照 % 排一次：等它過了
	_check(ready and is_equal_approx(main.usage_pct(), 55.0) and is_equal_approx(main._coops[0].usage_pct(), 30.0), "A 55%（主視窗）、B 30%")
	_check(main._slide.is_empty() and String(main._main_acct.id) == a_id, "A 比較多：不換")

	print("[2] B 80%，沒人做完事")
	_append(rb, [_tc(2000, 80.0)])
	await _until(func(): return main._coops[0].usage_pct() > 79.0, 4.0)
	await _wait(1.5)
	_check(is_equal_approx(main._coops[0].usage_pct(), 80.0) and main._slide.is_empty() and String(main._main_acct.id) == a_id and not main._order_pending,
		"% 變了但沒人做完事：不換、也沒在輪詢")

	print("[3] B 做完一件事")
	var b_coop: CoopHen = main._coops[0]
	b_coop._on_state("busy")
	_check(main._slide.is_empty(), "還在忙：不換")
	b_coop._on_state("idle")
	_check(not main._slide.is_empty(), "做完：開始滑")
	await _until(func(): return main._slide.is_empty(), 3.0)
	_check(String(main._main_acct.id) == b_id and main._alt is CodexUsage, "滑完：主視窗改跟 B")
	_check(main._session_live and is_equal_approx(main._session_pct, 80.0) and main._session_wait == null and main.hen.visible and main._bed == null,
		"主視窗：80% 直接帶過來，不蓋被子")
	_check(main.hen.level == main.cfg.fatness_level_for(0.8), "主視窗的雞胖到 80%% 那一級（第 %d 級）" % main.hen.level)
	_check(main._usage_bar.title == "Codex B", "主視窗血條寫「Codex B」（%s）" % main._usage_bar.title)
	_check(main._coops.size() == 1 and String(main._coops[0].account.id) == a_id, "旁邊那隻變成 A")
	var a_coop: CoopHen = main._coops[0]
	_check(a_coop._meter and a_coop._awake and a_coop._bed == null and is_equal_approx(a_coop.usage_pct(), 55.0) and a_coop.hen.level == main.cfg.fatness_level_for(0.55),
		"旁邊那隻：55% 直接帶過來，不蓋被子")
	_check(main._usage_rank == [b_id, a_id], "順序記下來（B、A）")
	await _wait(1.0)   # 真的資料接上
	_check(is_equal_approx(main._session_pct, 80.0) and is_equal_approx(a_coop.usage_pct(), 55.0), "真的資料接上後還是 80 / 55")

	print("[4] A 81%（只多 1）")
	_append(ra, [_tc(3000, 81.0)])
	await _until(func(): return a_coop.usage_pct() > 80.5, 4.0)
	a_coop._on_state("busy")
	a_coop._on_state("idle")
	_check(main._slide.is_empty() and String(main._main_acct.id) == b_id, "只多 1（不到 %.0f）：不換" % main.ORDER_MARGIN)

	print("[5] 正在拖")
	main._dragging = true
	_append(ra, [_tc(4000, 95.0)])   # [4] 做完事後的下一筆 %：會再看一次
	await _until(func(): return a_coop.usage_pct() > 94.0, 4.0)
	_check(main._slide.is_empty() and main._order_pending and String(main._main_acct.id) == b_id, "正在拖：先不換，記著")
	main._dragging = false
	var swapped: bool = await _until(func(): return String(main._main_acct.id) == a_id and main._slide.is_empty(), 4.0)
	_check(swapped and not main._order_pending and is_equal_approx(main._session_pct, 95.0), "放開後補換：主視窗跟回 A（95%）")

	print("[6] 回到右下角")
	_append(rb, [_tc(5000, 99.0)])
	await _until(func(): return main._coops[0].usage_pct() > 98.0, 4.0)
	_check(String(main._main_acct.id) == a_id, "B 99% 但沒人做完事：還沒換")
	main._place_window_bottom_right()
	_check(String(main._main_acct.id) == b_id and main._slide.is_empty() and is_equal_approx(main._session_pct, 99.0) and String(main._coops[0].account.id) == a_id,
		"回到右下角：馬上照 % 排（主視窗跟 B，不滑）")

	print("[7] 少一隻、多一隻")
	main.cfg.hen_count["codex"] = 1
	main._sync_coops()
	_check(main._coops.is_empty() and String(main._main_acct.id) == a_id, "Codex 改成 1 隻（剩 A）：主視窗跟 A")
	await _until(func(): return main._session_live, 4.0)
	main.cfg.hen_count["codex"] = 2
	main._sync_coops()
	_check(main._coops.size() == 1 and String(main._main_acct.id) == a_id and String(main._coops[0].account.id) == b_id, "加回 B：還沒有 %，先排左邊")
	var back: bool = await _until(func(): return String(main._main_acct.id) == b_id and main._slide.is_empty(), 5.0)
	_check(back and is_equal_approx(main._session_pct, 99.0), "B 第一筆 %（99）進來：自己換到最右")

	print("[8] Claude 住旁邊的視窗：專屬的東西跟著她")
	DirAccess.make_dir_recursive_absolute(home.path_join(".claude/projects"))
	main.cfg.agents["claude"] = true
	main.cfg.weekly[SessionUsage.WEEKLY_FABLE] = true
	main._accounts = Accounts.list(main.cfg)
	main._sync_coops()
	var side: CoopHen = main._claude_side
	_check(side != null and String(main._main_acct.id) == b_id and main._alt != null and main._claude_here(), "加了 Claude（還沒有 %）：住旁邊，主視窗還是跟 B")
	if side == null:
		return
	if main._feed != null and main._feed.offers_changed.is_connected(main._on_offers):
		main._feed.offers_changed.disconnect(main._on_offers)
	var now := Time.get_unix_time_from_system()
	main._on_offers([{"id": "test-full", "kind": "full", "count": 1, "starts_at": now - 3600.0, "ends_at": now + 86400.0 * 5.0, "plans": []}])
	_check(not main._ticket.is_empty() and main._ticket_prop != null and main._ticket_host == side and main._ticket_prop.get_parent() == side.world,
		"免費重置券插在 Claude 那隻的窩（不在主視窗）")
	_check(not main._ticket_at(main._ticket_prop.position) and side.extra_hit.call(main._ticket_prop.position), "點得到的是 Claude 那個視窗的券")
	side.extra_pressed.emit()
	_check(main._ticket_tip != null and main._ticket_tip.visible and main._ticket_tip.get_parent() == side, "點券：氣泡開在 Claude 那個視窗")
	main._close_ticket_tip()
	var su: SessionUsage = side.usage._usage
	su.weekly_updated.emit(SessionUsage.WEEKLY_FABLE, 40.0, now + 86400.0)
	_check(side._fable_bar.visible and is_equal_approx(float(side._fable.pct), 40.0), "Fable 細條出在 Claude 那隻")
	su.updated.emit(20.0, now + 3600.0)
	_check(is_equal_approx(main._auto._session_pct, 20.0), "自動繼續照樣收到 Claude 的 session %")
	_check(is_equal_approx(main._session_pct, 99.0), "主視窗（Codex B）的 % 不受影響")
	side.hen.set_claude_state("waiting")
	var jumped := [0]
	side.ask_clicked.connect(func(): jumped[0] += 1)
	side.ask_clicked.emit()
	_check(jumped[0] == 1 and side.ask_clicked.is_connected(main._jump_to_waiting), "點「?」的 Claude 那隻：接到 Main._jump_to_waiting")
	side.hen.set_claude_state("idle")
	# Claude 的 % 變最高 → 回到右下角重排：她搬回主視窗，券、Fable 跟著回主視窗
	side._on_limits({"pct": 99.8, "resets_at": now + 3600.0, "minutes": 300}, {"pct": 30.0, "resets_at": now + 86400.0, "minutes": 10080}, false)
	main._place_window_bottom_right()
	_check(main._alt == null and bool(main._main_acct.get("main", false)) and main._claude_side == null, "Claude % 最高：搬回主視窗")
	_check(main._ticket_prop != null and main._ticket_host == main and main._ticket_prop.get_parent() == main.world, "券跟著回主視窗的窩")
	_check(main._session_live and is_equal_approx(main._session_pct, 99.8), "主視窗：Claude 的 99.8% 直接帶過來")
	_check(is_equal_approx(float(main._weekly[SessionUsage.WEEKLY_FABLE].get("pct", -1.0)), 40.0), "Fable 40% 帶回主視窗那格")
	_check(main._coops.size() == 2 and main._coops.all(func(c): return c.extra_hit.is_null() or not c.extra_hit.call(main._ticket_prop.position)), "旁邊兩隻 Codex 沒有券")

	print("[9] 換視窗時連吃不斷")
	var c0: CoopHen = main._coops[0]
	c0._on_state("busy")
	for i in 8:
		c0._combo.bite()
	var n0: int = c0._combo.count
	var id0 := String(c0.account.id)
	c0._on_limits({"pct": 100.0, "resets_at": now + 3600.0, "minutes": 300}, {}, false)
	main._place_window_bottom_right()
	_check(String(main._main_acct.id) == id0 and main._combo.count == n0 and n0 == 8 and main.hen.claude_working(), "忙到一半換到主視窗：連吃 ×%d 帶過來、還在忙" % main._combo.count)
	var cl: CoopHen = main._claude_side
	_check(cl != null and cl._combo.count == 0 and main._ticket_host == cl, "Claude 那隻搬去旁邊：券又跟過去、她自己的連吃是 0")
	await _test_walk(main)
	main.queue_free()
	await _wait(0.2)
	_check(true, "走到一半關遊戲：沒有出錯")


## 等隊伍裡每隻都走得了（變胖的演出演完）。
func _walkable(main: Node) -> bool:
	return await _until(func(): return main._slide.is_empty() and main._line().all(func(m): return m.hen.can_walk()), 8.0)


func _spots(main: Node) -> Array:
	return main._line().map(func(m): return main._m_pos(m))


## 雞自己走過去（2026-12-10 Boss 交接單 hen-walk-swap）：窩不動、面向走的方向、走的時候照吃、被打斷收乾淨、角色包退回整排滑。
func _test_walk(main: Node) -> void:
	print("[10] 走路的圖")
	var art: Dictionary = HenWalkSwap.load_art(main.cfg.hen_dir)
	_check(not art.is_empty(), "hen_walk_lv1..4.png + hen_walk.json 讀得到")
	if art.is_empty():
		return
	for lv in range(1, 5):
		var w: Dictionary = art.walk[lv]
		var tex: Texture2D = w.tex
		_check(tex.get_width() == 4 * Hen.CELL and tex.get_height() == Hen.CELL and int(w.frames) == 4 and float(w.scale) > 0.9 and float(w.scale) < 1.25,
			"Lv%d 走路圖：4 格 × %d（%d×%d）、遊戲裡再放大 %.3f" % [lv, Hen.CELL, tex.get_width(), tex.get_height(), float(w.scale)])
	var ss: Dictionary = art.stand_sit
	_check(not ss.is_empty() and ss.tex.get_width() == 2 * Hen.CELL and ss.tex.get_height() == Hen.CELL, "Lv1 站起來／坐下去：2 格 × %d" % Hen.CELL)

	print("[11] 面向走的方向")
	var base := {"line_from": Vector2(100, 400), "line_to": Vector2(300, 400), "from": Vector2(100, 396), "to": Vector2(300, 398), "px": 0.75, "level": 2, "walk_frames": 4}
	var right := base.duplicate()
	var left := base.duplicate()
	left.merge({"line_from": base.line_to, "line_to": base.line_from, "from": base.to, "to": base.from}, true)
	var mid := HenWalkSwap.STAND_SEC + HenWalkSwap.WALK_SEC * 0.5
	var pr: Dictionary = HenWalkSwap.pose(right, mid)
	var pl: Dictionary = HenWalkSwap.pose(left, mid)
	_check(pr.beat == "walk" and not pr.flip and absf(pr.pos.x - 200.0) < 1.0, "往右走：不翻面（原圖面向右）、走到一半在中間")
	_check(pl.beat == "walk" and pl.flip and absf(pl.pos.x - 200.0) < 1.0, "往左走：翻面")
	_check(HenWalkSwap.pose(right, 0.0).flip and HenWalkSwap.pose(right, 0.0).pos == right.from, "一開始：坐著的樣子（面向左、在原本的窩）")
	var end: Dictionary = HenWalkSwap.pose(right, HenWalkSwap.TOTAL)
	_check(end.beat == "sit" and end.flip and end.pos == right.to, "最後：到新的窩、轉回面向左")
	var frames := {}
	for i in 40:
		frames[int(HenWalkSwap.pose(right, HenWalkSwap.STAND_SEC + HenWalkSwap.WALK_SEC * i / 40.0).frame)] = true
	_check(frames.size() == 4, "走的時候四格都輪到")
	_check(is_equal_approx(HenWalkSwap.TOTAL, 1.0), "三拍一共 1 秒")

	print("[12] 走過去：窩不動、照吃、連吃不斷")
	await _wait(1.5)   # [9] 剛換過視窗：等真的資料接上（主視窗的額度一更新會重排大小、把換到一半的直接到位）
	_check(await _walkable(main), "每隻都走得了")
	var line: Array = main._line()
	var mover: CoopHen = line[1]
	var mover_id := String(mover.account.id)
	var old_main := String(main._main_acct.id)
	mover._on_state("busy")
	for i in 5:
		mover._combo.bite()
	var spots := _spots(main)
	main._start_slide([line[1], line[0], line[2]])
	var walk: HenWalkSwap = main._walk
	_check(walk != null and walk.walker_count() == 2 and not main._slide.is_empty(), "只有換位置的兩隻走（第三隻不動）")
	if walk == null:
		return
	await _until(func(): return not is_instance_valid(walk) or walk.elapsed() > HenWalkSwap.STAND_SEC + 0.2, 2.0)
	_check(is_instance_valid(walk) and walk.walker_pose(0).beat == "walk", "走到一半")
	_check(_spots(main) == spots, "視窗（窩、血條）都沒動")
	_check(main.hen.walk_hidden() and mover.hen.walk_hidden() and not line[2].hen.walk_hidden() and main.hen.visible and mover.hen.visible,
		"窩裡那兩隻只藏 rig（硬幣還看得到）、第三隻照舊")
	var p0: Dictionary = walk.walker_pose(0)   # 旁邊那隻往右走到主視窗
	var p1: Dictionary = walk.walker_pose(1)   # 主視窗那隻往左走
	_check(not p0.flip and p1.flip, "往右的不翻面、往左的翻面")
	_check(walk._walkers[0].s.z_index > walk._walkers[1].s.z_index, "往右走的（% 高的）畫在前面")
	var count0: int = mover._count_total
	mover._on_tokens(main.cfg.tokens_per_count * 3)
	for i in 3:
		mover._combo.bite()
	var fed: int = mover._combo.count   # 5 + 3 口；那 3 枚真的飛進來被吃掉的也算（走的時候沒停）
	_check(mover._count_total == count0 + 3 and fed >= 8 and mover.hen.claude_working() and not mover.hen.queue.is_empty() or mover.hen.state == "eat",
		"走的時候照吃：+3 枚排進去吃、連吃 ×%d" % fed)
	await _until(func(): return main._slide.is_empty(), 3.0)
	_check(main._walk == null and not is_instance_valid(walk) or walk.is_queued_for_deletion(), "走完：走路的視窗關了")
	_check(String(main._main_acct.id) == mover_id and main._combo.count >= fed and main.hen.claude_working(), "主視窗改跟走過來的那隻：連吃 ×%d 沒斷、還在忙" % main._combo.count)
	_check(String(main._coops[0].account.id) == old_main, "原本主視窗那個帳號換到旁邊")
	_check(main._line().all(func(m): return not m.hen.walk_hidden()), "窩裡的雞都出來了")
	main.hen.set_claude_state("idle")

	print("[13] 走到一半被打斷")
	_check(await _walkable(main), "每隻都走得了")
	line = main._line()
	main._start_slide([line[1], line[0], line[2]])
	walk = main._walk
	await _wait(0.3)
	_check(walk != null and is_instance_valid(walk) and main.hen.walk_hidden(), "走到一半")
	main._apply_zoom(main.cfg.zoom)   # 改大小：先到位
	_check(main._walk == null and main._slide.is_empty() and main._line().all(func(m): return not m.hen.walk_hidden()), "改大小：走路的視窗收掉、雞都出來、順序定下來")
	_check(await _walkable(main), "每隻都走得了")
	line = main._line()
	var want_main := String(line[1].account.id)
	main._start_slide([line[1], line[0], line[2]])
	await _wait(0.2)
	main._sync_coops()   # 開關哪一家、多了帳號
	_check(main._walk == null and main._slide.is_empty() and String(main._main_acct.id) == want_main and main._line().all(func(m): return not m.hen.walk_hidden()),
		"雞有變（_sync_coops）：先到位再排")
	_check(await _walkable(main), "每隻都走得了")
	line = main._line()
	main._start_slide([line[1], line[0], line[2]])
	await _wait(0.2)
	main._dragging = true
	await _until(func(): return main._slide.is_empty(), 1.0)
	main._dragging = false
	_check(main._walk == null and main._slide.is_empty(), "走到一半被拖：直接到位")

	print("[14] 角色包：小馬、白兔、章魚、小綿羊、小鴨鴨、水豚、小飛龍有走路圖（自己走）；沒有走路圖的角色包照舊整排滑")
	for id in ["pony", "bunny", "inkbox", "sheep", "duck", "capybara", "dragon", "bot", "axolotl", "corgi"]:
		var dir: String = main.cfg.characters_dir + id + "/"
		var pack: Dictionary = HenWalkSwap.load_art(dir, true)
		var good := not pack.is_empty() and bool(pack.pack) and (pack.stand_sit as Dictionary).is_empty()
		for lv in range(1, 5):
			if not good:
				break
			var pw: Dictionary = pack.walk[lv]
			good = pw.tex.get_width() == 4 * Hen.CELL and pw.tex.get_height() == Hen.CELL and int(pw.frames) == 4 \
				and float(pw.scale) > 0.7 and float(pw.scale) < 1.5 and int(pack.stand_frame) < 4
		_check(good, "%s：walk.json + walk_lv1..4.png 讀得到（4 格 × %d、沒有 stand_sit、scale 合理）" % [id, Hen.CELL])
		_check(HenWalkSwap.has_art(dir, true) and not HenWalkSwap.has_art(dir), "%s：has_art 認角色包的檔名（不是 hen_walk）" % id)
		var inv: Inventory = main.source.inventory
		var pet: Dictionary = main.source.prizes.by_id["char_" + id]
		var pet_acct := String(main._main_acct.id)   # 這個帳號養這隻寵物（現在住主視窗）
		var other_acct := String(main._coops[0].account.id)
		inv.items[String(pet.id)] = 1
		_check(inv.equip("character", pet, pet_acct) and inv.outfit_of(other_acct).character == "", "%s 穿在主視窗那個帳號上（旁邊那個帳號還是母雞）" % id)
		main._apply_outfit_of(pet_acct, "none")
		_check(await _walkable(main), "每隻都走得了")
		_check(main.hen.character_dir() == dir and main.hen.can_walk(), "主視窗那隻換成 %s：走得了" % id)
		line = main._line()
		var spots14 := _spots(main)
		main._start_slide([line[1], line[0], line[2]])
		var pw_walk: HenWalkSwap = main._walk
		_check(pw_walk != null and pw_walk.walker_count() == 2 and _spots(main) == spots14, "%s 跟雞換位置：開走路的視窗、視窗不動" % id)
		if pw_walk != null:
			var hen_w: Dictionary = pw_walk._walkers[0]    # 旁邊的雞往右走
			var pack_w: Dictionary = pw_walk._walkers[1]   # 主視窗的角色包往左走
			var lvp: int = pack_w.level
			_check(bool(pack_w.pack) and pack_w.walk == pack.walk[lvp].tex and is_equal_approx(float(pack_w.scale), float(pack.walk[lvp].scale)) and pack_w.sit == null,
				"%s 用自己的走路圖（Lv%d × %.3f）、站起來用走路圖第 %d 格" % [id, lvp, float(pack_w.scale), int(pack_w.stand_frame)])
			_check(HenWalkSwap.pose(pack_w, 0.0).frame == int(pack.stand_frame) and not HenWalkSwap.pose(pack_w, 0.0).sit, "%s 站起來：stand_frame 那格" % id)
			_check((pack_w.s as Sprite2D).material == null, "%s 不套羽毛換色" % id)
			_check(not bool(hen_w.pack) and hen_w.walk == art.walk[int(hen_w.level)].tex, "一起走的雞還是用 hen_walk")
			_check(main._walk_arts.has(dir) and main._walk_arts.has(main.cfg.hen_dir), "走路圖照資料夾記著（_walk_arts）")
		await _until(func(): return main._slide.is_empty(), 3.0)
		_check(main._walk == null and main._line().all(func(m): return not m.hen.walk_hidden()), "%s 走完：視窗關了、都出來了" % id)
		# 混著寵物換位置：寵物跟著帳號走到左邊的窩，主視窗（右邊）換成另一個帳號的母雞——不會又變回右邊那隻
		var moved: Array = main._coops.filter(func(c): return String(c.account.id) == pet_acct)
		_check(String(main._main_acct.id) == other_acct and main.hen.character_dir() == "" and main.nest.texture.resource_path.begins_with(main.cfg.hen_dir),
			"%s 走完：主視窗（右邊）改跟另一個帳號，是母雞、雞的窩" % id)
		_check(moved.size() == 1 and moved[0].hen.character_dir() == dir and moved[0] == main._coops[0], "%s 跟著牠的帳號到左邊的窩" % id)
		if moved.size() == 1 and ResourceLoader.exists(dir + "nest.png"):
			_check(moved[0].nest.texture.resource_path.begins_with(dir) and moved[0].nest_front.texture.resource_path.begins_with(dir), "%s 的家也跟過去" % id)
		await _wait(1.2)   # 真的資料接上、每秒的檢查都跑過
		moved = main._coops.filter(func(c): return String(c.account.id) == pet_acct)
		_check(main.hen.character_dir() == "" and moved.size() == 1 and moved[0].hen.character_dir() == dir and inv.outfit_of(pet_acct).character == String(pet.id),
			"過一秒還是這樣：%s 沒有跳回右邊" % id)
		inv.unequip("character", pet_acct)
		main._apply_outfit_of(pet_acct, "none")
		_check(moved.size() == 1 and moved[0].hen.character_dir() == "", "%s 的帳號換回母雞" % id)
	var feathered := {"level": 1, "px": 0.75, "feather": Color(0.9, 0.5, 0.2, 1.0), "from": Vector2(100, 396), "to": Vector2(300, 398),
		"line_from": Vector2(100, 400), "line_to": Vector2(300, 400)}
	var pony_art: Dictionary = HenWalkSwap.load_art(main.cfg.characters_dir + "pony/", true)
	var mixed := HenWalkSwap.new()
	var with_pack := feathered.duplicate()
	with_pack.art = pony_art
	mixed.setup([feathered, with_pack], art)
	_check(mixed._walkers[0].s.material != null and mixed._walkers[1].s.material == null and mixed._walkers[0].walk != mixed._walkers[1].walk,
		"混著走：雞套羽毛換色、角色包不套，各用各的圖")
	mixed.free()

	var bare: String = main.cfg.characters_dir + "ian_hen/"   # 有 rig、沒有走路圖（原本用 test_hen：那包不進 git，別的工作資料夾沒有）
	_check(HenWalkSwap.load_art(bare, true).is_empty() and not HenWalkSwap.has_art(bare, true), "ian_hen：沒有走路圖")
	var bare_inv: Inventory = main.source.inventory
	var bare_acct := String(main._main_acct.id)
	var bare_item := {"id": "char_ian_hen", "name": "Ian 的雞", "rarity": "common", "type": "character", "dir": "ian_hen", "image": "char_ian_hen.png"}
	main.source.prizes.items.append(bare_item)   # 2026-12-13：Ian 的雞不在 prizes.json 了（圖還在），測試自己加回目錄
	main.source.prizes.by_id["char_ian_hen"] = bare_item
	bare_inv.items["char_ian_hen"] = 1
	bare_inv.equip("character", bare_item, bare_acct)
	main._apply_outfit_of(bare_acct, "none")
	_check(await _until(func(): return main._slide.is_empty() and main._line().all(func(m): return m == main or m.hen.can_walk()), 8.0), "其他隻都走得了")
	_check(main.hen.character_dir() == bare and not main.hen.can_walk(), "主視窗那隻換成沒有走路圖的角色包：走不了")
	line = main._line()
	var c1: CoopHen = line[1]
	await _until(func(): return c1._drawn, 2.0)
	var at := c1.spot()
	main._start_slide([line[1], line[0], line[2]])
	_check(main._walk == null and not main._slide.is_empty() and not main.hen.walk_hidden() and not c1.hen.walk_hidden(), "沒開走路的視窗：整排滑")
	await _wait(0.25)
	_check(not main._slide.is_empty() and is_instance_valid(c1) and c1.spot() != at, "視窗真的在滑")
	await _until(func(): return main._slide.is_empty(), 3.0)
	_check(main._slide.is_empty() and main._walk == null, "滑完")
	_check(main.hen.character_dir() == "" and main._coops[0].hen.character_dir() == bare and String(main._coops[0].account.id) == bare_acct,
		"整排滑完也一樣：寵物跟著帳號到左邊")
	bare_inv.unequip("character", bare_acct)
	main._apply_outfit_of(bare_acct, "none")
	main.walk_swap = false
	_check(await _walkable(main), "每隻都走得了")
	line = main._line()
	main._start_slide([line[1], line[0], line[2]])
	_check(main._walk == null and not main._slide.is_empty(), "walk_swap 關掉：整排滑")
	await _until(func(): return main._slide.is_empty(), 3.0)
	main.walk_swap = true

	await _test_nest_morph(main)

	print("[15b] 走到一半另一隻的 % 進來：走完不會漏掉，接著換回正確順序")
	_check(await _walkable(main), "每隻都走得了")
	line = main._line()
	var mid_id := String(line[0]._acct_id(line[0])) if line[0] == main else String(line[0].account.id)
	var other_id := String(line[1].account.id)
	main._start_slide([line[1], line[0], line[2]])
	await _wait(0.2)
	main._order_wait[mid_id] = true
	main._order_usage(mid_id)
	_check(main._order_pending, "走到一半有新的 % 進來：記下 _order_pending，不丟掉")
	await _until(func(): return main._slide.is_empty(), 3.0)
	_check(main._order_clock >= 1.0 or not main._order_pending, "走完馬上重查（不卡在錯的順序）")
	main._order_pending = false

	print("[15] 走到一半關遊戲")
	_check(await _walkable(main), "每隻都走得了")
	line = main._line()
	main._start_slide([line[1], line[0], line[2]])
	await _wait(0.2)
	_check(main._walk != null, "走到一半")


func _nest_ok(m, base: Vector2) -> bool:
	return m.nest.scale.is_equal_approx(base) and m.nest_front.scale.is_equal_approx(base) and m.nest_front.position == m.nest.position \
		and (m._nest_morph == null or not m._nest_morph.dirty())


## 窩現在畫的是不是 h 那隻的家（nest.png、nest_front.png 都是）。
func _shows_home(m, h: Hen) -> bool:
	var home: Dictionary = NestMorph.home_of(h)
	return m.nest.texture == home.nest and m.nest_front.texture == (home.front if home.front != null else home.nest)


func _wear(main: Node, acct: String, id: String) -> void:
	var inv: Inventory = main.source.inventory
	if id == "":
		inv.unequip("character", acct)
	else:
		inv.items[id] = 1
		inv.equip("character", main.source.prizes.by_id[id], acct)
	main._apply_outfit_of(acct, "none")


## 走到一半窩變成走過來那隻的家（NestMorph）。
func _test_nest_morph(main: Node) -> void:
	print("[16] 走到一半窩噗一下變成新主人的家")
	var auto: bool = main.auto_order
	main.auto_order = false   # 這一段自己指定怎麼換：不要被「照 % 排回去」插進來
	var base: Vector2 = Vector2.ONE * main.NEST_SCALE / Hen.K
	var hen_dir: String = main.cfg.hen_dir
	var sheep_dir: String = main.cfg.characters_dir + "sheep/"
	var settle := HenWalkSwap.STAND_SEC + NestMorph.TOTAL
	_check(settle < HenWalkSwap.STAND_SEC + HenWalkSwap.WALK_SEC - 0.3 and is_equal_approx(NestMorph.TOTAL, 0.32),
		"變完（%.2f 秒）離開始坐下（%.2f 秒）還很久" % [settle, HenWalkSwap.STAND_SEC + HenWalkSwap.WALK_SEC])

	# --- 家不一樣：小綿羊（主視窗）跟母雞（旁邊）換 ---
	var sheep_acct := String(main._main_acct.id)
	_wear(main, sheep_acct, "char_sheep")
	_check(await _walkable(main), "每隻都走得了")
	var line: Array = main._line()
	var side: CoopHen = line[1]
	var third: CoopHen = line[2]
	_check(main.hen.character_dir() == sheep_dir and _shows_home(main, main.hen) and main.nest.texture.resource_path.begins_with(sheep_dir)
		and side.nest.texture.resource_path.begins_with(hen_dir), "開始：主視窗是小綿羊的雛菊草地、旁邊是草窩")
	main._start_slide([line[1], line[0], line[2]])
	var walk: HenWalkSwap = main._walk
	_check(walk != null and main._walk_morphs.is_empty() and not main._walk_morphed and _nest_ok(main, base) and _nest_ok(side, base), "剛開始走（還在站起來）：窩還沒動")
	if walk == null:
		return
	var squashing: bool = await _until(func(): return not is_instance_valid(walk) or (main.nest.scale.y < base.y * 0.8 and side.nest.scale.y < base.y * 0.8), 1.0)
	_check(squashing and is_instance_valid(walk) and walk.elapsed() >= HenWalkSwap.STAND_SEC and walk.elapsed() < settle and main._walk_morphs.size() == 2
		and not main._walk_morphs.has(third), "站起來之後（%.2f 秒）：要換的兩個窩一起壓扁、第三個不動" % walk.elapsed())
	_check(main.nest_front.scale == main.nest.scale and side.nest_front.scale == side.nest.scale and main.nest.scale.x >= base.x, "窩前緣跟窩一起壓（變寬、變扁）")
	_check(_nest_ok(third, base) and _shows_home(third, third.hen), "第三隻的窩完全沒動")
	await _until(func(): return not is_instance_valid(walk) or walk.elapsed() >= settle + 0.06, 1.0)
	_check(is_instance_valid(walk) and walk.walker_pose(0).beat == "walk" and walk.elapsed() < HenWalkSwap.STAND_SEC + HenWalkSwap.WALK_SEC, "還在走（還沒開始坐下）")
	_check(_shows_home(main, side.hen) and main.nest.texture.resource_path.begins_with(hen_dir) and main.nest_front.texture.resource_path.begins_with(hen_dir),
		"主視窗的窩已經變成草窩（母雞要來）")
	_check(_shows_home(side, main.hen) and side.nest.texture.resource_path.begins_with(sheep_dir) and side.nest_front.texture.resource_path.begins_with(sheep_dir),
		"旁邊的窩已經變成雛菊草地（小綿羊要來）")
	_check(not main._nest_morph.running() and not side._nest_morph.running() and main.nest.scale.is_equal_approx(base) and side.nest.scale.is_equal_approx(base)
		and main.nest_front.scale.is_equal_approx(base) and side.nest_front.scale.is_equal_approx(base), "彈回來了：scale 回原樣")
	var main_tex: Texture2D = main.nest.texture
	await _until(func(): return main._slide.is_empty(), 3.0)
	_check(main.hen.character_dir() == "" and main.nest.texture == main_tex and _shows_home(main, main.hen) and _nest_ok(main, base),
		"走完：主視窗是母雞、草窩（跟走到一半變好的同一張圖，沒有再跳）")
	var moved: Array = main._coops.filter(func(c): return String(c.account.id) == sheep_acct)
	_check(moved.size() == 1 and moved[0].hen.character_dir() == sheep_dir and _shows_home(moved[0], moved[0].hen) and _nest_ok(moved[0], base),
		"走完：小綿羊在左邊、雛菊草地、scale 正常")
	_check(main._walk_morphs.is_empty() and main._walk_pairs.is_empty() and main._line().all(func(m): return _nest_ok(m, base) and _shows_home(m, m.hen)),
		"每個窩都是自己那隻的家、沒有東西留著")

	# --- 旁邊兩隻互換（視窗自己搬位置）：走到一半各變成對方的家，走完各自帶回自己的家 ---
	_check(await _walkable(main), "每隻都走得了")
	line = main._line()
	var sheep_coop: CoopHen = line[1]
	var hen_coop: CoopHen = line[2]
	main._start_slide([line[0], line[2], line[1]])
	walk = main._walk
	await _until(func(): return not is_instance_valid(walk) or walk.elapsed() >= settle + 0.06, 1.0)
	_check(is_instance_valid(walk) and main._walk_morphs.size() == 2 and not main._walk_morphs.has(main) and _shows_home(sheep_coop, hen_coop.hen)
		and _shows_home(hen_coop, sheep_coop.hen) and _nest_ok(main, base), "旁邊兩隻互換：兩個窩各變成對方的家、主視窗不動")
	await _until(func(): return main._slide.is_empty(), 3.0)
	_check(main._coops == [hen_coop, sheep_coop] and _shows_home(sheep_coop, sheep_coop.hen) and _shows_home(hen_coop, hen_coop.hen)
		and _nest_ok(sheep_coop, base) and _nest_ok(hen_coop, base), "走完：視窗搬位置，各自帶回自己的家")

	# --- 家一樣（都是母雞）：完全不動 ---
	_wear(main, sheep_acct, "")
	_check(await _walkable(main), "每隻都走得了")
	line = main._line()
	main._start_slide([line[1], line[0], line[2]])
	walk = main._walk
	var walked := is_instance_valid(walk) and walk.walker_count() == 2
	var still := [true]
	while is_instance_valid(walk) and not main._slide.is_empty():
		if not main._line().all(func(m): return _nest_ok(m, base)) or not main._walk_morphs.is_empty():
			still[0] = false
		await process_frame
	_check(walked and still[0], "兩隻母雞換位置：從頭到尾沒有一個窩動過")
	_check(main._line().all(func(m): return _shows_home(m, m.hen) and m.nest.texture.resource_path.begins_with(hen_dir)), "走完還是草窩")

	# --- 變到一半被打斷 ---
	var acct2 := String(main._main_acct.id)
	_wear(main, acct2, "char_sheep")
	_check(await _walkable(main), "每隻都走得了")
	line = main._line()
	main._start_slide([line[1], line[0], line[2]])
	walk = main._walk
	side = line[1]
	var mid: bool = await _until(func(): return main._nest_morph.running() and main.nest.scale.y < base.y * 0.7, 1.0)
	_check(mid and side._nest_morph.running(), "正在壓扁")
	main._dragging = true   # 拖視窗
	await _until(func(): return main._slide.is_empty(), 1.0)
	main._dragging = false
	_check(main._walk == null and main._walk_morphs.is_empty() and main._line().all(func(m): return _nest_ok(m, base) and _shows_home(m, m.hen)),
		"壓到一半被拖：每個窩 scale 馬上回原樣、是自己那隻的家")
	await _wait(0.4)
	_check(main._line().all(func(m): return _nest_ok(m, base) and _shows_home(m, m.hen)), "過一下也沒有窩又被 tween 動到")
	# 已經換好圖才被 _end_walk 收掉（還沒換帳號）：窩要回到這個視窗現在這隻的家
	_check(await _walkable(main), "每隻都走得了")
	line = main._line()
	var pet_m = line.filter(func(m): return m.hen.character_dir() == sheep_dir)[0]
	var i_pet := line.find(pet_m)
	var j_other := 1 if i_pet == 0 else 0
	var want: Array = line.duplicate()
	want[i_pet] = line[j_other]
	want[j_other] = pet_m
	main._start_slide(want)
	walk = main._walk
	await _until(func(): return not is_instance_valid(walk) or (pet_m._nest_morph != null and pet_m._nest_morph.swapped()), 1.0)
	_check(is_instance_valid(walk) and not _shows_home(pet_m, pet_m.hen), "已經換成別隻的家")
	main._end_walk()
	_check(main._walk == null and _shows_home(pet_m, pet_m.hen) and main._line().all(func(m): return _nest_ok(m, base) and _shows_home(m, m.hen)),
		"_end_walk：窩換回自己的家、scale 原樣")
	main._finish_slide()
	_check(main._slide.is_empty() and main._line().all(func(m): return _nest_ok(m, base) and _shows_home(m, m.hen)), "到位之後每個窩都對")
	for m in main._line():
		if m.hen.character_dir() == sheep_dir:
			_wear(main, main._acct_id(m), "")
	_check(main._line().all(func(m): return m.hen.character_dir() == ""), "換回母雞")
	main.auto_order = auto
