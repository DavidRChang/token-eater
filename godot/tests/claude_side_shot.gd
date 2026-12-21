extends SceneTree
## 審圖：Claude 的 % 不是最高、住旁邊的視窗時，免費重置券／氣泡／Fable 細條畫在她那個視窗（2026-12-09 David：「Claude-only extras should only be on the Claude pet」）。
## 要開視窗，不能 --headless：godot --path godot -s res://tests/claude_side_shot.gd -- --mute --shot-out=<目錄>
## 全部在暫存目錄（同 test_usage_order）：假的 Codex（80%）住主視窗、假的 Claude 資料夾住旁邊。輸出 side_nest.png、side_fly.png、side_tip.png（主視窗＋旁邊那隻拼在一起）。

var _main: Node
var _out := ""
var _env := {}


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-out="):
			_out = a.trim_prefix("--shot-out=")
	if _out == "":
		push_error("需要 --shot-out=<目錄>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _save(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var wins: Array = [[get_root().get_texture().get_image(), Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size()), DisplayServer.MAIN_WINDOW_ID]]
	for c: CoopHen in _main._coops:
		wins.append([c.get_texture().get_image(), Rect2i(c.position, c.size), c.get_window_id()])
	var box: Rect2i = wins[0][1]
	for w in wins:
		box = box.merge(w[1])
	var canvas := Image.create_empty(box.size.x + 48, box.size.y + 48, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0.36, 0.38, 0.42))
	for id in CoopHen.z_order_by_x(_main._z_entries()):
		for w in wins:
			if w[2] == id:
				var img: Image = w[0]
				img.convert(Image.FORMAT_RGBA8)
				canvas.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), (w[1] as Rect2i).position - box.position + Vector2i(24, 24))
	canvas.save_png(_out.path_join("%s.png" % tag))
	print("[shot] %s.png" % tag)


func _run() -> void:
	var tmp := OS.get_user_data_dir().path_join("claude_side_shot")
	if DirAccess.dir_exists_absolute(tmp):
		OS.move_to_trash(tmp)
	var home := tmp.path_join("home")
	DirAccess.make_dir_recursive_absolute(home.path_join(".claude/projects"))
	for k in ["HOME", "USERPROFILE", "CLAUDE_CONFIG_DIR", "CODEX_HOME", "GROK_HOME", "ANTIGRAVITY_HOME"]:
		_env[k] = OS.get_environment(k)
	OS.set_environment("HOME", home)
	OS.set_environment("USERPROFILE", home)
	OS.set_environment("CLAUDE_CONFIG_DIR", home.path_join(".claude"))
	OS.set_environment("CODEX_HOME", home.path_join(".codex"))
	OS.set_environment("GROK_HOME", home.path_join(".grok"))
	OS.set_environment("ANTIGRAVITY_HOME", home.path_join(".gemini/antigravity"))
	var now := Time.get_unix_time_from_system()
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var d := Time.get_date_dict_from_unix_time(int(now) + bias)
	var iso := Time.get_datetime_string_from_unix_time(int(now)) + ".000Z"
	var dir := home.path_join(".codex/sessions/%04d/%02d/%02d" % [d.year, d.month, d.day])
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir.path_join("rollout-t.jsonl"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"timestamp": iso, "type": "session_meta", "payload": {"id": "t", "timestamp": iso}}) + "\n")
	f.store_string(JSON.stringify({"timestamp": iso, "type": "event_msg", "payload": {"type": "token_count", "info": {"total_token_usage": {"total_tokens": 1000}, "last_token_usage": {"total_tokens": 100}},
		"rate_limits": {"limit_id": "codex", "primary": {"used_percent": 80.0, "window_minutes": 300, "resets_at": int(now + 3600)}, "secondary": {"used_percent": 12.0, "window_minutes": 10080, "resets_at": int(now + 86400 * 3)}}}}) + "\n")
	f.close()
	AppConfig._data_arg = tmp.path_join("data")
	DirAccess.make_dir_recursive_absolute(AppConfig._data_arg)
	f = FileAccess.open(AppConfig._data_arg.path_join("window.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"agents": {"claude": true, "codex": true}, "agents_picked": true, "weekly": {"seven_day_opus": true}}))
	f.close()
	_main = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(_main)
	current_scene = _main
	await _wait(4.0)
	_main._usage_rank = _main._accounts.filter(func(a): return a.service == "codex").map(func(a): return String(a.id))
	_main._sync_coops()
	_main._place_coops()
	await _wait(1.0)
	var side: CoopHen = _main._claude_side
	if side == null:
		push_error("Claude 沒有住旁邊")
		quit(1)
		return
	side._on_limits({"pct": 35.0, "resets_at": now + 3600.0, "minutes": 300}, {"pct": 20.0, "resets_at": now + 86400.0, "minutes": 10080}, false)
	_main.cfg.weekly[SessionUsage.WEEKLY_FABLE] = true
	_main.cfg.weekly[SessionUsage.WEEKLY_ALL] = true
	side.set_fable(55.0, now + 86400.0 * 2.0)
	if _main._feed != null and _main._feed.offers_changed.is_connected(_main._on_offers):
		_main._feed.offers_changed.disconnect(_main._on_offers)
	_main._on_offers([{"id": "test-full", "kind": "full", "count": 1, "starts_at": now - 3600.0, "ends_at": now + 86400.0 * 5.0, "plans": []}])
	_main._place_coops()
	await _wait(1.5)
	print("[check] 券在 Claude 那個視窗：%s；Fable 細條：%s" % [_main._ticket_host == side, side._fable_bar.visible])
	await _save("side_nest")
	print("[check] 繞飛：%s" % _main._fly_ticket_around())
	await _wait(0.9)
	await _save("side_fly")
	await _wait(2.5)
	_main._toggle_ticket_tip()
	await _wait(0.4)
	await _save("side_tip")
	for k in _env:
		if String(_env[k]) == "":
			OS.unset_environment(k)
		else:
			OS.set_environment(k, _env[k])
	quit(0)
