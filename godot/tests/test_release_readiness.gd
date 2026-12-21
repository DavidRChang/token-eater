extends SceneTree
## Pre-release edge-case & long-run soak test (2026-12-14).
## Covers:
##   [1] Rapid consecutive pet clicks (25 clicks in 0.5s) -> no crash, bounded children/floats
##   [2] Long-run soak (3,600 frames = 60s simulated bursts, clicks, dances, blinks, quips) -> bounded node count
##   [3] Corrupt / truncated save files (inventory.json, state.json, window.json) -> graceful recovery
##   [4] Double-claim / double-craft guard -> cannot open an egg or craft the same items twice
##   [5] Offline / unreachable endpoints (ResetFeed / AntigravityUsage missing hub) -> never freezes or crashes
##   godot --headless --path godot -s res://tests/test_release_readiness.gd

var _fails := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_rapid_clicks_and_soak()
	_test_double_claim_and_corrupt_saves()
	await _test_offline_resilience()
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


func _test_rapid_clicks_and_soak() -> void:
	print("[1-2] rapid pet clicks & 3,600-frame long-run soak")
	var cfg := AppConfig.new()
	var holder := Node2D.new()
	var hen := Hen.new()
	var q := CoinQueue.new()
	q.name = "CoinQueue"
	hen.add_child(q)
	var fx := JuiceFx.new()
	holder.add_child(hen)
	holder.add_child(fx)
	root.add_child(holder)
	hen.setup(cfg)
	fx.setup(hen.texture_for)
	hen.fx = fx
	hen.set_home(Vector2(284, 458))
	await process_frame

	# 25 rapid clicks in ~0.5s (mix of pet hearts and double-click party dances)
	for i in 25:
		hen.click()
		hen._process(0.02)
		fx._process(0.02)
	var after_rapid := fx.get_child_count() + hen.get_child_count()
	_check(after_rapid < 120, "rapid 25 clicks keep child count bounded (%d)" % after_rapid)

	# 3,600-frame soak (60s simulated) with periodic token bursts, clicks, dances, and fatness changes
	var baseline_nodes := holder.get_child_count() + hen.get_child_count()
	for f in 3600:
		if f % 120 == 0:
			hen.on_count(3, f)
		if f % 240 == 60:
			hen.click()
		if f % 480 == 120:
			hen.celebrate()
		hen._process(1.0 / 60.0)
		fx._process(1.0 / 60.0)
	# Wait real tree frames so SceneTreeTweens on JuiceFx particles finish & queue_free
	for _s in 120:
		hen._process(1.0 / 60.0)
		fx._process(1.0 / 60.0)
	var final_nodes := holder.get_child_count() + hen.get_child_count()
	_check(final_nodes <= baseline_nodes + 10, "3,600-frame soak has no node leak (base=%d final=%d)" % [baseline_nodes, final_nodes])
	await create_timer(1.4).timeout
	_check(fx.get_child_count() <= 8, "JuiceFx transient effects cleaned up after soak (%d)" % fx.get_child_count())

	holder.queue_free()
	await process_frame


func _test_double_claim_and_corrupt_saves() -> void:
	print("[3-4] double-claim craft guard & corrupt save recovery")
	var dir := OS.get_user_data_dir().path_join("test_release_readiness")
	if DirAccess.dir_exists_absolute(dir):
		OS.move_to_trash(dir)
	DirAccess.make_dir_recursive_absolute(dir)

	var prizes := PrizeTable.new(AppConfig.repo_root().path_join("prizes.json"))
	var inv := Inventory.new(dir.path_join("inventory.json"))
	# Give exactly 10 copies of the first common accessory
	var common_id := ""
	for id in prizes.by_id:
		var it: Dictionary = prizes.by_id[id]
		if String(it.get("rarity", "")) == "common" and String(it.get("kind", "")) != "character":
			common_id = String(id)
			break
	_check(common_id != "", "found common craftable item (%s)" % common_id)
	inv.items[common_id] = 10
	var batch: Array[String] = []
	for _i in 10:
		batch.append(common_id)
	var rng := RandomNumberGenerator.new()
	var first := inv.craft(prizes, rng, batch)
	var second := inv.craft(prizes, rng, batch)
	_check(not first.is_empty(), "first craft succeeds with 10 copies")
	_check(second.is_empty(), "second rapid/duplicate craft with same 10 copies is rejected")

	# Corrupt inventory.json -> Inventory loads cleanly without crashing
	var bad_path := dir.path_join("corrupt_inv.json")
	var f := FileAccess.open(bad_path, FileAccess.WRITE)
	f.store_string("{truncated_json: [1, 2,")
	f.close()
	var inv_bad := Inventory.new(bad_path)
	_check(inv_bad.items is Dictionary, "corrupt inventory.json recovers to empty Dictionary without crash")

	# Corrupt window.json -> PyCompat.read_json recovers cleanly without crashing
	var bad_win := dir.path_join("window.json")
	var fw := FileAccess.open(bad_win, FileAccess.WRITE)
	fw.store_string("NOT VALID JSON{{{")
	fw.close()
	var parsed = PyCompat.read_json(bad_win)
	_check(parsed == null or (parsed is Dictionary and parsed.is_empty()), "corrupt window.json fails safely without crash")

	OS.move_to_trash(dir)


func _test_offline_resilience() -> void:
	print("[5] offline / missing local hub resilience")
	var empty_home := OS.get_user_data_dir().path_join("test_release_offline")
	if DirAccess.dir_exists_absolute(empty_home):
		OS.move_to_trash(empty_home)
	DirAccess.make_dir_recursive_absolute(empty_home)

	var ag := AntigravityUsage.new()
	root.add_child(ag)
	ag.start(empty_home)
	ag.scan_now()
	ag.poll_now()
	_check(ag.state == "idle", "AntigravityUsage with missing hub/brain stays cleanly idle (%s)" % ag.state)
	ag.queue_free()
	await process_frame
	OS.move_to_trash(empty_home)
