extends SceneTree
## 小雞（2026-11-27）headless 測試：ClaudeStatus.subagents_working 怎麼數子 agent（meta.json 的 finished、舊版沒有 meta、閒著的 session、
## 當掉留下來的），Chicks 節點跑進來、坐好、跑出去、最多 MAX 隻。假的 Claude 目錄在暫存資料夾，不碰玩家的 ~/.claude。
##   godot --headless --path godot -s res://tests/test_chicks.gd
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。

var _fails := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	_run.call_deferred()


func _put(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _run() -> void:
	_test_count()
	await _test_node()
	await _test_characters()
	await _test_claude_source_and_coop()
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


func _session(dir: String, sid: String, status: String, now_ms: int) -> void:
	_put(dir.path_join("sessions/4242.json"), JSON.stringify({"pid": 4242, "sessionId": sid, "cwd": "c:\\x", "status": status,
		"statusUpdatedAt": now_ms, "updatedAt": now_ms}))


func _test_count() -> void:
	print("counting subagents (ClaudeStatus.subagents_working)")
	var dir := OS.get_user_data_dir().path_join("test_chicks")
	if DirAccess.dir_exists_absolute(dir):
		OS.move_to_trash(dir)
	var sid := "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
	var proj := dir.path_join("projects/c--work-app")
	var sub := proj.path_join(sid).path_join("subagents")
	_put(proj.path_join(sid + ".jsonl"), "{}\n")
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	var st := ClaudeStatus.new(dir)
	_session(dir, sid, "busy", now_ms)
	st.poll(now_ms)
	_check(st.subagents_working(now_ms) == 0, "沒有子 agent：0")
	_put(sub.path_join("agent-a1.jsonl"), "{}\n")
	_put(sub.path_join("agent-a1.meta.json"), JSON.stringify({"agentType": "Explore", "description": "x"}))
	_put(sub.path_join("agent-a2.jsonl"), "{}\n")
	_put(sub.path_join("agent-a2.meta.json"), JSON.stringify({"agentType": "general-purpose", "finished": true}))
	_put(sub.path_join("agent-a3.jsonl"), "{}\n")   # 舊版：沒有 meta.json，剛寫過
	_check(st.subagents_working(now_ms) == 2, "一個在跑（沒 finished）、一個跑完了、一個舊版剛寫過：2（%d）" % st.subagents_working(now_ms))
	_check(st.subagents_working(now_ms + 60 * 1000) == 1, "一分鐘後舊版那個沒再寫：不算了，剩 1")
	_check(st.subagents_working(now_ms + ClaudeStatus.SUB_STALE_MS + 1000) == 0, "沒 finished、紀錄 10 分鐘沒動：當掉留下來的，不算")
	_put(sub.path_join("agent-a1.meta.json"), JSON.stringify({"agentType": "Explore", "finished": true}))
	_check(st.subagents_working(now_ms) == 1, "跑完寫了 finished：剩舊版那個")
	_session(dir, sid, "idle", now_ms + 1)
	st.poll(now_ms + 1)
	_check(st.subagents_working(now_ms) == 0, "session 閒著：0（背景 agent 還在跑的話 Claude 會寫 busy）")
	OS.move_to_trash(dir)


func _test_node() -> void:
	print("chicks run in, orbit around main pet, run out (Chicks)")
	var ch := Chicks.new()
	ch.home = Vector2(284, 420)
	root.add_child(ch)
	await process_frame
	ch.set_count(3)
	var saw_front := false
	var saw_back := false
	var min_x := 9999.0
	var max_x := -9999.0
	for i in 300:
		ch._process(1.0 / 60.0)
		for c in ch._list:
			if c.phase == "run":
				saw_front = saw_front or c.z_index == 2
				saw_back = saw_back or c.z_index == -1
				min_x = minf(min_x, c.position.x)
				max_x = maxf(max_x, c.position.x)
	_check(ch.count() == 3 and ch.running() == 3, "3 個子 agent：3 隻都在繞著主人跑（%d 隻、跑中 %d）" % [ch.count(), ch.running()])
	_check(saw_front and saw_back, "會繞到窩前面（z=2）也繞到窩後面（z=-1）")
	_check(min_x < 284.0 - 50.0 and max_x > 284.0 + 40.0, "左右都繞過窩（x: %.0f..%.0f）" % [min_x, max_x])
	ch.set_count(1)
	ch._process(1.0 / 60.0)
	ch._process(1.0 / 60.0)
	_check(ch._list.filter(func(c): return c.phase == "out").size() == 2, "剩 1 個：後來的兩隻起身跑出去")
	for i in 300:
		ch._process(1.0 / 60.0)
	_check(ch.count() == 1 and ch._list[0].slot == 0, "跑出去的不見了，留下第一隻")
	ch.set_count(9)
	for i in 400:
		ch._process(1.0 / 60.0)
	_check(ch.count() == Chicks.MAX, "再多也最多 %d 隻（%d）" % [Chicks.MAX, ch.count()])
	ch.set_count(0)
	for i in 400:
		ch._process(1.0 / 60.0)
	_check(ch.count() == 0, "都跑完：一隻都不剩")
	ch.queue_free()
	await process_frame


func _test_characters() -> void:
	print("per-pet subagent companion sprites (Hen, Pony, Bunny, Inkbox, Sheep, Duck, Capybara, Dragon, fallback)")
	var ch := Chicks.new()
	ch.home = Vector2(284, 420)
	root.add_child(ch)
	await process_frame
	_check(ch.textures().size() == 3 and ch.textures()["stand"].resource_path.ends_with("hen/chick_stand.png"),
		"預設母雞載入 hen/chick_*.png")
	ch.set_count(1)
	for i in 120:
		ch._process(1.0 / 60.0)
	_check(ch.count() == 1 and ch._list[0]._spr != null, "已生出 1 隻並掛上 Sprite2D")
	for id in ["pony", "bunny", "inkbox", "sheep", "duck", "capybara", "dragon", "bot", "axolotl", "corgi"]:
		var dir := "res://assets/sprites/characters/%s/" % id
		ch.set_character(dir)
		var stand_path: String = ch.textures().get("stand").resource_path if ch.textures().has("stand") else ""
		var sit_path: String = ch.textures().get("sit").resource_path if ch.textures().has("sit") else ""
		_check(stand_path.ends_with("characters/%s/subagent_stand.png" % id) and sit_path.ends_with("characters/%s/subagent_sit.png" % id),
			"%s 載入對應 subagent_*.png（%s）" % [id, stand_path.get_file()])
		_check(ch._list[0]._spr.texture.resource_path.contains("characters/%s/subagent_" % id),
			"%s 切換時已生出的小夥伴貼圖立即更新" % id)
	ch.set_character("res://assets/sprites/characters/ian_hen/")
	_check(ch.textures()["stand"].resource_path.ends_with("hen/chick_stand.png"),
		"沒有專屬 subagent 圖的角色包（ian_hen）回退到 hen/chick_*.png")
	ch.set_character("")
	_check(ch.textures()["stand"].resource_path.ends_with("hen/chick_stand.png"),
		"換回空字串回退到 hen/chick_*.png")
	ch.queue_free()
	await process_frame


func _test_claude_source_and_coop() -> void:
	print("ClaudeSource subagents signal + CoopHen per-account outfit wiring")
	var dir := OS.get_user_data_dir().path_join("test_chicks_src")
	if DirAccess.dir_exists_absolute(dir):
		OS.move_to_trash(dir)
	var sid := "11111111-2222-3333-4444-555555555555"
	var proj := dir.path_join("projects/c--work-app")
	var sub := proj.path_join(sid).path_join("subagents")
	_put(proj.path_join(sid + ".jsonl"), "{}\n")
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	_session(dir, sid, "busy", now_ms)
	_put(sub.path_join("agent-b1.jsonl"), "{}\n")
	_put(sub.path_join("agent-b1.meta.json"), JSON.stringify({"agentType": "Explore"}))
	var src := ClaudeSource.new()
	var seen: Array[int] = []
	src.subagents.connect(func(n: int) -> void: seen.append(n))
	root.add_child(src)
	src.start(dir, 99999.0)
	await process_frame
	src._poll_status()
	src._poll_subagents()
	_check(seen == [1], "ClaudeSource 偵測到 1 個子 agent 並發出 subagents(1)（%s）" % str(seen))
	_put(sub.path_join("agent-b1.meta.json"), JSON.stringify({"agentType": "Explore", "finished": true}))
	src._poll_subagents()
	_check(seen == [1, 0], "子 agent 完成後 ClaudeSource 發出 subagents(0)（%s）" % str(seen))
	src.queue_free()

	var cfg := AppConfig.new()
	var prizes := PrizeTable.new(AppConfig.repo_root().path_join("prizes.json"))
	var coop := CoopHen.new()
	coop.setup(cfg, {"id": "claude|test", "service": "claude", "dir": dir, "letter": "B", "order": 1, "label": "Claude B"})
	root.add_child(coop)
	await process_frame
	_check(coop._chicks != null, "CoopHen 建出 Chicks 節點")
	coop.apply_outfit({"character": "char_sheep"}, prizes, "none")
	_check(coop._chicks.textures()["stand"].resource_path.ends_with("characters/sheep/subagent_stand.png"),
		"CoopHen 穿 char_sheep → Chicks 換成小羊貼圖")
	coop.apply_outfit({"character": "char_inkbox"}, prizes, "none")
	_check(coop._chicks.textures()["stand"].resource_path.ends_with("characters/inkbox/subagent_stand.png"),
		"CoopHen 穿 char_inkbox → Chicks 換成小章魚貼圖")
	for id in ["duck", "capybara", "dragon", "bot", "axolotl", "corgi"]:   # 2026-12-11：三隻新寵物；12-12 第二批：終端機器人、六角恐龍、柯基
		coop.apply_outfit({"character": "char_" + id}, prizes, "none")
		_check(coop._chicks.textures()["stand"].resource_path.ends_with("characters/%s/subagent_stand.png" % id),
			"CoopHen 穿 char_%s → Chicks 換成 %s 的小夥伴貼圖" % [id, id])
	coop.queue_free()
	await process_frame
	OS.move_to_trash(dir)
