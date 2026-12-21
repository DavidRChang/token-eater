extends SceneTree
## 非互動模式（claude -p，不寫 sessions/<pid>.json）的狀態偵測與快速掃描測試（2026-12-10）。
##   godot --headless --path godot -s res://tests/test_claude_headless.gd

var _fails := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _append(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.READ_WRITE)
	if f == null:
		f = FileAccess.open(path, FileAccess.WRITE)
	else:
		f.seek_end()
	f.store_string(text)
	f.close()


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var tmp := OS.get_user_data_dir().path_join("test_claude_headless")
	if DirAccess.dir_exists_absolute(tmp):
		OS.move_to_trash(tmp)
	DirAccess.make_dir_recursive_absolute(tmp)

	print("[1] UsageWatcher.log_busy()（claude -p 只寫 .jsonl、沒有 sessions/<pid>.json）")
	var proj := tmp.path_join("c1/projects")
	var old_log := proj.path_join("c--old/old.jsonl")
	_write(old_log, JSON.stringify({"type": "user", "message": {"role": "user", "content": "hi"}}) + "\n")
	var w := UsageWatcher.new(proj)
	w.rescan(true)
	_check(not w.log_busy(), "啟動前的舊檔不當作在忙")

	var new_log := proj.path_join("c--proj/headless.jsonl")
	_write(new_log, JSON.stringify({"type": "user", "sessionId": "s1", "message": {"role": "user", "content": "build it"}}) + "\n")
	w.poll(0.0)
	_check(w.log_busy() and w.hot_paths().size() == 1, "新開 .jsonl 寫入 user → log_busy = true、進 hot_paths")
	var now := Time.get_unix_time_from_system()
	_check(not w.log_busy(now + UsageWatcher.LOG_BUSY_STALE_SEC + 5.0), "超過 120 秒沒新行 → 自動回到閒著（不卡死）")

	_append(new_log, JSON.stringify({"type": "assistant", "sessionId": "s1", "requestId": "r1",
		"timestamp": "2026-12-10T20:00:00.000Z",
		"message": {"id": "m1", "model": "claude-x", "stop_reason": "tool_use",
			"content": [{"type": "tool_use", "name": "Bash"}],
			"usage": {"input_tokens": 12000, "output_tokens": 100}}}) + "\n")
	var recs := w.poll_paths(w.hot_paths())
	_check(recs.size() == 1 and w.log_busy(), "assistant stop_reason=tool_use → 收到 usage 且維持 busy")

	_append(new_log, JSON.stringify({"type": "assistant", "sessionId": "s1", "requestId": "r2",
		"timestamp": "2026-12-10T20:00:05.000Z",
		"message": {"id": "m2", "model": "claude-x", "stop_reason": "end_turn",
			"content": [{"type": "text", "text": "done"}],
			"usage": {"input_tokens": 15000, "output_tokens": 200}}}) + "\n")
	recs = w.poll_paths(w.hot_paths())
	_check(recs.size() == 1 and not w.log_busy(), "assistant stop_reason=end_turn → 收到 usage 且回到 idle")

	print("[2] ClaudeSource（副雞 CoopHen）：無 sessions/ 時照樣醒來、發 busy → tokens → idle")
	var cdir := tmp.path_join("c2")
	DirAccess.make_dir_recursive_absolute(cdir.path_join("projects"))
	var src := ClaudeSource.new()
	get_root().add_child(src)
	var states: Array = []
	var tok_sum := [0]
	src.state_changed.connect(func(s: String) -> void: states.append(s))
	src.tokens.connect(func(n: int) -> void: tok_sum[0] += n)
	src.start(cdir, 99999.0)
	await process_frame
	var hlog := cdir.path_join("projects/c--wt/p1.jsonl")
	_write(hlog, JSON.stringify({"type": "user", "sessionId": "s2", "message": {"role": "user", "content": "go"}}) + "\n")
	src._watcher._last_rescan_msec = -10000
	src._full = ClaudeSource.FULL_SEC
	src._acc = ClaudeSource.POLL_SEC
	src._process(0.01)
	_check(src.state == "busy" and states == ["busy"], "ClaudeSource 沒有 sessions/：掃到 user 行馬上變 busy（%s）" % [states])
	_append(hlog, JSON.stringify({"type": "assistant", "sessionId": "s2", "requestId": "r3",
		"timestamp": "2026-12-10T20:01:00.000Z",
		"message": {"id": "m3", "model": "claude-x", "stop_reason": "end_turn",
			"usage": {"input_tokens": 20000, "output_tokens": 500}}}) + "\n")
	src._acc = ClaudeSource.POLL_SEC
	src._process(0.01)
	_check(tok_sum[0] == 20500 and src.state == "idle" and states == ["busy", "idle"],
		"0.5 秒快輪詢就吃到 20500 token 並回 idle（tok=%d, states=%s）" % [tok_sum[0], states])
	src.free()

	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)
