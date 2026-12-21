extends SceneTree
## 審圖＋檢查：Antigravity 的雞跟本機 hub 的真 %（2026-12-08 David：真的 5 小時 %＋Weekly，玩家不用多做什麼）。要開視窗，不能 --headless：
##   godot --path godot -s res://tests/ag_quota_shot.gd -- --demo-accounts --mute --no-session --ui-scale=1 --lang=en [--shot-out=<目錄>]
## hub 是假的（tests/test_antigravity.gd 的 FakeHub，只在 127.0.0.1），不問真的 Antigravity；Antigravity 看暫存的空資料夾、存檔放暫存。
## 左邊 Antigravity（CoopHen）、右邊主視窗 Claude。存（預設 <repo>/build/，git 不收）：
##   ag_quota_before.png     hub 還沒開：天藍血條「AG · 1.4M」（照吃的枚數）
##   ag_quota_after.png      問到了：「Antigravity: 38%」＋ Weekly 細條 14%
##   ag_quota_hover.png      滑過血條：氣泡（5h 重置倒數、Weekly 14%）
##   ag_quota_weekly89.png   David 12-08 的真數字：5 小時 3%、Weekly 89%（細條轉紅）
## 只拼我們自己的視窗（get_texture）。全部通過印 "ALL OK"。

const T := preload("res://tests/test_antigravity.gd")   # FakeHub、_summary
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
	_tmp = OS.get_user_data_dir().path_join("ag_quota_shot")
	if DirAccess.dir_exists_absolute(_tmp):
		OS.move_to_trash(_tmp)
	DirAccess.make_dir_recursive_absolute(_tmp.path_join("data"))
	DirAccess.make_dir_recursive_absolute(_tmp.path_join("antigravity/brain"))
	AppConfig._data_arg = _tmp.path_join("data")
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
	current_scene = _main
	if _main.engine != null:
		_main.engine.stop()
	var ag := _tmp.path_join("antigravity")
	_main._accounts = [{"id": "antigravity|shot", "service": "antigravity", "dir": ag, "letter": "A", "order": 0, "label": "Antigravity"}]
	_main._sync_coops()
	_main._usage_bar.title = ""
	await _wait(2.0)
	_check(_main._coops.size() == 1, "一隻 Antigravity（CoopHen）")
	if _main._coops.size() != 1:
		quit(1)
		return
	_coop = _main._coops[0]
	_main._set_ticket({})
	var now := Time.get_unix_time_from_system()
	_main._on_session_usage(30.0, now + 2.0 * 3600.0)

	print("[a] hub 還沒開：照吃的枚數（天藍）")
	_coop._count_total = 140
	_coop._wake()
	_coop.hen.on_snapshot(1, 0.14)
	_coop._show_tokens()
	await _wait(2.5)
	_check(not _coop._meter and _coop._usage_bar.custom_text == "AG · 1.4M" and not _coop._weekly_bar.visible, "還沒問到：「%s」、沒有 Weekly 細條" % _coop._usage_bar.custom_text)
	_check_gap("a")
	await _save("ag_quota_before")

	print("[b] Antigravity 開了：問到 5 小時 38%、Weekly 14%")
	var fake = T.FakeHub.new()
	root.add_child(fake)
	fake.listen()
	fake.body = T._summary(now, 0.62, 0.86)
	fake.write_hub(ag)
	_coop.usage.usage_poll_now()
	for i in 40:
		if _coop._meter:
			break
		await _wait(0.1)
	await _wait(2.5)
	_check(_coop._meter and _coop._usage_bar._label() == "Antigravity: 38%" and _coop._usage_bar.custom_text == "", "血條換成真的 %%：「%s」" % _coop._usage_bar._label())
	_check(_coop._weekly_bar.visible and is_equal_approx(_coop._weekly_bar._target, 14.0), "Weekly 細條出來、填到 14%%（%.0f）" % _coop._weekly_bar._target)
	_check_gap("b")
	await _save("ag_quota_after")

	print("[c] 滑過血條：氣泡")
	_coop.tip_hover_override = 1
	await _wait(0.6)
	print("       氣泡：%s | %s" % [_coop._tip_main.text, _coop._tip_weekly.text])
	_check(_coop.tip_open() and _coop._tip_weekly.visible and _coop._tip_weekly.text.contains("14%"), "氣泡有 Weekly 14% 那排")
	await _save("ag_quota_hover")
	_coop.tip_hover_override = 0
	await _wait(0.8)

	print("[d] David 12-08 的真數字：5 小時 3%、Weekly 89%")
	fake.body = T._summary(now, 0.97394764, 0.11225368)
	_coop.usage.usage_poll_now()
	await _wait(3.0)
	_check(_coop._usage_bar._label() == "Antigravity: 3%" and absf(_coop._weekly_bar._target - 88.77) < 0.1, "「%s」、Weekly %.1f%%" % [_coop._usage_bar._label(), _coop._weekly_bar._target])
	_check_gap("d")
	await _save("ag_quota_weekly89")

	fake.close()
	print("ALL OK" if _fails == 0 else "FAILED %d" % _fails)
	quit(0 if _fails == 0 else 1)


## 兩條底欄之間隔幾 px（實際 px）：要 >= BAR_GAP_X × 倍率（字變長把雞撐開，不能疊；同 coop_compact_shot._check_all）。
func _check_gap(tag: String) -> void:
	var k := _coop.content_scale_factor
	var mk: float = _main.get_window().content_scale_factor
	var main_left: float = float(DisplayServer.window_get_position().x) + _main._bar.position.x * mk
	var coop_right := _coop.position.x + (_coop._bar.position.x + _coop._bar.size.x) * k
	var gap: float = main_left - coop_right
	_check(gap >= CoopHen.BAR_GAP_X * k - 0.01, "%s：兩條底欄隔 %.1f px（至少 %.1f，不疊）" % [tag, gap, CoopHen.BAR_GAP_X * k])


## 只拼我們自己的視窗：照疊順序由下往上蓋在深色底上。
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
