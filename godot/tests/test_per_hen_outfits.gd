extends SceneTree
## 每隻雞各穿各的（2026-12-10 Boss 交接單 per-hen-outfits，David：strict 1-per-copy）headless 測試。
##   godot --headless --path godot -s res://tests/test_per_hen_outfits.gd
## 全部在暫存目錄，不碰玩家的 inventory.json。
## [1] 每個帳號一套：穿／脫、不給帳號 = 預設帳號（舊的呼叫法照舊）、存檔讀檔、舊存檔（只有 equipped）歸給預設帳號
## [2] 一件只能穿在一隻身上：1 頂巫師帽 → A 穿了 B 穿不了；2 頂 → 都能穿；合成能放的 = 持有數 − 所有雞身上的
## [3] 寵物解鎖了每隻都能用
## [4] 收藏變少（Steam）：多穿的卸下，預設帳號那隻優先留著；沒有雞的帳號不占件數
## [5] 旁邊的雞（CoopHen）畫自己那一套：小馬（牠的家、不穿配件、不染羽毛）、換回雞（窩、帽子、羽毛色）
## [6] 收藏頁：兩隻以上才有「幫誰換裝」那排；每一件都被別隻穿走的格子變暗、不能點、寫誰穿著
## 混著寵物走去別的窩（小馬跟著帳號走）在 test_usage_order.gd [14]。
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。

var _fails := 0
var _tmp := ""

const A := "claude|a"
const B := "codex|b"
const C := "grok|c"


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	_run()


func _write(path: String, data: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()


func _run() -> void:
	var repo := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	_tmp = OS.get_user_data_dir().path_join("test_per_hen_outfits")
	if DirAccess.dir_exists_absolute(_tmp):
		OS.move_to_trash(_tmp)
	DirAccess.make_dir_recursive_absolute(_tmp)
	var prizes := PrizeTable.new(repo.path_join("prizes.json"))
	_check(prizes.valid, "prizes.json 載入")
	var wizard: Dictionary = prizes.by_id["hat_wizard"]
	var party: Dictionary = prizes.by_id["hat_party"]
	var shades: Dictionary = prizes.by_id["face_shades"]
	var bow: Dictionary = prizes.by_id["neck_bow"]
	var pony: Dictionary = prizes.by_id["char_corgi"]
	var bunny: Dictionary = prizes.by_id["char_dragon"]   # open-source edition: a second free pet

	print("[1] 每個帳號一套")
	var path := _tmp.path_join("inventory.json")
	var inv := Inventory.new(path)
	inv.set_accounts([A, B], A, prizes)
	_check(inv.primary == A and inv.active == [A, B], "預設帳號 = A")
	inv.items = {"hat_wizard": 1, "hat_party": 1, "face_shades": 1, "neck_bow": 1}
	_check(inv.equip("hat", wizard) and inv.equipped.hat == "hat_wizard" and inv.outfit_of(A).hat == "hat_wizard" and inv.outfit_of().hat == "hat_wizard",
		"不給帳號 = 預設帳號（A）：equipped、outfit_of(A)、outfit_of() 都是巫師帽")
	_check(inv.equip("hat", party, B) and inv.outfit_of(B).hat == "hat_party" and inv.equipped.hat == "hat_wizard", "B 戴派對帽：A 的不變")
	_check(inv.equip("face", shades, B) and inv.is_equipped("face_shades", B) and not inv.is_equipped("face_shades") and not inv.is_equipped("face_shades", A),
		"B 戴墨鏡：is_equipped 照帳號")
	inv.unequip("face", B)
	_check(inv.outfit_of(B).face == "" and inv.outfit_of(B).hat == "hat_party", "B 脫墨鏡：帽子還在")
	_check(inv.set_equipped({"neck": "neck_bow", "face": "face_shades"}, prizes, B) and inv.outfit_of(B).neck == "neck_bow" and inv.equipped.neck == "",
		"B 一次換一套（set_equipped）")
	_check(inv.outfit_of(C).hat == "" and not inv.equipped_by.has(C), "還沒換過裝的帳號：全空的一套，不存")
	var raw: Dictionary = SaveSeal.unwrap(PyCompat.read_json(path), path)
	_check(raw.get("primary", "") == A and raw.equipped.hat == "hat_wizard" and raw.equipped_by[A].hat == "hat_wizard" and raw.equipped_by[B].hat == "hat_party"
		and raw.equipped_by[B].neck == "neck_bow", "inventory.json：equipped（預設帳號）＋ equipped_by 每個帳號一套 ＋ primary")
	var inv2 := Inventory.new(path)
	inv2.load()
	_check(inv2.primary == A and inv2.equipped.hat == "hat_wizard" and inv2.outfit_of(B).hat == "hat_party" and inv2.outfit_of(B).face == "face_shades",
		"讀回來：每個帳號那一套都在")
	inv2.equipped["neck"] = ""   # 直接改 equipped（舊程式的寫法）也算在預設帳號上
	inv2.equip("hat", wizard)
	_check(inv2.to_json().equipped_by[A].hat == "hat_wizard" and is_same(inv2.outfit_of(A), inv2.equipped), "equipped 跟 equipped_by[預設帳號] 是同一份")

	var legacy_path := _tmp.path_join("legacy.json")
	_write(legacy_path, {"version": 1, "items": {"hat_wizard": 1, "face_shades": 2}, "equipped": {"hat": "hat_wizard", "face": "face_shades"},
		"eggs_opened": 3, "crafted": 1, "new": []})
	var old := Inventory.new(legacy_path)
	old.load()
	_check(old.primary == "" and old.equipped_by.is_empty() and old.equipped.hat == "hat_wizard" and old.is_equipped("hat_wizard") and old.spare_of("hat_wizard") == 0
		and old.spare_of("face_shades") == 1, "舊存檔（只有 equipped）：還不知道帳號也照舊能用")
	_check(old.set_accounts([B, A], A, prizes) and old.primary == A and old.outfit_of(A).hat == "hat_wizard" and old.outfit_of(A).face == "face_shades"
		and old.outfit_of(B).hat == "", "第一次知道帳號：舊的那一套歸給預設帳號 A，B 什麼都沒穿")
	var old2 := Inventory.new(legacy_path)
	old2.load()
	_check(old2.primary == A and old2.equipped_by.has(A) and old2.equipped.hat == "hat_wizard" and old2.eggs_opened == 3, "搬好的存起來了（equipped_by、primary）")
	_check(not old2.set_accounts([B, A], B, prizes) and old2.primary == A, "預設帳號定了就不換（它還有雞）")
	_check(old2.set_accounts([B], B, prizes) and old2.primary == B and old2.equipped.hat == "hat_wizard" and not old2.equipped_by.has(A),
		"預設帳號沒有雞了、新的還沒有自己的一套：衣服跟著過去（只有一隻雞的玩家換一家用）")
	old2.equip("face", shades, A)   # A 現在不是預設帳號：自己一套
	_check(old2.set_accounts([A, C], A, prizes) and old2.primary == A and old2.equipped.face == "face_shades" and old2.equipped.hat == ""
		and old2.equipped_by[B].hat == "hat_wizard", "預設帳號又換人、新的有自己的一套：各穿各的（B 那套留著）")
	var mem := Inventory.new("")
	mem.items = {"hat_wizard": 1}
	_check(mem.equip("hat", wizard) and mem.is_equipped("hat_wizard") and mem.spare_of("hat_wizard") == 0 and mem.to_json().equipped.hat == "hat_wizard",
		"沒設帳號的收藏庫（測試、tail 模式）：照舊")

	print("[2] 一件只能穿在一隻身上")
	var s := Inventory.new("")
	s.set_accounts([A, B, C], A, prizes)
	s.items = {"hat_wizard": 1, "hat_party": 4}
	_check(s.can_wear(wizard, A) and s.can_wear(wizard, B), "1 頂巫師帽、沒人戴：A、B 都能戴")
	_check(s.equip("hat", wizard, A), "A 戴上")
	_check(not s.can_wear(wizard, B) and not s.equip("hat", wizard, B) and s.outfit_of(B).hat == "", "B 戴不了（那一頂在 A 頭上）")
	_check(not s.set_equipped({"hat": "hat_wizard"}, prizes, B) and s.outfit_of(B).hat == "", "B 整套換也不行（set_equipped）")
	_check(s.can_wear(wizard, A) and s.equip("hat", wizard, A), "A 自己再戴一次沒事")
	_check(s.worn_count("hat_wizard") == 1 and s.worn_count_other("hat_wizard", A) == 0 and s.worn_count_other("hat_wizard", B) == 1
		and s.wearers("hat_wizard") == [A] and s.wearers("hat_wizard", A).is_empty(), "worn_count、worn_count_other、wearers")
	_check(s.spare_of("hat_wizard") == 0 and not s.can_add_to_craft(prizes, [], "hat_wizard"), "那一頂不能拿去合成")
	s.unequip("hat", A)
	_check(s.equip("hat", wizard, B) and not s.can_wear(wizard, A) and not s.equip("hat", wizard), "A 脫下來 B 就能戴；換 A（預設帳號）戴不了")
	_check(s.spare_of("hat_wizard") == 0, "B（不是預設帳號）戴著：也不能合掉")
	s.items["hat_wizard"] = 2
	_check(s.equip("hat", wizard, A) and s.outfit_of(A).hat == "hat_wizard" and s.outfit_of(B).hat == "hat_wizard", "2 頂：A、B 都戴")
	_check(not s.can_wear(wizard, C) and not s.equip("hat", wizard, C), "第三隻戴不了")
	_check(s.spare_of("hat_wizard") == 0 and s.worn_count("hat_wizard") == 2, "2 頂都在頭上：合成能放 0")
	s.items["hat_wizard"] = 3
	_check(s.spare_of("hat_wizard") == 1 and s.can_add_to_craft(prizes, [], "hat_wizard") and not s.can_add_to_craft(prizes, ["hat_wizard"], "hat_wizard"),
		"3 頂、2 頂在頭上：只能放 1 頂進合成格")
	s.equip("hat", party, C)
	_check(s.spare_of("hat_party") == 3, "4 頂派對帽、C 戴 1 頂：能放 3")
	var cost: int = prizes.craft_cost
	var pot: Array = []
	for i in cost:
		pot.append("hat_party")
	_check((cost > 3) == (s.craft_target(prizes, pot) == ""), "合成格要 %d 件：%s" % [cost, "不夠（C 戴著那頂不能放）" if cost > 3 else "夠"])
	var g := Inventory.new("")
	g.set_accounts([A, B], A, prizes)
	var eat: Dictionary = prizes.by_id["eat_peck_coin"]
	g.items = {"eat_peck_coin": 1}
	_check(g.equip("eat_anim", eat, B) and g.equipped.eat_anim == "" and g.spare_of("eat_peck_coin") == 0, "吃法也一樣：B 用著唯一的一件")
	_check(g.grant(eat, false) and g.equipped.eat_anim == "eat_peck_coin" and g.outfit_of(B).eat_anim == "eat_peck_coin" and g.spare_of("eat_peck_coin") == 0,
		"開蛋再拿到一件：預設帳號那欄空著就自動用上（B 的不動）")

	print("[3] 寵物解鎖了每隻都能用")
	var p := Inventory.new("")
	p.set_accounts([A, B, C], A, prizes)
	p.items = {"char_corgi": 1, "hat_party": 1}
	_check(p.equip("character", pony, A) and p.equip("character", pony, B) and p.equip("character", pony, C), "1 隻小馬：A、B、C 都能用")
	_check(p.outfit_of(A).character == "char_corgi" and p.outfit_of(B).character == "char_corgi" and p.can_wear(pony, C), "三隻都是小馬")
	_check(not p.can_wear(bunny, A) and not p.equip("character", bunny, B), "沒解鎖的白兔不能用")
	_check(not p.can_add_to_craft(prizes, [], "char_corgi"), "寵物不能合成")
	_check(not p.enforce_copies(prizes) and p.outfit_of(C).character == "char_corgi", "件數檢查不會把寵物卸下")
	p.unequip("character", B)
	_check(p.outfit_of(B).character == "" and p.outfit_of(A).character == "char_corgi", "B 換回母雞：A 還是小馬")

	print("[4] 收藏變少：多穿的卸下，預設帳號優先留著")
	var t := Inventory.new("")
	t.set_accounts([B, A, C], A, prizes)   # A 是預設帳號，不管排第幾
	t.items = {"hat_wizard": 3, "face_shades": 1, "char_corgi": 1}
	t.equip("hat", wizard, A)
	t.equip("hat", wizard, B)
	t.equip("hat", wizard, C)
	t.equip("face", shades, B)
	t.equip("character", pony, C)
	_check(t.sync_counts({"hat_wizard": 2, "face_shades": 1, "char_corgi": 1}, prizes) and t.outfit_of(A).hat == "hat_wizard" and t.outfit_of(B).hat == "hat_wizard"
		and t.outfit_of(C).hat == "", "3 → 2 頂：最後那隻（C）卸下，A、B 留著")
	_check(t.sync_counts({"hat_wizard": 1, "face_shades": 1, "char_corgi": 1}, prizes) and t.outfit_of(A).hat == "hat_wizard" and t.outfit_of(B).hat == ""
		and t.outfit_of(B).face == "face_shades", "2 → 1 頂：預設帳號 A 留著，B 卸下（B 的墨鏡不動）")
	_check(t.sync_counts({"hat_wizard": 1, "char_corgi": 1}, prizes) and t.outfit_of(B).face == "" and t.outfit_of(C).character == "char_corgi",
		"墨鏡沒了：B 卸下；小馬還在")
	_check(t.sync_counts({"hat_wizard": 1}, prizes) and t.outfit_of(C).character == "" and t.equipped.hat == "hat_wizard", "小馬沒了：C 換回母雞")
	_check(t.sync_counts({}, prizes) and t.equipped.hat == "" and t.worn_count("hat_wizard") == 0, "全沒了：都卸下")
	var off := Inventory.new("")
	off.set_accounts([A, B], A, prizes)
	off.items = {"hat_wizard": 1}
	off.equip("hat", wizard, B)
	off.set_accounts([A], A, prizes)   # B 那家關掉
	_check(off.outfit_of(B).hat == "hat_wizard" and off.worn_count("hat_wizard") == 0 and off.can_wear(wizard, A) and off.spare_of("hat_wizard") == 1,
		"沒有雞的帳號：那套留著，但不占件數")
	off.equip("hat", wizard, A)
	_check(off.set_accounts([A, B], A, prizes) and off.equipped.hat == "hat_wizard" and off.outfit_of(B).hat == "", "B 開回來：只有 1 頂，A 留著、B 卸下")

	print("[5] 旁邊的雞畫自己那一套")
	var cfg := AppConfig.new()
	var home := _tmp.path_join("ag")
	DirAccess.make_dir_recursive_absolute(home.path_join("brain"))
	var coop := CoopHen.new()
	coop.setup(cfg, {"id": B, "service": "antigravity", "dir": home, "letter": "A", "order": 0, "label": "Antigravity"})
	get_root().add_child(coop)
	await process_frame
	var hen_nest: Texture2D = coop.nest.texture
	var pony_dir := PrizeTable.character_dir(pony)
	var look := Inventory.new("")
	look.set_accounts([A, B], A, prizes)
	look.items = {"char_corgi": 1, "hat_wizard": 1, "face_shades": 1}
	look.equip("hat", wizard, B)
	coop.apply_outfit(look.outfit_of(B), prizes)
	_check(coop.hen.character_dir() == "" and coop._shown.hat == "hat_wizard" and coop.hen.feather().a > 0.0 and coop.nest.texture == hen_nest,
		"雞 + 巫師帽：帽子戴上、羽毛是牠那家的顏色、雞的窩")
	look.equip("character", pony, B)
	coop.apply_outfit(look.outfit_of(B), prizes)
	_check(coop.hen.character_dir() == pony_dir, "換成小馬：角色包換了")
	_check(coop.nest.texture != hen_nest and coop.nest.texture.resource_path.begins_with(pony_dir) and coop.nest_front.texture.resource_path.begins_with(pony_dir)
		and not coop.nest_front.region_enabled, "小馬的家（nest.png / nest_front.png 用角色包的）")
	_check(bool(pony.get("accessories", true)) and coop._shown.hat == "hat_wizard" and look.outfit_of(B).hat == "hat_wizard", "corgi wears accessories: the wizard hat is drawn on it (open-source edition has no accessories:false pet)")
	_check(coop.hen.feather().a == 0.0, "角色包不染羽毛")
	var pv := HenLook.look_of(cfg, prizes, look.outfit_of(B), coop.hen)
	_check(String(pv.get("dir", "")) == pony_dir and (pv.acc as Dictionary).has("hat"), "preview / share card: the corgi's rig with its hat")
	coop.apply_outfit(look.outfit_of(A), prizes)   # 另一個帳號那套（空的）= 母雞
	_check(coop.hen.character_dir() == "" and coop.nest.texture == hen_nest and coop._shown.hat == "" and coop.hen.feather().a > 0.0, "換回母雞：窩、羽毛色回來，沒戴帽子")
	look.unequip("character", B)
	look.equip("face", shades, B)
	coop.apply_outfit(look.outfit_of(B), prizes, "auto")
	_check(coop.hen.character_dir() == "" and coop._shown.hat == "hat_wizard" and coop._shown.face == "face_shades" and coop._outfit == {"hat": "hat_wizard", "face": "face_shades"},
		"B 換回母雞（show = auto）：帽子、墨鏡畫出來")
	var pv2 := HenLook.look_of(cfg, prizes, look.outfit_of(B), coop.hen)
	_check((pv2.acc as Dictionary).has("hat") and (pv2.acc as Dictionary).has("face") and String(pv2.dir) == cfg.hen_dir, "小預覽：雞的骨架、帽子＋墨鏡")
	for i in 5:
		await process_frame
	coop.queue_free()

	print("[6] 收藏頁：幫誰換裝")
	var d := Inventory.new("")
	d.set_accounts([A, B], A, prizes)
	d.items = {"hat_wizard": 1, "hat_party": 2, "char_corgi": 1}
	d.equip("hat", wizard, A)
	d.equip("hat", party, A)   # 換成派對帽：巫師帽空出來
	d.equip("hat", wizard, B)
	var dash := Dashboard.new()
	get_root().add_child(dash)
	dash.set_data(d, prizes)
	dash._build_inv_page()
	var page: Control = dash._pages[Dashboard.TAB_INV]
	_check(not (page.get_child(0) is HFlowContainer), "只有一隻雞：收藏頁上面什麼都不多")
	dash._build_pets_page()
	_check(not (dash._pages[Dashboard.TAB_PETS].get_child(0) is HFlowContainer), "只有一隻雞：寵物頁也一樣")
	var picked: Array = []
	dash.hen_selected.connect(func(id: String) -> void: picked.append(id))
	var hens := [{"id": B, "label": "Antigravity", "color": Color.SKY_BLUE}, {"id": A, "label": "Claude", "color": Color.ORANGE}]
	dash.set_hens(hens, A)
	dash._build_inv_page()
	var bar := page.get_child(0) as HFlowContainer
	_check(bar != null and bar.get_child_count() == 2, "兩隻雞：收藏頁上面一排兩顆")
	if bar != null:
		(bar.get_child(0) as Button).pressed.emit()
		_check(picked == [B], "點 Antigravity：發 hen_selected（%s）" % [picked])
	var cell_a := dash._make_cell(wizard, false)
	var names := "Antigravity"
	_check(cell_a.disabled and cell_a.tooltip_text.contains(Lang.t("：每一件都穿在別隻身上了（%s）") % names),
		"幫 A 換裝：巫師帽（B 戴著唯一那頂）變暗不能點，寫誰戴著（%s）" % cell_a.tooltip_text)
	var cell_p := dash._make_cell(party, false)
	_check(not cell_p.disabled, "派對帽（A 自己戴著）照常")
	cell_a.free()
	cell_p.free()
	dash.set_hens(hens, B)
	var cell_b := dash._make_cell(wizard, false)
	var cell_bp := dash._make_cell(party, false)
	_check(not cell_b.disabled and dash._inv.is_equipped("hat_wizard", dash._acct), "幫 B 換裝：巫師帽是牠戴著的，可以點（試脫）")
	_check(not cell_bp.disabled, "派對帽 2 頂、A 戴 1 頂：B 還能戴")
	cell_b.free()
	cell_bp.free()
	dash._build_pets_page()
	_check(dash._pages[Dashboard.TAB_PETS].get_child(0) is HFlowContainer, "寵物頁上面也有那排")
	var asked: Array = []
	dash.equip_requested.connect(func(slot: String, it: Dictionary) -> void: asked.append([slot, String(it.id)]))
	dash._on_pet(pony)
	_check(asked == [["character", "char_corgi"]], "寵物頁點小馬：發 equip_requested（Main 換的是選的那隻）")
	d.equip("character", pony, B)
	asked.clear()
	dash._on_pet(pony)
	_check(asked.is_empty(), "B 已經是小馬：再點沒事")
	dash.set_hens(hens, A)
	dash._on_pet(pony)
	_check(asked == [["character", "char_corgi"]], "切到 A：A 還是母雞，點小馬照發（寵物每隻都能用）")
	dash.queue_free()
	await process_frame

	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)
