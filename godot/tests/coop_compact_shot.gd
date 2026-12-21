extends SceneTree
## 審圖＋檢查：Compact Coop（2026-12-06 Boss 交接單 compact-coop-ae：A 擠一點 + E 底欄瘦身 + 右邊的雞在上面）。要開視窗，不能 --headless：
##   godot --path godot -s res://tests/coop_compact_shot.gd -- --demo-accounts --mute --no-session --ui-scale=1 --lang=en [--shot-out=<目錄>]
## 兩隻：左邊 Antigravity（Lv4、沒有額度 %：天藍血條「AG · 8.7M」）、右邊主視窗 Claude（session 30%、Weekly 42% ＋ Fable 18% 兩條 5 px 細條），
## 右邊那隻疊在上面。不打用量端點（--no-session）、不讀玩家的 Claude 紀錄（引擎停掉）、Antigravity 看暫存的空資料夾，存檔放暫存資料夾。存（預設 <repo>/build/，git 不收）：
##   coop_compact_preview.png   兩隻排好（主視窗 Lv2）
##   coop_compact_hover.png     滑過主視窗的血條：氣泡（蛋倒數、session 重置、Weekly 42%、Fable 18%）
##   coop_compact_hover_ag.png  滑過 Antigravity 的血條：氣泡（Antigravity · 8,700,000 / 10.0M (870/1000)），氣泡開著的那隻拉到最上面
##   coop_compact_lv3.png       主視窗 62%（Lv3）：兩隻胖雞貼著
## 只拼我們自己的視窗（get_texture），照疊順序（Main._z_entries → CoopHen.z_order_by_x）由下往上蓋在深色底上。
## 每一張檢查：底欄之間 >= BAR_GAP_X × 倍率、窩隔 MIN_NEST_PITCH、細條 5 px、疊順序。全部通過印 "ALL OK"。

const BG := Color("#1F2026")

var _main: Node
var _coop: CoopHen
var _out := ""
var _tmp := ""
var _fails := 0


func _init() -> void:
	_out = AppConfig.repo_root().path_join("build")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-out="):
			_out = a.trim_prefix("--shot-out=")
	DirAccess.make_dir_recursive_absolute(_out)
	_tmp = OS.get_user_data_dir().path_join("coop_compact_shot")
	if DirAccess.dir_exists_absolute(_tmp):
		OS.move_to_trash(_tmp)
	DirAccess.make_dir_recursive_absolute(_tmp.path_join("data"))
	DirAccess.make_dir_recursive_absolute(_tmp.path_join("antigravity/brain"))
	AppConfig._data_arg = _tmp.path_join("data")   # 存檔、window.json、usage_snapshot.json 都放暫存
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


func _run() -> void:
	current_scene = _main   # Main 只在自己是 current_scene 時開其他的雞
	if _main.engine != null:
		_main.engine.stop()   # 不看玩家真的 Claude 紀錄（硬幣不會跑進來；engine 在 _ready 才建）
	_main._accounts = [{"id": "antigravity|shot", "service": "antigravity", "dir": _tmp.path_join("antigravity"), "letter": "A", "order": 0, "label": "Antigravity"}]
	_main._sync_coops()
	_main._usage_bar.title = ""   # 真的玩的時候只有一隻 Claude：血條只寫 %
	await _wait(2.0)
	_check(_main._coops.size() == 1, "一隻 Antigravity（CoopHen）")
	if _main._coops.size() != 1:
		quit(1)
		return
	_coop = _main._coops[0]
	_main._set_ticket({})   # 玩家真的有免費重置券也不畫（審圖只看雞跟底欄）
	var now := Time.get_unix_time_from_system()
	# 右邊：Claude session 30%（Lv2）＋ Weekly 42%、Fable 18% 細條
	_main.cfg.session_usage = true   # 氣泡多一排 session 重置（--no-session 只是不打端點）
	_main.cfg.weekly = {SessionUsage.WEEKLY_ALL: true, SessionUsage.WEEKLY_FABLE: true}
	_main._apply_weekly_boxes()
	_main._on_session_usage(30.0, now + 2.0 * 3600.0 + 1380.0)
	_main._on_weekly_usage(SessionUsage.WEEKLY_ALL, 42.0, now + 3.4 * 86400.0)
	_main._on_weekly_usage(SessionUsage.WEEKLY_FABLE, 18.0, now + 5.1 * 86400.0)
	# 左邊：Antigravity 這一輪 870 枚 = 8.7M token（Lv4），沒有額度 %
	_coop._count_total = 870
	_coop._wake()
	_coop.hen.on_snapshot(4, 0.87)
	_coop._show_tokens()
	await _wait(3.0)

	print("[a] 兩隻排好：Antigravity Lv4（左）＋ Claude 30% Lv2（右、在上面）")
	_check_all("a")
	_check(_coop._usage_bar.custom_text == "AG · 8.7M" and _coop._usage_bar.custom_color == CoopHen.AG_COLOR, "Antigravity 天藍血條「AG · 8.7M」（%s）" % _coop._usage_bar.custom_text)
	await _save("coop_compact_preview")

	print("[b] 滑過主視窗的血條：氣泡")
	_main.tip_hover_override = 1
	await _wait(0.6)
	_check(_main._tip.visible, "氣泡打開")
	var rows: Array = [_main._timer_label.text, _main._session_label.text, _main._weekly[SessionUsage.WEEKLY_ALL].tip.text, _main._weekly[SessionUsage.WEEKLY_FABLE].tip.text]
	print("       氣泡：%s" % " | ".join(rows))
	_check(String(rows[2]).begins_with("Weekly 42%") and String(rows[3]).begins_with("Fable 18%"), "氣泡寫 Weekly 42%、Fable 18%（細條沒有字）")
	_check(_main._bar_rect().encloses(_main._tip.get_rect()), "穿透範圍含氣泡（滑在上面不會穿透）")
	_check_all("b")
	await _save("coop_compact_hover")
	_main.tip_hover_override = 0
	await _wait(0.8)
	_check(not _main._tip.visible, "離開就收（%.2f 秒）" % _main.TIP_LINGER_SEC)

	print("[c] 滑過 Antigravity 的血條：氣泡，那隻拉到最上面")
	_coop.tip_hover_override = 1
	await _wait(0.6)
	_check(_coop.tip_open() and _coop._tip_main.text == "Antigravity · 8,700,000 / 10.0M (870/1000)", "氣泡：%s" % _coop._tip_main.text)
	var order: Array = CoopHen.z_order_by_x(_main._z_entries())
	_check(order.back() == _coop.get_window_id(), "氣泡開著：Antigravity 那隻排最後（最上面）")
	await _save("coop_compact_hover_ag")
	_coop.tip_hover_override = 0
	await _wait(0.8)
	_check(CoopHen.z_order_by_x(_main._z_entries()).back() == DisplayServer.MAIN_WINDOW_ID, "收了：主視窗回到最上面")

	print("[d] 主視窗 62%（Lv3）：兩隻胖雞貼著")
	_main._on_session_usage(62.0, now + 2.0 * 3600.0)
	await _wait(2.0)
	for i in 40:   # 等進化秀（白光）演完再拍
		if _main.hen.state == "idle":
			break
		await _wait(0.25)
	await _wait(1.0)
	_check(_main.hen.level == 3, "主視窗第 3 級（%d）" % _main.hen.level)
	_check_all("d")
	await _save("coop_compact_lv3")

	# 2026-12-14 David：「The bars should be aligned」——血條、Weekly 細條整排同一條線（螢幕 px），不管誰有幾條細條、字多長
	print("[e] Antigravity 讀到 5%＋Weekly（「Antigravity: 5%」）、主視窗 27%＋Weekly：血條、細條對齊")
	_main.cfg.weekly = {SessionUsage.WEEKLY_ALL: true, SessionUsage.WEEKLY_FABLE: false}
	_main._apply_weekly_boxes()
	_main._on_session_usage(27.0, now + 2.0 * 3600.0)
	_coop._on_limits({"pct": 5.0, "resets_at": 0.0, "minutes": 300}, {"pct": 31.0, "resets_at": 0.0, "minutes": 10080}, false)
	await _wait(3.0)
	_check(_coop._weekly_bar.visible and _coop._usage_bar._label() == "Antigravity: 5%", "Antigravity 血條「%s」＋Weekly 細條" % _coop._usage_bar._label())
	_check_level("e")
	_check(_px_edges(_main, _main._weekly[SessionUsage.WEEKLY_ALL].box).is_equal_approx(_px_edges(_coop, _coop._weekly_bar)), "e：兩條 Weekly 細條上下緣對齊")
	await _save("coop_align_both_weekly")

	print("[f] 主視窗收掉 Weekly、Antigravity 還有：血條還是對齊")
	_main.cfg.weekly = {SessionUsage.WEEKLY_ALL: false, SessionUsage.WEEKLY_FABLE: false}
	_main._apply_weekly_boxes()
	await _wait(1.0)
	_check_level("f")
	await _save("coop_align_coop_weekly_only")

	print("[g] 主視窗 Weekly＋Fable 兩條、Antigravity 沒有：血條還是對齊")
	_main.cfg.weekly = {SessionUsage.WEEKLY_ALL: true, SessionUsage.WEEKLY_FABLE: true}
	_main._apply_weekly_boxes()
	_coop._on_limits({"pct": 5.0, "resets_at": 0.0, "minutes": 300}, {}, false)
	await _wait(1.0)
	_check(not _coop._weekly_bar.visible, "Antigravity 的細條收了")
	_check_level("g")
	await _save("coop_align_main_two_stripes")

	print("ALL OK" if _fails == 0 else "FAILED %d" % _fails)
	quit(0 if _fails == 0 else 1)


## 那個 Control 在螢幕上的上緣、下緣（實際 px）；who = 主視窗（Main）或 CoopHen。
func _px_edges(who, ctl: Control) -> Vector2:
	var r := ctl.get_global_rect()
	var k: float = _main.get_window().content_scale_factor if who == _main else (who as CoopHen).content_scale_factor
	var y := float(DisplayServer.window_get_position().y if who == _main else (who as CoopHen).position.y)
	return Vector2(y + r.position.y * k, y + r.end.y * k)


## 主視窗的血條跟 Antigravity 的血條：上緣、下緣（螢幕 px）一樣。
func _check_level(tag: String) -> void:
	var m := _px_edges(_main, _main._usage_bar)
	var c := _px_edges(_coop, _coop._usage_bar)
	_check(m.is_equal_approx(c), "%s：血條對齊——主視窗上緣 %.1f 下緣 %.1f、Antigravity 上緣 %.1f 下緣 %.1f（螢幕 px）" % [tag, m.x, m.y, c.x, c.y])


## 底欄（實際 px）：主視窗含 ≡ 的紅點。
func _main_bar_px() -> Vector2:
	var k: float = _main.get_window().content_scale_factor
	var x := float(DisplayServer.window_get_position().x)
	return Vector2(x + _main._bar.position.x * k, x + (_main._bar.position.x + _main._bar.size.x + _main.NEW_DOT_OUT) * k)


func _check_all(tag: String) -> void:
	var k := _coop.content_scale_factor
	var pet := _coop.world.scale.x * k
	var coop_right := _coop.position.x + (_coop._bar.position.x + _coop._bar.size.x) * k
	var gap := _main_bar_px().x - coop_right
	_check(gap >= CoopHen.BAR_GAP_X * k - 0.01 and gap <= CoopHen.BAR_GAP_X * k + 2.0, "%s：兩條底欄緊密隔 %.1f px（目標 %.1f）" % [tag, gap, CoopHen.BAR_GAP_X * k])
	var pitch: int = _main.nest_screen_x() - _coop.nest_screen_x()
	var want_pitch := CoopHen.nest_pitch(pet, k, _main.line_anchor().y, _coop.bar_extents().y)
	_check(absf(float(pitch) - want_pitch) <= 1.5, "%s：窩隔 %d px（目標 %.1f）" % [tag, pitch, want_pitch])
	for key in SessionUsage.WEEKLY_KEYS:
		var box: UsageBar = _main._weekly[key].box
		_check(box.compact_stripe and is_equal_approx(box.size.y, UsageBar.STRIPE_H), "%s：%s 細條 %.0f px 高" % [tag, key, box.size.y])
	var hr: Rect2i = _main._hen_rects()[0]
	var nest_r: Rect2i = _main._screen_rect(_main._nest_rect())
	var bar_top: float = _main._bar.get_global_rect().position.y * _main.get_window().content_scale_factor
	var gap_y: float = bar_top - float(nest_r.end.y - DisplayServer.window_get_position().y)
	_check(gap_y <= 0.0, "%s：窩圖底到底欄 %.1f px（視窗高 475，緊貼草底）" % [tag, gap_y])
	_check_level(tag)
	var order: Array = CoopHen.z_order_by_x(_main._z_entries())
	if not _main._tip.visible and not _coop.tip_open():
		_check(order == [_coop.get_window_id(), DisplayServer.MAIN_WINDOW_ID], "%s：疊順序 Antigravity → 主視窗（右邊的在上面）" % tag)
	print("       主視窗 %s+%s、Antigravity %s+%s、雞框 %s" % [DisplayServer.window_get_position(), DisplayServer.window_get_size(), _coop.position, _coop.size, hr])


## 只拼我們自己的視窗：照疊順序由下往上蓋在深色底上（右邊那隻在上面；氣泡開著的那隻最上面）。
func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var wins := {DisplayServer.MAIN_WINDOW_ID: [get_root().get_texture().get_image(), Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size())]}
	wins[_coop.get_window_id()] = [_coop.get_texture().get_image(), Rect2i(_coop.position, _coop.size)]
	var box: Rect2i = wins[DisplayServer.MAIN_WINDOW_ID][1]
	for id in wins:
		box = box.merge(wins[id][1])
	var pad := 28
	var canvas := Image.create_empty(box.size.x + pad * 2, box.size.y + pad * 2, false, Image.FORMAT_RGBA8)
	canvas.fill(BG)
	for id in CoopHen.z_order_by_x(_main._z_entries()):
		var img: Image = wins[id][0]
		img.convert(Image.FORMAT_RGBA8)
		canvas.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), (wins[id][1] as Rect2i).position - box.position + Vector2i(pad, pad))
	var path := _out.path_join("%s.png" % name)
	canvas.save_png(path)
	print("[shot] %s（%d×%d）" % [ProjectSettings.globalize_path(path), canvas.get_width(), canvas.get_height()])
