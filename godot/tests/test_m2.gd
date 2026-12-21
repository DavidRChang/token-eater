extends SceneTree
## M2 headless 測試：獎品目錄、收藏庫、引擎開蛋／合成（全部在暫存目錄，不碰玩家的 state.json / inventory.json）。
##   godot --headless --path godot -s res://tests/test_m2.gd
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。

var _fails := 0
var _once := {}


## 迴圈裡用：同一句只印一次（失敗照樣算一次）。
func _check_once(cond: bool, msg: String) -> void:
	if cond and _once.has(msg):
		return
	_once[msg] = true
	_check(cond, msg)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


## 假的 Claude 狀態檔（sessions/<name>）。
func _put_status(sdir: String, name: String, status: String, at: int, sid := "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee") -> void:
	var f := FileAccess.open(sdir.path_join(name), FileAccess.WRITE)
	f.store_string(JSON.stringify({"pid": 1, "sessionId": sid, "cwd": "c:\\x", "status": status, "statusUpdatedAt": at, "updatedAt": at}))
	f.close()


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


## [4] Claude 在不在忙（2026-10-18 David：Claude 在想的時候雞也想事情）：ClaudeStatus、引擎寫 claude 事件、tail 模式、回放不寫。
func _test_claude_status(tmp: String, repo: String) -> void:
	print("[4] ClaudeStatus：sessions/<pid>.json → busy / waiting / idle")
	var croot := tmp.path_join("claude")
	var sdir := croot.path_join("sessions")
	var cs := ClaudeStatus.new(croot)
	for n in ["1.json", "12345.json"]:
		_check(cs.is_status_name(n), "狀態檔名：%s" % n)
	for n in ["1.json.key", "12345.ab12cd.key", "abc.json", "-1.json", "1.json.tmp", "1.JSON", "1.jsonl", ".json", "a1.json"]:
		_check(not cs.is_status_name(n), "不是狀態檔（不開）：%s" % n)
	var now := int(Time.get_unix_time_from_system() * 1000.0)
	_check(not cs.poll(now) and cs.state == "idle" and not cs.available, "沒有 sessions 資料夾（舊版 Claude Code）：idle")
	DirAccess.make_dir_recursive_absolute(sdir)
	_write(sdir.path_join("100.abcdef.key"), JSON.stringify({"status": "busy", "statusUpdatedAt": now}))   # 密鑰檔：內容像狀態檔也不讀
	_check(not cs.poll(now) and cs.state == "idle" and cs.available, "只有 .key 檔：不讀、idle")
	_put_status(sdir, "100.json", "busy", now)
	_check(cs.poll(now) and cs.state == "busy", "一個 busy → busy（變了回 true）")
	_check(not cs.poll(now + 500), "沒變 → false")
	_put_status(sdir, "200.json", "waiting", now)
	_check(cs.poll(now + 1000) and cs.state == "waiting", "另一個在等你 → waiting 優先")
	_write(sdir.path_join("200.json"), "{\"status\": \"idl")   # 寫到一半
	_check(not cs.poll(now + 1500) and cs.state == "waiting", "寫到一半的檔：沿用上一輪（還是 waiting）")
	_write(sdir.path_join("200.json"), "\uFEFF" + JSON.stringify({"status": "idle", "statusUpdatedAt": now}))
	_check(cs.poll(now + 2000) and cs.state == "busy", "開頭有 BOM 也讀得懂；waiting 那個變 idle → 剩 busy")
	_put_status(sdir, "100.json", "idle", now)
	_check(cs.poll(now + 2500) and cs.state == "idle", "都 idle → idle")
	_put_status(sdir, "100.json", "busy", now)
	cs.poll(now + 3000)
	DirAccess.remove_absolute(sdir.path_join("100.json"))
	_check(cs.poll(now + 3500) and cs.state == "idle", "busy 的檔被刪掉（行程結束）→ idle")
	_write(sdir.path_join("300.json"), JSON.stringify({"status": "busy", "statusUpdatedAt": now, "pad": "x".repeat(20000)}))
	_check(not cs.poll(now + 4000) and cs.state == "idle", "太大的檔不讀")
	_write(sdir.path_join("300.json"), JSON.stringify({"status": "thinking", "statusUpdatedAt": now}))
	_check(not cs.poll(now + 4500) and cs.state == "idle", "不認得的 status 不算")

	print("[4b] ClaudeStatus：當掉留下來的檔（狀態 30 分鐘沒變、紀錄也 30 分鐘沒寫 → 不算）")
	var root2 := tmp.path_join("claude2")
	var s2 := root2.path_join("sessions")
	var old := now - 31 * 60 * 1000
	var sid := "11111111-2222-3333-4444-555555555555"
	DirAccess.make_dir_recursive_absolute(s2)
	DirAccess.make_dir_recursive_absolute(root2.path_join("projects/c--proj"))
	_put_status(s2, "10.json", "busy", old, sid)
	var cs2 := ClaudeStatus.new(root2)
	cs2.poll(now)
	_check(cs2.state == "idle", "busy 31 分鐘沒變、找不到紀錄檔 → 不算（idle）")
	_write(root2.path_join("projects/c--proj/%s.jsonl" % sid), "{}\n")   # 紀錄剛寫過
	cs2.poll(now + 1000)
	_check(cs2.state == "idle", "一分鐘內不重查（還是 idle）")
	cs2.poll(now + 61000)
	_check(cs2.state == "busy", "過了一分鐘重查：紀錄剛寫過 → 照算（busy）")
	cs2.poll(now + 41 * 60 * 1000)
	_check(cs2.state == "idle", "紀錄也 30 分鐘沒寫了 → 不算")
	var sid2 := "66666666-7777-8888-9999-000000000000"
	_put_status(s2, "11.json", "waiting", old, sid2)
	_write(root2.path_join("projects/c--proj/%s/subagents/agent-a1.jsonl" % sid2), "{}\n")   # 只有子 agent 在寫
	var cs3 := ClaudeStatus.new(root2)
	cs3.poll(now)
	_check(cs3.state == "waiting", "只有子 agent 的紀錄在寫：照算（waiting）")
	_put_status(s2, "12.json", "busy", old, "../../evil")
	var cs4 := ClaudeStatus.new(root2)
	cs4.poll(now)
	_check(cs4.state == "waiting", "sessionId 不像 UUID（\"../../evil\"）：不拿去組路徑，當作沒在寫（只剩子 agent 那個 waiting）")
	var act := cs4.active_sids()
	_check(act.size() == 2 and act.has(sid) and act.has(sid2), "active_sids：在忙、在等你的 session；當掉留下來的、sessionId 不像 UUID 的不算（%s）" % [act])

	print("[4c] 引擎：開遊戲時就在忙 → 寫 claude 事件、發訊號；之後變了才寫；回放不寫")
	var root4 := tmp.path_join("root4")
	DirAccess.make_dir_recursive_absolute(root4.path_join("projects"))
	DirAccess.make_dir_recursive_absolute(root4.path_join("sessions"))
	DirAccess.copy_absolute(repo.path_join("config.json"), root4.path_join("config.json"))
	DirAccess.copy_absolute(repo.path_join("prizes.json"), root4.path_join("prizes.json"))
	_put_status(root4.path_join("sessions"), "4242.json", "busy", now)
	OS.set_environment("CLAUDE_CONFIG_DIR", root4)
	var engine := TokenEngine.new()
	get_root().add_child(engine)
	var got: Array = []
	engine.claude_state.connect(func(s: String) -> void: got.append(s))
	engine.start(root4, true)
	_check(got == ["busy"], "start() 當下就發 busy（%s）" % [got])
	engine._process(0.6)
	_check(got == ["busy"], "沒變：不再發")
	var ticks := [0]
	engine.tick.connect(func(_s: int) -> void: ticks[0] += 1)
	var busy_sid := "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"   # _put_status 預設的 sessionId
	var reply := func(mid: String) -> String:
		return JSON.stringify({"type": "assistant", "sessionId": busy_sid, "requestId": "r-" + mid, "timestamp": "2026-10-19T10:00:00.000Z",
			"message": {"id": mid, "model": "claude-x", "usage": {"input_tokens": 25000, "output_tokens": 10}}}) + "\n"
	_write(root4.path_join("projects/c--proj/%s.jsonl" % busy_sid), reply.call("m-main"))
	engine._process(0.6)
	_check(ticks[0] == 1, "在忙的 session 開了新的紀錄檔：0.5 秒那輪就讀到、發 tick（不用等 30 秒重掃）")
	_write(root4.path_join("projects/c--proj/%s/subagents/agent-a1.jsonl" % busy_sid), reply.call("m-sub"))
	engine._process(0.6)
	_check(ticks[0] == 2, "子 agent 的紀錄檔也看（%d）" % ticks[0])
	_put_status(root4.path_join("sessions"), "4242.json", "idle", now + 5000)
	engine._process(0.6)
	_check(got == ["busy", "idle"], "變 idle 才發（%s）" % [got])
	engine.stop()
	var seq: Array = []
	for l in FileAccess.get_file_as_string(root4.path_join("events.jsonl")).split("\n", false):
		var ev = JSON.parse_string(l)
		if ev is Dictionary and ev.event in ["start", "claude", "stop"]:
			seq.append(ev.event + ("/" + ev.state if ev.has("state") else ""))
	_check(seq == ["start", "claude/busy", "claude/idle", "stop"], "events.jsonl：%s" % [seq])
	engine.queue_free()
	# 回放：只算 token，不建 ClaudeStatus（就算 sessions 裡有人在忙也不寫 claude 事件）
	_put_status(root4.path_join("sessions"), "4242.json", "busy", now)
	var rdir := tmp.path_join("replay_src/c--proj")
	_write(rdir.path_join("s1.jsonl"), JSON.stringify({"type": "assistant", "sessionId": "s1", "requestId": "r1",
		"timestamp": "2026-10-18T10:00:00.000Z", "message": {"id": "m1", "model": "claude-x", "usage": {"input_tokens": 25000, "output_tokens": 10}}}) + "\n")
	var out := tmp.path_join("replay_out.jsonl")
	var rep := TokenEngine.new()
	_check(rep.replay(tmp.path_join("replay_src"), root4, out), "回放跑得起來")
	var kinds: Array = []
	for l in FileAccess.get_file_as_string(out).split("\n", false):
		var ev = JSON.parse_string(l)
		if ev is Dictionary:
			kinds.append(String(ev.get("event", "")))
	_check("tick" in kinds and not "claude" in kinds, "回放輸出有 tick、沒有 claude 事件（%s）" % [kinds])
	rep.free()

	print("[4d] tail 模式：claude 事件 → claude_state；只有變了才發；start / stop 回到 idle")
	var tl := EventTailer.new()
	var seen: Array = []
	tl.claude_state.connect(func(s: String) -> void: seen.append(s))
	tl._dispatch({"event": "claude", "state": "busy"})
	tl._dispatch({"event": "claude", "state": "busy"})
	tl._dispatch({"event": "claude", "state": "waiting"})
	tl._dispatch({"event": "claude", "state": "nonsense"})
	tl._dispatch({"event": "claude", "state": "busy"})
	tl._dispatch({"event": "stop", "schema": 3, "level": 1})
	_check(seen == ["busy", "waiting", "idle", "busy", "idle"], "%s" % [seen])
	tl.free()


## [2e]/[2f] 寵物解鎖制（2026-12-07 David，Boss 交接單 inkbox-blue-and-pet-unlock）：章魚改稀有、寵物不能合成、
## 本機擲骰不給重複的寵物、預設母雞／寵物互換、Dashboard 寵物頁跟收藏頁分開。
func _test_pets(prizes: PrizeTable, rng: RandomNumberGenerator, repo: String) -> void:
	print("[2e] 寵物解鎖制：寵物全部普通級、不能合成、不擲重複")
	var ink: Dictionary = prizes.by_id["char_inkbox"]
	_check(String(ink.rarity) == "common" and bool(ink.get("demo", true)) == false and int(ink.steam_def) == 1031,
		"Inkbox 章魚：普通（2026-12-13 David：寵物全部最低級，好孵）、試玩版不擲、itemdef 1031 不變")
	var pets_n := 0
	for it: Dictionary in prizes.items:
		if PrizeTable.is_pet(it):
			pets_n += 1
			var want_r := "legendary" if String(it.id) == "char_axolotl" else "common"
			_check(String(it.rarity) == want_r, "寵物 %s 是 %s（%s）" % [it.id, want_r, it.rarity])
	_check(pets_n == 11 and not prizes.by_id.has("char_ian_hen"), "prizes.json 有 11 隻寵物（%d；2026-12-13 David：Ian 的雞先拿掉，圖留著）" % pets_n)
	_check(prizes.has_art(ink) and prizes.rollable("common"), "章魚有縮圖＋角色包（正式版擲得出來）")
	_check(PrizeTable.is_pet(ink) and PrizeTable.is_pet(prizes.by_id["char_pony"]) and not PrizeTable.is_pet(prizes.by_id["hat_party"]),
		"is_pet = type character")
	var pinv := Inventory.new("")
	_check(not pinv.is_unlocked("char_inkbox") and pinv.unlocked_pets(prizes).is_empty(), "新收藏庫：沒有解鎖的寵物")
	pinv.grant(ink, prizes.has_art(ink))
	_check(pinv.is_unlocked("char_inkbox") and pinv.unlocked_pets(prizes) == {"char_inkbox": true} and pinv.is_new("char_inkbox")
		and pinv.equipped.character == "", "拿到章魚：解鎖、NEW、不自己換上")
	pinv.items["char_inkbox"] = 3   # Steam 收藏庫裡可能有好幾隻
	pinv.items["hat_party"] = 9
	_check(not pinv.can_add_to_craft(prizes, [], "char_inkbox"), "寵物不能放進合成格（就算有 3 隻）")
	var pot: Array = []
	for i in 9:
		pot.append("hat_party")
	_check(not pinv.can_add_to_craft(prizes, pot, "char_inkbox"), "9 件稀有帽子之後也不能拿章魚補第 10 件")
	var with_pet := pot.duplicate()
	with_pet.append("char_inkbox")
	_check(pinv.craft(prizes, rng, with_pet).is_empty() and pinv.count_of("char_inkbox") == 3 and pinv.count_of("hat_party") == 9,
		"硬塞寵物合成：拒絕、什麼都不扣")
	var hit := {"plain": false, "skip": false}
	for i in 800:
		hit.plain = hit.plain or prizes.roll_rarity(rng, "common").get("id", "") == "char_inkbox"
		hit.skip = hit.skip or prizes.roll_rarity(rng, "common", pinv.unlocked_pets(prizes)).get("id", "") == "char_inkbox"
	_check(hit.plain and not hit.skip, "普通級：沒排除擲得到章魚；排除已解鎖的就擲不到（%s）" % [hit])
	var all_pets := {"char_inkbox": true, "char_pony": true, "char_bunny": true, "char_sheep": true, "char_duck": true, "char_capybara": true, "char_dragon": true, "char_bot": true, "char_axolotl": true, "char_corgi": true, "char_dino": true}
	var pet_out := false
	for i in 4000:
		pet_out = pet_out or PrizeTable.is_pet(prizes.roll(rng, all_pets))
	_check(not pet_out, "開蛋 roll：全部寵物都解鎖了，4000 次都不再擲出寵物")
	for i in 300:
		var it := prizes.roll_rarity(rng, "common", all_pets)
		_check_once(not it.is_empty() and not PrizeTable.is_pet(it), "普通級排除寵物：還有帽子／眼鏡可擲（不回空）")
	var only := PrizeTable.new(repo.path_join("prizes.json"), "")
	only.error = only._load({"rarities": {"common": {"weight": 1}, "rare": {"weight": 1}}, "items": [
		{"id": "h", "name": "h", "rarity": "common", "type": "hat"}, {"id": "p", "name": "p", "rarity": "rare", "type": "character", "dir": "x"}]})
	_check(only.error == "" and only.roll_rarity(rng, "rare", {"p": true}).get("id", "") == "p", "整級只剩已解鎖的寵物：退回整級擲（不回空）")
	var empty_roll := false
	for i in 200:
		empty_roll = empty_roll or only.roll(rng, {"p": true}).is_empty()
	_check(not empty_roll, "roll 排除到某級沒東西也永遠不回空")
	# 合成（普通 → 稀有）：2026-12-13 起寵物全部是普通級（最低級），合成只會給稀有以上 → 合成永遠合不出寵物，寵物只從金蛋孵
	var cinv := Inventory.new("")
	var ten: Array = []
	for i in 10:
		ten.append("hat_propeller")
	var crafted_pet := false
	var crafted_n := 0
	for i in 300:
		cinv.items["hat_propeller"] = 10
		var made := cinv.craft(prizes, rng, ten)
		crafted_n += 0 if made.is_empty() else 1
		crafted_pet = crafted_pet or PrizeTable.is_pet(made)
	_check(crafted_n == 300 and not crafted_pet and cinv.unlocked_pets(prizes).is_empty(), "合成 300 次（普通 → 稀有）：每次都有成品、沒有一件是寵物（寵物只從蛋孵）")

	print("[2e2] 換寵物：預設母雞 ↔ 解鎖的寵物")
	var sinv := Inventory.new("")
	sinv.grant(ink, true)
	sinv.grant(prizes.by_id["feather_white"], false)   # 白羽毛沒圖：自動穿上
	_check(sinv.equipped.skin == "feather_white", "穿著皮膚")
	_check(sinv.equip("character", ink) and sinv.equipped.character == "char_inkbox" and sinv.equipped.skin == "", "換上章魚：皮膚卸下（角色、皮膚互斥）")
	_check(not sinv.equip("character", prizes.by_id["char_pony"]) and sinv.equipped.character == "char_inkbox", "沒解鎖的小馬換不上")
	sinv.unequip("character")
	_check(sinv.equipped.character == "", "選預設母雞：character 清空")

	print("[2f] Dashboard：寵物頁、收藏頁不列寵物、NEW 分開算")
	var dash := Dashboard.new()
	get_root().add_child(dash)
	dash.set_data(sinv, prizes)
	sinv.items["hat_party"] = 1
	_check(not dash._listed_items().any(func(it: Dictionary) -> bool: return PrizeTable.is_pet(it)) and dash._listed_items().size() == 1,
		"收藏頁只列帽子，不列章魚")
	_check(not Dashboard.FILTERS.any(func(f: Array) -> bool: return f[0] == "character"), "收藏頁篩選沒有「角色」")
	var ids: Array = dash._pet_items().map(func(it: Dictionary) -> String: return String(it.id))
	_check(ids.size() == 10 and ids[0] == "char_inkbox" and not ids.has("char_ian_hen") and ids.has("char_pony") and ids.has("char_bunny") and ids.has("char_sheep")
			and ids.has("char_duck") and ids.has("char_capybara") and ids.has("char_dragon")
			and ids.has("char_bot") and ids.has("char_axolotl") and ids.has("char_corgi") and not ids.has("char_dino"),
		"寵物頁：解鎖的章魚排第一，沒解鎖的小馬、白兔、小綿羊、小鴨鴨、水豚、小飛龍、終端機器人、六角恐龍、柯基也列（剪影），沒有角色包的恐龍不列（%s）" % [ids])
	var asked: Array = []
	dash.equip_requested.connect(func(s: String, it: Dictionary) -> void: asked.append(["equip", s, String(it.id)]))
	dash.unequip_requested.connect(func(s: String) -> void: asked.append(["unequip", s]))
	dash._on_pet({})   # 已經是預設母雞：沒事
	dash._on_pet(ink)
	sinv.equip("character", ink)   # Main 收到 equip_requested 會做的
	sinv.mark_seen("char_inkbox")
	dash._on_pet(ink)   # 點正在用的：沒事
	dash._on_pet({})
	_check(asked == [["equip", "character", "char_inkbox"], ["unequip", "character"]], "點章魚 → 換上；點正在用的沒事；點預設母雞 → 卸下（%s）" % [asked])
	var locked_card := dash._pet_card(prizes.by_id["char_pony"])
	var open_card := dash._pet_card(ink)
	var hen_card := dash._pet_card({})
	_check(locked_card.disabled and not open_card.disabled and not hen_card.disabled, "沒解鎖的卡不能點；章魚、預設母雞可以")
	_check(locked_card.tooltip_text.ends_with(Lang.t("：從金蛋解鎖")), "沒解鎖的卡：滑過去寫從金蛋解鎖（%s）" % locked_card.tooltip_text)
	for c in [locked_card, open_card, hen_card]:
		c.free()
	sinv.unseen = {"char_inkbox": true}
	_check(dash._tab_has_new(Dashboard.TAB_PETS) and not dash._tab_has_new(Dashboard.TAB_INV), "沒點過的章魚：寵物分頁亮、收藏分頁不亮")
	dash.set_hidden({"char_inkbox": 1})
	_check(not dash._tab_has_new(Dashboard.TAB_PETS) and not dash._pet_unlocked(ink), "獎品卡還在飛：寵物頁先不算解鎖、不亮")
	dash.set_hidden({})
	sinv.unseen = {"hat_party": true}
	_check(dash._tab_has_new(Dashboard.TAB_INV) and not dash._tab_has_new(Dashboard.TAB_PETS), "沒點過的帽子：收藏分頁亮、寵物分頁不亮")
	dash.free()


func _init() -> void:
	var repo := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	var tmp := OS.get_user_data_dir().path_join("test_m2")
	if DirAccess.dir_exists_absolute(tmp):
		OS.move_to_trash(tmp)
	DirAccess.make_dir_recursive_absolute(tmp)

	print("[1] PrizeTable")
	var prizes := PrizeTable.new(repo.path_join("prizes.json"))
	_check(prizes.valid, "prizes.json 載入：%s" % prizes.error)
	_check(prizes.items.size() == 38, "38 件物品（%d）" % prizes.items.size())   # 2026-12-13 拿掉 Ian 的雞（圖留著，之後同人圖更新再回來）；之前：2026-12-02 加 Ian 的雞（char_ian_hen）、12-04 加小馬（char_pony）、12-06 加白兔（char_bunny）、12-07 加 Inkbox 章魚（char_inkbox）、12-10 加小綿羊（char_sheep）、12-11 加小鴨鴨、水豚、小飛龍（char_duck / char_capybara / char_dragon）、12-12 加終端機器人、六角恐龍、柯基（char_bot / char_axolotl / char_corgi）
	var lamb: Dictionary = prizes.by_id.get("char_sheep", {})
	_check(String(lamb.get("rarity", "")) == "common" and int(lamb.get("steam_def", 0)) == 1032 and PrizeTable.is_pet(lamb) and String(lamb.get("dir", "")) == "sheep" and not lamb.has("demo") and prizes.has_art(lamb),
		"小綿羊：普通、itemdef 1032、角色包 sheep 有圖、試玩版照擲（沒有 \"demo\": false）")
	# 2026-12-11 Boss 交接單：三隻新寵物。[id, 稀有度, itemdef, 角色包資料夾, 進不進試玩版]
	for spec in [["char_duck", "common", 1033, "duck", true], ["char_capybara", "common", 1034, "capybara", false], ["char_dragon", "common", 1035, "dragon", false],
			["char_bot", "common", 1036, "bot", false], ["char_axolotl", "legendary", 1037, "axolotl", false], ["char_corgi", "common", 1038, "corgi", false]]:   # 12-12 第二批（2026-12-18 David：六角恐龍改傳說級）
		var pet: Dictionary = prizes.by_id.get(String(spec[0]), {})
		_check(String(pet.get("rarity", "")) == String(spec[1]) and int(pet.get("steam_def", 0)) == int(spec[2]) and PrizeTable.is_pet(pet)
				and String(pet.get("dir", "")) == String(spec[3]) and bool(pet.get("demo", true)) == bool(spec[4]) and prizes.has_art(pet),
			"%s：%s、itemdef %d、角色包 %s 有圖、試玩版%s" % [spec[0], spec[1], spec[2], spec[3], "照擲" if spec[4] else "不擲（\"demo\": false）"])
		var pack_dir := "res://assets/sprites/characters/%s/" % String(spec[3])
		_check(ResourceLoader.exists(pack_dir + "nest.png") and ResourceLoader.exists(pack_dir + "nest_front.png") and FileAccess.file_exists(pack_dir + "walk.json")
				and ResourceLoader.exists(pack_dir + "walk_lv4.png") and ResourceLoader.exists(pack_dir + "subagent_sit.png"),
			"%s：自己的家（nest / nest_front）、走路圖、子 agent 小夥伴都在" % spec[0])
	_check(prizes.rarity_order == ["common", "rare", "legendary", "mythic"], "稀有度順序")
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	# 權重本身：用不過濾圖的目錄（accessory_dir = ""）驗。2026-11-12 起照 Bongo Cat 90 / 9.5 / 0.49 / 0.01（%）：
	# 神話萬分之一，擲兩萬次只有兩次上下、驗不準，所以先直接驗設定的比例，再擲二十萬次驗 roll 照比例走
	var all_prizes := PrizeTable.new(repo.path_join("prizes.json"), "")
	var wsum := 0.0
	for r in all_prizes.rarity_order:
		wsum += float(all_prizes.rarities[r]["weight"])
	var want := {"common": 0.90, "rare": 0.095, "legendary": 0.0049, "mythic": 0.0001}
	for r in want:
		var share := float(all_prizes.rarities[r]["weight"]) / wsum
		_check(absf(share - want[r]) < 1e-9, "權重：%s 佔 %s（設定 %s）" % [r, want[r], share])
	var hist := {}
	var n_rolls := 200000
	for i in n_rolls:
		var it := all_prizes.roll(rng)
		hist[it.rarity] = hist.get(it.rarity, 0) + 1
	print("  分布（不過濾，%d 次）%s" % [n_rolls, hist])
	_check(absf(hist.get("common", 0) / float(n_rolls) - 0.90) < 0.005, "擲出來：普通 ≈ 90%")
	_check(absf(hist.get("rare", 0) / float(n_rolls) - 0.095) < 0.005, "擲出來：稀有 ≈ 9.5%")
	_check(absf(hist.get("legendary", 0) / float(n_rolls) - 0.0049) < 0.001, "擲出來：傳說 ≈ 0.49%")
	_check(hist.get("mythic", 0) >= 3 and hist.get("mythic", 0) <= 50, "擲出來：神話 ≈ 萬分之一（%d 次，期望 20）" % hist.get("mythic", 0))
	_check(all_prizes.next_rarity("common") == "rare" and all_prizes.next_rarity("legendary") == "mythic" and all_prizes.next_rarity("mythic") == "", "next_rarity（不過濾）")
	# 2026-09-23：正式目錄只擲有畫好圖的物品。2026-09-24 起皮膚／窩飾也可以有圖（美術陸續進來），
	# 所以期望值從 has_art 推：哪一級有圖就擲得出來，擲出來的一定有圖，沒圖的級 roll_rarity 回空、也合不到。
	_check(prizes.has_art(prizes.by_id["hat_party"]) and not prizes.has_art(prizes.by_id["shell_shard"]), "has_art：hat_party 有圖、shell_shard（吃法，沒 image）沒有")
	var with_art := {}   # rarity -> {id: true}
	for it in prizes.items:
		if prizes.has_art(it):
			if not with_art.has(it.rarity):
				with_art[it.rarity] = {}
			with_art[it.rarity][it.id] = true
	print("  有圖的：%s" % [with_art])
	for r in prizes.rarity_order:
		_check(prizes.rollable(r) == with_art.has(r), "rollable(%s) == 該級有圖（%s）" % [r, with_art.has(r)])
		_check(prizes.roll_rarity(rng, r).is_empty() == not with_art.has(r), "roll_rarity(%s) 空 == 該級沒圖" % r)
	var rolled := {}
	for i in 4000:
		var it := prizes.roll(rng)
		_check_once(not it.is_empty() and prizes.has_art(it), "擲出的都有圖")
		rolled[it.get("id", "")] = true
	var expect_ids := {}
	for r in with_art:
		expect_ids.merge(with_art[r])
	_check(rolled.keys().all(func(id) -> bool: return expect_ids.has(id)), "4000 次擲出的都在有圖的集合裡（%s）" % [rolled.keys()])
	# 傳說、神話機率太低，roll 擲不全；每一級用 roll_rarity 擲，驗該級有圖的每件都擲得到
	var by_tier := {}
	for r in with_art:
		for i in 400:
			by_tier[prizes.roll_rarity(rng, r).get("id", "")] = true
	_check(by_tier == expect_ids, "每級 roll_rarity 擲 400 次的集合 == 有圖的集合（%s）" % [by_tier.keys()])
	for i in prizes.rarity_order.size() - 1:
		var r: String = prizes.rarity_order[i]
		var nxt: String = prizes.rarity_order[i + 1]
		_check(prizes.next_rarity(r) == (nxt if with_art.has(nxt) else ""), "next_rarity(%s)：下一級有圖才能合" % r)
	for it in prizes.items:
		if it.type == "skin" and it.has("image"):
			_check_once(String(it.get("slot", "")) in PrizeTable.SKIN_PIECE_SLOTS, "有圖的皮膚都有合法 slot")
	var bad_skin := PrizeTable.new(repo.path_join("prizes.json"))
	bad_skin.error = bad_skin._load({"rarities": {"common": {"weight": 1}}, "items": [{"id": "x", "name": "x", "rarity": "common", "type": "skin", "image": "x.png"}]})
	_check(bad_skin.error != "", "皮膚有 image 沒 slot：載入失敗（%s）" % bad_skin.error)
	_check(PrizeTable.slot_of(prizes.by_id["shell_shard"]) == "eat_anim" and PrizeTable.slot_of(prizes.by_id["feather_white"]) == "skin", "slot_of（沒有 material：每件都有欄位）")
	_check(PrizeTable.slot_of(prizes.by_id["hat_party"]) == "hat" and PrizeTable.slot_of(prizes.by_id["neck_bow"]) == "neck", "配件 slot_of")
	_check(PrizeTable.slot_of(prizes.by_id["skin_samurai"]) == "hat" and PrizeTable.slot_of(prizes.by_id["skin_gilded"]) == "hat", "武士雞、鎏金母雞是帽子（2026-10-19 David：收藏頁在「帽子」，不在皮膚）")
	var dino: Dictionary = prizes.by_id["char_dino"]
	_check(PrizeTable.slot_of(dino) == "character" and PrizeTable.character_dir(dino) == PrizeTable.CHARACTERS_DIR + "dino/", "角色 slot_of / character_dir")
	var bad_char := PrizeTable.new(repo.path_join("prizes.json"))
	bad_char.error = bad_char._load({"rarities": {"common": {"weight": 1}}, "items": [{"id": "x", "name": "x", "rarity": "common", "type": "character", "image": "x.png"}]})
	_check(bad_char.error != "", "角色沒 dir：載入失敗（%s）" % bad_char.error)
	var dino_ready := ResourceLoader.exists(PrizeTable.ACCESSORY_DIR + "char_dino.png") and PrizeTable.character_ready(PrizeTable.character_dir(dino))
	_check(prizes.has_art(dino) == dino_ready, "角色 has_art == 有縮圖且包裡有 rig/anchors.json（%s）" % dino_ready)
	for slot in PrizeTable.ACCESSORY_SLOTS:
		var tex := PrizeArt.make_accessory_texture(slot, Color.RED, 4.0)
		_check(tex != null and tex.get_width() > 0 and tex.get_image().get_pixel(tex.get_width() / 2, tex.get_height() / 2).a > 0.0, "配件剪影 %s 畫得出來" % slot)
	var bad := PrizeTable.new(repo.path_join("nope.json"))
	_check(not bad.valid and bad.roll(rng).is_empty(), "目錄缺檔：invalid、roll 回空")

	print("[2] Inventory")
	var inv_path := tmp.path_join("inventory.json")
	var inv := Inventory.new(inv_path)
	inv.load()
	_check(inv.total_items() == 0, "空收藏庫")
	var lst := func(id: String) -> bool: return prizes.has_art(prizes.by_id[id])   # 收藏頁看得到（有圖）= 不自動穿上
	# 帶招牌帽的皮膚：2026-10-19 起目錄裡沒有了（武士雞、鎏金母雞改成帽子），規則留著，用一件假的驗
	var skin_hat := {"id": "test_skin_hat", "name": "測試皮膚", "rarity": "legendary", "type": "skin", "image": "x.png", "slot": "hat"}
	prizes.by_id[skin_hat.id] = skin_hat
	_check(not lst.call("eat_peck_coin") and lst.call("hat_party") and lst.call("skin_samurai") and not lst.call("feather_white"), "吃法、白羽毛沒圖（收藏頁沒有）；派對帽、武士雞有圖")
	_check(inv.grant(prizes.by_id["eat_peck_coin"], lst.call("eat_peck_coin")) == true, "第一件吃法自動裝備（收藏頁選不到）")
	_check(inv.grant(prizes.by_id["eat_coin_rain"], lst.call("eat_coin_rain")) == false, "第二件吃法不搶欄位")
	_check(inv.equipped.eat_anim == "eat_peck_coin", "eat_anim 欄 = eat_peck_coin")
	_check(inv.grant(prizes.by_id["hat_party"], true) == false and inv.equipped.hat == "" and inv.is_new("hat_party"), "第一頂帽子：不自己戴上（收藏頁試穿）、標 NEW")
	_check(inv.equip("hat", prizes.by_id["hat_party"]) and inv.equipped.hat == "hat_party", "手動戴上派對帽")
	_check(not inv.equip("face", prizes.by_id["hat_party"]), "帽子不能裝臉欄")
	_check(inv.equip("eat_anim", prizes.by_id["eat_coin_rain"]), "手動換裝金幣雨")
	_check(not inv.equip("skin", prizes.by_id["eat_coin_rain"]), "型別不合不能裝")
	_check(not inv.equip("skin", prizes.by_id["feather_white"]), "沒持有不能裝")
	inv.grant(prizes.by_id["skin_samurai"], true)   # 收藏頁看得到：不自己換上，帽欄的派對帽還在
	_check(inv.equipped.skin == "" and inv.equipped.hat == "hat_party", "拿到武士雞：不自己換上、帽欄不動")
	inv.grant(skin_hat, true)
	_check(inv.equip("skin", skin_hat) and inv.equipped.hat == "", "手動換上帶招牌帽的皮膚：同部位的派對帽自動卸下")
	_check(not inv.equip("skin", prizes.by_id["skin_samurai"]) and inv.equip("hat", prizes.by_id["skin_samurai"]) and inv.equipped.skin == "test_skin_hat", "武士雞戴在帽欄、皮膚欄不收；皮膚留著")
	_check(inv.equip("hat", prizes.by_id["hat_party"]) and inv.equipped.skin == "test_skin_hat", "再戴派對帽：皮膚留著（帽子優先畫）")
	inv.grant(prizes.by_id["feather_white"], false)
	_check(inv.equip("skin", prizes.by_id["feather_white"]) and inv.equipped.hat == "hat_party", "換沒招牌配件的皮膚：帽欄不動")
	inv.items["char_dino"] = 1
	_check(inv.equip("character", prizes.by_id["char_dino"]) and inv.equipped.skin == "" and inv.equipped.hat == "hat_party", "換上角色：皮膚卸下、帽子留著")
	_check(inv.grant(skin_hat, true) == false and inv.equipped.character == "char_dino", "角色在身上時拿到皮膚：不自動裝備")
	_check(inv.equip("skin", prizes.by_id["feather_white"]) and inv.equipped.character == "", "換上皮膚：角色卸下")
	inv.items.erase("char_dino")
	_check(inv.grant(prizes.by_id["char_dino"], false) == true and inv.equipped.character == "char_dino" and inv.equipped.skin == "", "拿到角色（角色包還沒進來、收藏頁沒有）：自動裝備、皮膚卸下")
	inv.unequip("character")
	# 舊存檔穿著已經從目錄拿掉的東西（10-05 刪掉的窩飾 straw）：收藏頁「穿上」別欄不能被它擋掉（2026-10-18 Daniel）
	inv.equipped["nest_deco"] = "straw"
	inv.items["neck_bow"] = 1
	var tgt := inv.equipped.duplicate()
	tgt["neck"] = "neck_bow"
	_check(inv.set_equipped(tgt, prizes) and inv.equipped.neck == "neck_bow" and inv.equipped.nest_deco == "straw", "穿著已刪掉的窩飾：照樣能穿上領結（沒換的欄不檢查）")
	var bad_tgt := inv.equipped.duplicate()
	bad_tgt["hat"] = "hat_wizard"   # 沒持有
	_check(not inv.set_equipped(bad_tgt, prizes) and inv.equipped.hat == "hat_party", "有換的欄還是要持有：沒有的巫師帽整套不換")
	inv.equipped["nest_deco"] = ""
	# 2026-10-19 以前的存檔：武士雞／金冠穿在皮膚欄 → fix_slots 搬到帽欄（帽欄有東西就只卸下：本來就是那頂優先畫）
	var old_save := Inventory.new("")
	old_save.equipped["skin"] = "skin_samurai"
	old_save.equipped["nest_deco"] = "straw"
	old_save.fix_slots(prizes)
	_check(old_save.equipped.skin == "" and old_save.equipped.hat == "skin_samurai" and old_save.equipped.nest_deco == "straw", "fix_slots：皮膚欄的武士雞搬到帽欄；目錄沒有的窩飾照舊留著")
	old_save.equipped["skin"] = "skin_gilded"
	old_save.fix_slots(prizes)
	_check(old_save.equipped.skin == "" and old_save.equipped.hat == "skin_samurai", "fix_slots：帽欄已有東西，金冠只從皮膚欄卸下")
	inv.unequip("neck")
	inv.unequip("skin")   # 皮膚欄清空：下面白羽毛要靠自動裝備
	inv.unequip("eat_anim")
	_check(inv.equipped.eat_anim == "", "卸下")
	_check(FileAccess.file_exists(inv_path) and FileAccess.file_exists(inv_path + ".bak"), "存檔 + .bak")
	var inv2 := Inventory.new(inv_path)
	inv2.load()
	_check(inv2.count_of("eat_peck_coin") == 1 and inv2.equipped.eat_anim == "", "重讀一致")
	# 合成：玩家挑 10 件同稀有度 → 高一級；裝備中的那件保留 1 件
	for i in 7:
		inv2.grant(prizes.by_id["shell_shard"], false)    # 共 7，吃法欄空著 → 第一件自動裝備 → 可放 6
	for i in 4:
		inv2.grant(prizes.by_id["feather_white"], false)  # 上面已拿 1 → 共 5，自動裝備 → 可放 4
	_check(inv2.spare_of("shell_shard") == 6 and inv2.spare_of("feather_white") == 4 and inv2.spare_of("eat_peck_coin") == 1, "spare_of 扣掉裝備中的 1 件")
	var pick := func(n_shell: int, n_feather: int) -> Array:
		var a: Array = []
		for i in n_shell:
			a.append("shell_shard")
		for i in n_feather:
			a.append("feather_white")
		return a
	_check(inv2.craft(prizes, rng, pick.call(7, 3)).is_empty() and inv2.count_of("shell_shard") == 7, "想把裝備中的那件也放進去：拒絕、不扣")
	_check(inv2.craft(prizes, rng, pick.call(6, 3)).is_empty(), "只有 9 件：拒絕")
	var mixed: Array = pick.call(6, 3)
	mixed.append("eat_peck_coin")
	_check(inv2.craft(prizes, rng, mixed).is_empty(), "混稀有度：拒絕")
	var got := inv2.craft(prizes, rng, pick.call(6, 4))
	_check(got.get("rarity", "") == "rare", "合成得稀有：%s" % got.get("name", "?"))
	_check(inv2.count_of("shell_shard") == 1 and inv2.count_of("feather_white") == 1 and inv2.crafted == 1, "扣掉那 10 件、crafted=1")
	inv2.items["skin_gilded"] = 10
	var top: Array = []
	for i in 10:
		top.append("skin_gilded")
	_check(inv2.craft(prizes, rng, top).is_empty() and inv2.count_of("skin_gilded") == 10, "神話不能再合成")
	inv2.items.erase("skin_gilded")
	inv2.save()
	# 壞檔退回 .bak
	FileAccess.open(inv_path, FileAccess.WRITE).store_string("{ not json")
	var inv3 := Inventory.new(inv_path)
	inv3.load()
	_check(inv3.crafted == 1 or inv3.total_items() > 0, "主檔壞掉從 .bak 還原")

	print("[2b] 試穿：穿／脫規則（不存檔）、整套換、Outfit、NEW")
	var eq0 := {"hat": "hat_party", "face": "", "neck": "", "skin": "", "character": "", "eat_anim": "", "nest_deco": "", "back": ""}
	var eq1 := Inventory.equip_rules(eq0, "skin", skin_hat)
	_check(eq0.hat == "hat_party" and eq1.skin == "test_skin_hat" and eq1.hat == "", "equip_rules：不改原本那份；皮膚的招牌帽擠掉派對帽")
	_check(Inventory.unequip_rules(eq0, "hat").hat == "" and eq0.hat == "hat_party", "unequip_rules：不改原本那份")
	var inv4 := Inventory.new("")
	for id in ["hat_party", "hat_wizard", "face_shades", "skin_samurai"]:
		inv4.grant(prizes.by_id[id], true)
	_check(inv4.equipped.hat == "" and inv4.has_new() and inv4.is_new("face_shades"), "四件都沒自己穿上、都是 NEW")
	_check(inv4.equip("hat", prizes.by_id["hat_party"]), "戴上派對帽")
	var base := inv4.equipped.duplicate()
	var sel: Array = []
	sel = Outfit.toggle(sel, base, prizes.by_id["hat_wizard"])
	_check(sel == [{"slot": "hat", "id": "hat_wizard"}], "點巫師帽：試穿（換掉派對帽）")
	sel = Outfit.toggle(sel, base, prizes.by_id["face_shades"])
	_check(sel.size() == 2, "再點墨鏡：兩件一起試")
	sel = Outfit.toggle(sel, base, prizes.by_id["hat_party"])
	_check(sel == [{"slot": "face", "id": "face_shades"}], "點正戴著的派對帽：帽子回到原樣（取消換帽）")
	sel = Outfit.toggle(sel, base, prizes.by_id["hat_party"])
	_check(sel.has({"slot": "hat", "id": ""}), "再點一次：改成試脫派對帽")
	var eq2 := Outfit.fold(base, sel, prizes)
	_check(eq2.hat == "" and eq2.face == "face_shades" and base.hat == "hat_party", "fold：脫帽、戴墨鏡，不動 base")
	var m := Outfit.marks(base, eq2)
	_check(m == {"face_shades": "add", "hat_party": "remove"}, "marks：試穿墨鏡、試脫派對帽（%s）" % [m])
	_check(Outfit.summary(prizes, m) != "", "summary：%s" % Outfit.summary(prizes, m))
	var eq3 := Outfit.fold(base, Outfit.toggle([], base, prizes.by_id["skin_samurai"]), prizes)
	_check(Outfit.marks(base, eq3) == {"skin_samurai": "add", "hat_party": "remove"}, "試穿武士雞：換掉派對帽")
	var eq4 := Outfit.fold(base, Outfit.toggle([], base, skin_hat), prizes)
	_check(Outfit.marks(base, eq4) == {"test_skin_hat": "add", "hat_party": "remove"}, "試穿帶招牌帽的皮膚：擠掉的派對帽也標成試脫")
	_check(inv4.set_equipped(eq2, prizes) and inv4.equipped.face == "face_shades" and inv4.equipped.hat == "", "穿上：整套換")
	var bad_eq := eq2.duplicate()
	bad_eq["neck"] = "neck_leather_jacket"
	_check(not inv4.set_equipped(bad_eq, prizes) and inv4.equipped.neck == "", "沒持有的那件：整套不換")
	var inv5 := Inventory.new(tmp.path_join("inv5.json"))
	inv5.grant(prizes.by_id["hat_party"], true)
	inv5.grant(prizes.by_id["hat_party"], true)
	inv5.grant(prizes.by_id["face_shades"], true)
	var inv6 := Inventory.new(tmp.path_join("inv5.json"))
	inv6.load()
	_check(inv6.is_new("hat_party") and inv6.is_new("face_shades") and inv6.count_of("hat_party") == 2, "NEW 存檔讀回來還在")
	_check(inv6.mark_seen("hat_party") and not inv6.mark_seen("hat_party") and not inv6.is_new("hat_party"), "mark_seen：點過就沒有 NEW（第二次沒變）")
	var inv7 := Inventory.new(tmp.path_join("inv5.json"))
	inv7.load()
	_check(not inv7.is_new("hat_party") and inv7.is_new("face_shades"), "mark_seen 有存檔")
	var old := Inventory.new("")
	old._from_json({"version": 1, "items": {"hat_party": 1}, "equipped": {}})
	_check(not old.has_new(), "舊存檔（沒有 new）讀進來沒有 NEW")

	print("[2c] tail 模式的測試用 outfit 事件（tools/juice_test.ps1）")
	var tailer := EventTailer.new()
	tailer.prizes = prizes
	tailer.inventory = Inventory.new("")
	var changed := [0]
	tailer.outfit_changed.connect(func() -> void: changed[0] += 1)
	tailer._dispatch({"event": "outfit", "items": ["hat_wizard", "face_shades", "nope"]})
	var teq: Dictionary = tailer.inventory.equipped
	_check(changed[0] == 1 and teq.hat == "hat_wizard" and teq.face == "face_shades" and tailer.inventory.count_of("hat_wizard") == 1,
		"換上巫師帽 + 墨鏡（沒有的先放進收藏庫，不認得的跳過）")
	tailer._dispatch({"event": "outfit", "items": ["hat_party"]})
	var teq2: Dictionary = tailer.inventory.equipped
	_check(changed[0] == 2 and teq2.hat == "hat_party" and teq2.face == "", "再換成只有派對帽：墨鏡脫掉")

	print("[2d] tail 模式的測試用 stock 事件（tools/craft_test.ps1）")
	tailer._dispatch({"event": "stock", "items": {"hat_propeller": 12.0, "hat_party": 3.0, "hat_wizard": 0.0, "nope": 5.0}})
	var tinv: Inventory = tailer.inventory
	_check(tinv.count_of("hat_propeller") == 12 and tinv.count_of("hat_party") == 3 and not tinv.items.has("nope"), "直接設數量（不認得的跳過）")
	_check(not tinv.items.has("hat_wizard") and not tinv.is_new("hat_propeller"), "0 = 拿掉；不標 NEW")
	var made: Array = []
	tailer.item_granted.connect(func(id: String, r: String, via: String) -> void: made.append([id, r, via]))
	var ten: Array = []
	for i in 10:
		ten.append("hat_propeller")
	tailer.craft(ten)
	_check(made.size() == 1 and made[0][1] == "rare" and made[0][2] == "craft" and tinv.count_of("hat_propeller") == 2,
		"12 件螺旋槳小帽拿 10 件合成：拿到一件稀有（via craft）、剩 2 件（%s）" % [made])
	tailer.free()

	_test_pets(prizes, rng, repo)

	print("[3] TokenEngine.open_egg / craft（暫存 repo root，假紀錄目錄）")
	var root := tmp.path_join("root")
	DirAccess.make_dir_recursive_absolute(root.path_join("projects"))
	DirAccess.copy_absolute(repo.path_join("config.json"), root.path_join("config.json"))
	DirAccess.copy_absolute(repo.path_join("prizes.json"), root.path_join("prizes.json"))
	OS.set_environment("CLAUDE_CONFIG_DIR", root)
	var engine := TokenEngine.new()
	get_root().add_child(engine)
	var granted: Array = []
	engine.item_granted.connect(func(id: String, r: String, _via: String) -> void: granted.append([id, r]))
	var opened: Array = []   # lambda 以值捕捉 int，用 Array 累計
	engine.egg_opened.connect(func() -> void: opened.append(true))
	engine.start(root, true)
	_check(engine.prizes.valid and engine.inventory != null, "引擎載入目錄與收藏庫")
	for i in 3:   # 窩裡最多一顆：每次先放一顆再開
		engine.state.egg_pending = true
		engine.open_egg()
	engine.open_egg()   # 窩空：不動
	_check(opened.size() == 3 and not engine.state.egg_pending, "egg_opened 三次（%d）、窩空" % opened.size())
	_check(granted.size() == 3, "item_granted 三次")
	_check(engine.inventory.eggs_opened == 3 and engine.inventory.total_items() == 3, "收藏庫 3 件、開蛋 3")
	_check(engine.inventory.equipped.hat == "" and engine.inventory.equipped.face == "" and engine.inventory.has_new(), "開出來的獎品不自己穿上、標 NEW")
	# 合成：塞 10 件蛋殼碎片（原本就有且裝著也夠：多的那件留給裝備欄）
	var shards: Array = []
	for i in 10:
		engine.inventory.items["shell_shard"] = engine.inventory.count_of("shell_shard") + 1
		shards.append("shell_shard")
	engine.craft(shards)
	_check(granted.size() == 4 and granted[3][1] == "rare", "craft 發 item_granted（稀有）")
	# 2026-12-07 寵物解鎖制：窩裡那顆生的時候是章魚，開之前章魚已經解鎖了 → 同稀有度換一件，不給第二隻
	engine.inventory.items["char_inkbox"] = 1
	engine.state.egg_item = "char_inkbox"
	engine.state.egg_pending = true
	engine.open_egg()
	_check(granted.size() == 5 and granted[4][0] != "char_inkbox" and granted[4][1] == "common" and engine.inventory.count_of("char_inkbox") == 1,
		"蛋裡是已解鎖的章魚：開出同稀有度的別件（%s）" % [granted[4] if granted.size() > 4 else []])
	engine.stop()
	var lines := FileAccess.get_file_as_string(root.path_join("events.jsonl")).split("\n", false)
	var seq: Array = []
	for l in lines:
		var ev = JSON.parse_string(l)
		if ev is Dictionary and ev.event in ["egg_opened", "item_granted"]:
			seq.append(ev.event + ("/" + ev.via if ev.has("via") else ""))
	_check(seq == ["egg_opened", "item_granted/egg", "egg_opened", "item_granted/egg", "egg_opened", "item_granted/egg", "item_granted/craft",
		"egg_opened", "item_granted/egg"], "events.jsonl 順序：%s" % [seq])
	var saved = PyCompat.read_json(root.path_join("inventory.json"))
	_check(saved is Dictionary and int(saved.eggs_opened) == 4 and int(saved.crafted) == 1, "inventory.json 落地")
	_check(not FileAccess.file_exists(repo.path_join("inventory.json.tmp")), "沒碰 repo 根的 inventory")

	_test_claude_status(tmp, repo)

	if _fails == 0:
		print("ALL OK")
		quit(0)
	else:
		print("%d FAIL" % _fails)
		quit(1)
