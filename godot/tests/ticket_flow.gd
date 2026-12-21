extends SceneTree
## 免費重置券整條流程（2026-11-23：全自動——清單對方案、「已經用過了」、提早掉下來自動算用掉、關遊戲期間用的、設定頁一個開關）。
## 開真的 Main，要開視窗，不能 --headless：
##   godot --path godot -s res://tests/ticket_flow.gd -- --events=<空的 jsonl> --from-start --no-session --heartbeat=99999 --ticket-out=<目錄> [--lang=en]
## 不連網：清單用這裡造的（把 Main 的 ResetFeed 斷開）。window.json、usage_snapshot.json 會被 Main 寫：先備份、跑完還原（data_dir 是這個 repo 的根）。
## 存 offers.png、offers_tip.png（兩張、各一顆「已經用過了」）、settings.png、settings_tip.png（ⓘ 換行）。全部通過印 "ALL OK"。

var _main: Node
var _out := ""
var _fails := 0
var _backups := {}   # 檔名 → 原本的內容（"" = 原本沒有）


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ticket-out="):
			_out = a.trim_prefix("--ticket-out=")
	if _out == "":
		push_error("需要 --ticket-out=<目錄>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	for n in ["window.json", "usage_snapshot.json"]:
		var p := AppConfig.data_dir().path_join(n)
		_backups[p] = FileAccess.get_file_as_string(p) if FileAccess.file_exists(p) else ""
	_main = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(_main)
	_run.call_deferred()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _save(name: String, win: Viewport = null) -> void:
	await process_frame
	(win if win != null else get_root()).get_texture().get_image().save_png(_out.path_join(name))
	print("[shot] " + _out.path_join(name))


func _iso(unix: float) -> String:
	return Time.get_datetime_string_from_unix_time(int(unix), false) + "Z"


func _run() -> void:
	await _wait(2.0)
	var cfg: AppConfig = _main.cfg
	if _main._feed != null:
		_main._feed.offers_changed.disconnect(_main._on_offers)   # 不要讓真的清單蓋掉這裡造的
	_main._ticket_next_fly = 1e12   # 不要讓券繞她飛插進來
	_main._usage_snap = {}
	_main._usage_snap_checked = {}
	cfg.reset_used = {}
	cfg.reset_reminders = true
	_main._ticket_local = {}
	_main._ticket_local_next = 1e12   # 不看這台電腦真的 ~/.claude.json
	_main._on_offers([])
	await _wait(0.6)
	_check(_main._ticket.is_empty(), "清單空的 → 窩裡沒有券")

	print("[1] 清單來了：Max 有全額度＋Fable 兩張，Pro 只有全額度")
	var now := Time.get_unix_time_from_system()
	var offers := ResetFeed.parse({"offers": [
		{"id": "t-full", "kind": "full", "plans": ["pro", "max"], "count": 1, "starts_at": _iso(now - 86400.0), "ends_at": _iso(now + 2.0 * 86400.0)},
		{"id": "t-fable", "kind": "fable", "plans": ["max"], "count": 1, "starts_at": _iso(now - 86400.0), "ends_at": _iso(now + 100.0 * 86400.0)}]})
	_main._on_plan("pro")
	_main._on_offers(offers)
	await _wait(0.6)
	_check(_main._ticket.count == 1 and _main._ticket.type == "full" and _main._ticket_prop != null, "Pro：窩裡一張全額度券")
	_main._on_plan("max default_claude_max_5x")
	await _wait(0.4)
	_check(_main._ticket.count == 2 and _main._ticket.type == "mixed", "Max：兩張")
	await _save("offers.png")
	_main._toggle_ticket_tip()
	await _wait(0.3)
	_check(_main._ticket_rows.get_child_count() == 2, "氣泡裡兩排，各一顆「已經用過了」")
	await _save("offers_tip.png")

	print("[2] 「已經用過了」（Fable 那排）")
	var fable_btn: Button = _main._ticket_rows.get_child(1).get_child(1)
	fable_btn.pressed.emit()
	await _wait(0.4)
	_check(int(cfg.reset_used.get("t-fable", 0)) == 1 and _main._ticket.count == 1 and _main._ticket.type == "full", "Fable 那張記成用掉，只剩全額度")
	_check(_main._undo_note != null and _main._undo_note.visible, "跳出「已標記用掉 · 復原」（11-25 David：按錯了要救得回來）")
	await _save("undo.png")
	var undo_btn: Button = _main._undo_note.get_child(0).get_child(1)
	undo_btn.pressed.emit()
	await _wait(0.4)
	_check(cfg.reset_used.is_empty() and _main._ticket.count == 2 and not _main._undo_note.visible, "按「復原」→ 不算用掉、兩張都回來")
	_main._toggle_ticket_tip()
	await _wait(0.3)
	fable_btn = _main._ticket_rows.get_child(1).get_child(1)
	fable_btn.pressed.emit()
	await _wait(0.4)
	_check(int(cfg.reset_used.get("t-fable", 0)) == 1 and _main._ticket.count == 1, "再按一次「已經用過了」→ Fable 又記成用掉")
	var saved = PyCompat.read_json(AppConfig.data_dir().path_join("window.json"))
	_check(saved is Dictionary and saved.get("reset_used", {}).get("t-fable", 0) == 1, "window.json 記住了（清單再下載也不會回來）")
	_main._close_ticket_tip()

	print("[3] 自然的 5 小時重置：不算")
	now = Time.get_unix_time_from_system()
	_main._session_live = true
	_main._session_pct = 85.0
	_main._session_resets_at = now + 60.0
	_main._usage_snap_checked["session"] = true
	_main._on_session_usage(0.0, now + 5.0 * 3600.0)
	_check(_main._ticket.count == 1, "快到重置時間才歸零 → 券還在")

	print("[4] 遊戲開著、提早歸零：自動算用掉")
	_main._session_pct = 72.0
	_main._session_resets_at = now + 3.0 * 3600.0
	_main._on_session_usage(0.0, now + 5.0 * 3600.0)
	await _wait(0.6)
	_check(_main._ticket.is_empty() and _main._ticket_prop == null and int(cfg.reset_used.get("t-full", 0)) == 1, "全額度那張記成用掉、窩裡收掉")

	print("[5] 只有 Fable weekly 提早掉 → 算 Fable 那張")
	cfg.reset_used = {}
	_main._refresh_ticket()
	await _wait(0.4)
	_check(_main._ticket.count == 2, "清掉紀錄 → 兩張又回來")
	_main._usage_snap_checked["weekly_fable"] = true
	_main._on_weekly_usage("fable", 40.0, now + 3.0 * 86400.0)
	_main._on_weekly_usage("fable", 20.0, now + 3.0 * 86400.0)
	await _wait(0.3)
	_check(int(cfg.reset_used.get("t-fable", 0)) == 1 and int(cfg.reset_used.get("t-full", 0)) == 0, "Fable weekly 掉 20 點 → Fable 那張用掉，全額度還在")

	print("[6] 關遊戲期間用掉（開遊戲那一刻跟上次記下的比）")
	_main._usage_snap = {"session": [70.0, now + 3.0 * 3600.0]}
	_main._usage_snap_checked = {}
	_main._session_live = false
	_main._on_session_usage(5.0, now + 5.0 * 3600.0)
	await _wait(0.4)
	_check(int(cfg.reset_used.get("t-full", 0)) == 1 and _main._ticket.is_empty(), "上次 70%、現在 5%、還沒到重置時間 → 全額度那張用掉")
	_main._usage_snap = {"session": [70.0, now - 60.0]}
	_main._usage_snap_checked = {}
	cfg.reset_used = {}
	_main._refresh_ticket()
	_main._session_live = false
	_main._on_session_usage(5.0, now + 5.0 * 3600.0)
	await _wait(0.3)
	_check(cfg.reset_used.is_empty() and _main._ticket.count == 2, "上次記的那段已經自然重置過了 → 不算")

	print("[7] 設定頁：只有一個開關")
	var dash: Dashboard = _main._dash
	_main._open_dashboard()
	await _wait(0.5)
	dash._set_tab(Dashboard.TAB_SETTINGS)
	await _wait(0.5)
	_check(dash._rt_btn.button_pressed, "開關預設開著")
	await _save("settings.png", dash)
	dash._show_bubble(dash._rt_info, Dashboard.TICKET_TIP)
	await _wait(0.2)
	var b: Rect2 = dash._bubble.get_rect()
	_check(b.position.x >= 0.0 and b.end.x <= dash.get_visible_rect().size.x, "ⓘ 的氣泡整個在面板裡（字太長會換行，11-23 David）")
	_check(b.size.y < 80.0 and b.end.y <= dash._rt_info.get_global_rect().position.y, "氣泡是幾行字的高度、在 ⓘ 上面（%s）" % b)
	await _save("settings_tip.png", dash)
	dash._hide_bubble()
	dash._rt_btn.toggled.emit(false)
	await _wait(0.4)
	_check(not cfg.reset_reminders and _main._ticket.is_empty(), "關掉 → 窩裡的券收掉")
	dash._rt_btn.toggled.emit(true)
	await _wait(0.4)
	_check(cfg.reset_reminders and _main._ticket.count == 2, "打開 → 回來")
	_check(not dash._rt_restore.visible, "沒有藏起來的券 → 沒有「顯示藏起來的券」")

	print("[8] 設定頁「顯示藏起來的券」（按錯、判斷錯都在這裡救回來）")
	cfg.reset_used = {"t-full": 1, "t-fable": 1}
	_main._refresh_ticket()
	await _wait(0.6)
	_check(_main._ticket.is_empty() and dash._rt_restore.visible and dash._rt_restore.text.contains("2"), "兩張都記成用掉 → 窩裡空的、設定頁出現「顯示藏起來的券（2）」")
	await _save("settings_restore.png", dash)
	dash._rt_restore.pressed.emit()
	await _wait(0.6)
	_check(cfg.reset_used.is_empty() and _main._ticket.count == 2 and not dash._rt_restore.visible, "按了 → 兩張都回來、連結收起來")
	saved = PyCompat.read_json(AppConfig.data_dir().path_join("window.json"))
	_check(saved is Dictionary and not saved.has("reset_used"), "window.json 也清掉了")

	for p in _backups:
		if _backups[p] != "":
			var f := FileAccess.open(p, FileAccess.WRITE)
			f.store_string(_backups[p])
			f.close()
		elif FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)
