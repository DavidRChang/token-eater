class_name Inventory
extends RefCounted
## 本機收藏庫（DESIGN §11，M2）：持有物品堆疊數、裝備欄（PrizeTable.SLOTS：skin / eat_anim / nest_deco / hat / face / neck / character）、開蛋與合成次數。
## 2026-10-09 角色（character）跟皮膚互斥：換上角色卸皮膚、換上皮膚卸角色；角色在身上時拿到皮膚不自動裝備（開蛋不會把粉絲角色擠掉）。
## 存檔 repo 根的 inventory.json，原子寫入同 GameState；path 空字串 = 只在記憶體（tail 測試模式，不污染玩家存檔）。
## 2026-10-16 David（juice pass 1b）：獎品不再自己穿上——收藏頁看得到的物品（有圖的帽／臉／頸／皮膚）拿到時標 NEW，
## 玩家在收藏頁試穿、按「穿上」才換（Outfit.gd、Main）；收藏頁沒有的（吃法、沒圖的皮膚／窩飾）照舊空欄就自動裝上。
## Steam 模式（2026-11-18：打包版、開發期 --steam）收藏以 Steam Inventory 為準，存成 inventory.steam.json 當快取（sync_counts 對齊）；
## 裝備、NEW、開蛋／合成次數只在本機。
## 2026-12-07 David：寵物（type = character）改成解鎖制——items[id] >= 1 = 解鎖（is_unlocked），不顯示件數、不能合成，
## 本機擲骰不再擲出已解鎖的（unlocked_pets）；在 Dashboard 的寵物頁換（equipped.character，空字串 = 預設母雞）。
## 2026-12-10 Boss 交接單 per-hen-outfits（David）：每個帳號（每隻雞）自己一套——equipped_by：帳號 id -> 裝備欄；
##   equipped = 預設帳號（primary）那一套（舊存檔只有 equipped：set_accounts 第一次知道帳號時歸給預設帳號）。
##   每個方法最後的 acct = 哪個帳號；不給（""）= 預設帳號，舊的呼叫法照舊。
##   一件只能穿在一隻身上（David：strict 1-per-copy）：有 N 件、別隻已經穿了 K 件，K < N 才能再穿（can_wear）；
##   寵物（character）是解鎖制，解鎖了每隻都能用。合成能放的 = 持有數 − 所有雞身上穿的（spare_of）。
##   Steam 收藏變少：多穿的卸下，預設帳號那隻優先留著（enforce_copies）。
##   只算現在有雞的帳號（active；關掉的那家留著它那套，不占件數，開回來時多的才卸）。

const VERSION := 1

var path: String
var items := {}                 # id -> 數量
var equipped := _empty_equipped()   # 預設帳號那一套
var equipped_by := {}           # 帳號 id -> 裝備欄（預設帳號那筆跟 equipped 是同一份）
var primary := ""               # 預設帳號的 id（"" = 還不知道有哪些帳號：equipped 就是預設那套）
var active: Array = []          # 現在有雞的帳號 id（空 = 不管，equipped_by 裡的都算）
var eggs_opened := 0
var crafted := 0
var unseen := {}                # 新拿到、還沒在收藏頁點過的（NEW 標籤）：id -> true
var starter := {}               # free starter pets picked on the first launch (StarterPicker; id -> true): unlocked for good, kept apart from items so a Steam sync (sync_counts) never takes them away
var custom_ids := {}            # players' own pets found in <data_dir>/custom_pets/ (CustomPets; id -> true): always unlocked, never saved in items


func _init(p: String = "") -> void:
	path = p


static func _empty_equipped() -> Dictionary:
	var d := {}
	for slot in PrizeTable.SLOTS:
		d[slot] = ""
	return d


func to_json() -> Dictionary:
	return {
		"version": VERSION,
		"items": items.duplicate(),
		"equipped": equipped.duplicate(),
		"equipped_by": _by_json(),
		"primary": primary,
		"eggs_opened": eggs_opened,
		"crafted": crafted,
		"new": unseen.keys(),
		"starter": starter.keys(),
	}


func _from_json(raw: Dictionary) -> void:
	items = {}
	var it = raw.get("items", {})
	if it is Dictionary:
		for k in it:
			var n := int(it[k])
			if n > 0:
				items[String(k)] = n
	equipped = _empty_equipped()   # 舊存檔沒有新欄位（hat / face / back）就留空
	var eq = raw.get("equipped", {})
	if eq is Dictionary:
		for slot in equipped:
			equipped[slot] = String(eq.get(slot, ""))
	equipped_by = {}   # 舊存檔沒有：只有 equipped，之後 set_accounts 歸給預設帳號
	primary = String(raw.get("primary", ""))
	var by = raw.get("equipped_by", {})
	if by is Dictionary:
		for acct in by:
			if not (by[acct] is Dictionary) or String(acct) == "":
				continue
			var d := _empty_equipped()
			for slot in d:
				d[slot] = String(by[acct].get(slot, ""))
			equipped_by[String(acct)] = d
	if primary != "":
		if equipped_by.has(primary):
			equipped = equipped_by[primary]
		else:
			equipped_by[primary] = equipped
	eggs_opened = int(raw.get("eggs_opened", 0))
	crafted = int(raw.get("crafted", 0))
	starter = {}
	var st = raw.get("starter", [])
	if st is Array:
		for id in st:
			if String(id) != "":
				starter[String(id)] = true
	unseen = {}   # 舊存檔沒有 "new"：沒有 NEW
	var nw = raw.get("new", [])
	if nw is Array:
		for id in nw:
			if items.has(String(id)):
				unseen[String(id)] = true


## 讀 inventory.json，壞了退回 .bak；都沒有就空收藏庫。
func load() -> void:
	if path.is_empty():
		return
	for p in [path, path + ".bak"]:
		if not FileAccess.file_exists(p):
			continue
		var parsed = SaveSeal.unwrap(PyCompat.read_json(p), p)   # 打包版：封條不對 = 讀不到
		if parsed is Dictionary:
			if p != path:
				print("[inventory] %s 損毀，已從 %s 還原" % [path.get_file(), p.get_file()])
			_from_json(parsed)
			return
		print("[inventory] %s 讀取失敗" % p.get_file())


func save() -> void:
	if path.is_empty():
		return
	PyCompat.write_json_atomic(path, SaveSeal.wrap(to_json()))


func count_of(id: String) -> int:
	if custom_ids.has(id):
		return 1   # a custom pet whose folder is there = unlocked (not a Steam / egg item, so it is not in items)
	var n := int(items.get(id, 0))
	return maxi(n, 1) if starter.has(id) else n   # a starter pet is unlocked even with none in items (Steam)


## PrizeTable.refresh_custom_pets: which custom pets exist right now. Any hen still wearing a custom pet whose folder is
## gone goes back to the default hen (character = ""). Saves and returns true when an outfit changed.
func set_custom_pets(ids: Dictionary) -> bool:
	custom_ids = ids.duplicate()
	var changed := false
	var all: Array = [equipped]
	for acct in equipped_by:
		if not is_same(equipped_by[acct], equipped):
			all.append(equipped_by[acct])
	for eq: Dictionary in all:
		var id := String(eq.get("character", ""))
		if id.begins_with(CustomPets.ID_PREFIX) and not custom_ids.has(id):
			print("[custom_pets] \"%s\" was equipped but its folder is gone: back to the default hen" % id.trim_prefix(CustomPets.ID_PREFIX))
			eq["character"] = ""
			changed = true
	if changed:
		save()
	return changed


func total_items() -> int:
	var n := 0
	for id in items:
		n += int(items[id])
	return n


## 這個帳號那隻（不給 = 預設帳號）身上有沒有穿這件。
func is_equipped(id: String, acct := "") -> bool:
	return id != "" and id in outfit_of(acct).values()


# ---------------------------------------------------------------- 每個帳號一套（2026-12-10）

func _by_json() -> Dictionary:
	var out := {}
	for acct in equipped_by:
		out[acct] = (equipped_by[acct] as Dictionary).duplicate()
	if primary != "":
		out[primary] = equipped.duplicate()
	return out


## 內部的鍵："" = 預設帳號（equipped），其他 = equipped_by 的鍵。
func _key(acct: String) -> String:
	return "" if acct == primary else acct


## 這個帳號那一套（不給、或預設帳號 = equipped；還沒換過裝的帳號 = 全空的一套，不存）。回傳的是存著的那份，別直接改。
func outfit_of(acct := "") -> Dictionary:
	var k := _key(acct)
	if k == "":
		return equipped
	return equipped_by[k] if equipped_by.has(k) else _empty_equipped()


func _set_outfit(acct: String, eq: Dictionary) -> void:
	var k := _key(acct)
	if k == "":
		equipped = eq
		if primary != "":
			equipped_by[primary] = eq
	else:
		equipped_by[k] = eq


## 算件數的那幾個帳號（內部的鍵），優先的在前：預設帳號，再來現在有雞的（照 active 的順序；active 空 = equipped_by 裡的都算）。
func _counted() -> Array:
	var out: Array = [""]
	if active.is_empty():
		for acct in equipped_by:
			if acct != primary:
				out.append(acct)
	else:
		for acct in active:
			if String(acct) != primary and String(acct) != "" and equipped_by.has(String(acct)) and not out.has(String(acct)):
				out.append(String(acct))
	return out


## 現在有哪幾隻穿著這件（帳號 id；預設帳號還不知道 id 時是 ""）。except = 這個帳號不算（不給 = 都算；要排除預設帳號傳 primary）。
func wearers(id: String, except = null) -> Array:
	var out: Array = []
	if id == "":
		return out
	var skip := "\n" if except == null else _key(String(except))
	for k in _counted():
		if k != skip and id in outfit_of(k).values():
			out.append(primary if k == "" else k)
	return out


## 所有雞身上一共穿了幾件這個。
func worn_count(id: String) -> int:
	return wearers(id).size()


## 別隻（acct 以外；不給 = 預設帳號以外）身上穿了幾件這個。
func worn_count_other(id: String, acct := "") -> int:
	return wearers(id, acct).size()


## 這個帳號那隻還能不能穿這件（已經穿著的也算能）：要持有；寵物解鎖了每隻都能用；其他的一件只能穿在一隻身上——
## 別隻穿走的件數要比持有數少（worn_count_other < count_of）。
func can_wear(item: Dictionary, acct := "") -> bool:
	var id := String(item.get("id", ""))
	if id == "" or count_of(id) <= 0:
		return false
	if PrizeTable.is_pet(item):
		return true
	return worn_count_other(id, acct) < count_of(id)


## Main 找到帳號、開關哪一家之後叫：ids = 現在有雞的帳號，default_id = 預設帳號該是誰（預設的 Claude 有雞就是它，不然第一隻）。
## 預設帳號定了就不換，除非它沒有雞了：這時換成 default_id——它還沒有自己的一套就把原本那套帶過去（只有一隻雞的玩家換一家用，衣服跟著），
## 有的話各穿各的。舊存檔（只有 equipped）第一次到這裡 = 那套歸給預設帳號。
## 剛開回來的那家占的件數超過持有數就卸下（enforce_copies，目錄裡沒有、沒持有的照舊留著）。有變才存檔，回傳有沒有變。
func set_accounts(ids: Array, default_id: String, prizes: PrizeTable = null) -> bool:
	var changed := false
	active = ids.map(func(a): return String(a))
	if default_id != "" and primary != default_id and (primary == "" or not active.has(primary)):
		if primary == "":
			if equipped_by.has(default_id):   # 還不知道預設帳號時就幫這個帳號換過裝（測試）：它那套留著
				equipped = equipped_by[default_id]
		elif equipped_by.has(default_id):
			equipped_by[primary] = equipped
			equipped = equipped_by[default_id]
		else:
			equipped_by.erase(primary)
		primary = default_id
		equipped_by[primary] = equipped
		changed = true
	if prizes != null and enforce_copies(prizes, false, false):
		changed = true
	if changed:
		save()
	return changed


## 穿的件數不能超過持有數：照 _counted 的順序（預設帳號最先）一隻一隻數，超過的那隻卸下（寵物只要解鎖著就留）。
## drop_missing（Steam 對過收藏之後）：沒持有的一律卸下，沒有雞的帳號那套也一樣。回傳有沒有變；do_save = 有變就存檔。
func enforce_copies(prizes: PrizeTable, drop_missing := true, do_save := true) -> bool:
	var changed := false
	var used := {}
	for k in _counted():
		var eq := outfit_of(k)
		for slot in eq:
			var id := String(eq[slot])
			if id == "":
				continue
			var n := count_of(id)
			if n <= 0:
				if drop_missing:
					eq[slot] = ""
					changed = true
				continue
			if PrizeTable.is_pet(prizes.by_id.get(id, {})):
				continue
			if int(used.get(id, 0)) >= n:
				eq[slot] = ""
				changed = true
			else:
				used[id] = int(used.get(id, 0)) + 1
	if drop_missing:
		for acct in equipped_by:
			var eq: Dictionary = equipped_by[acct]
			for slot in eq:
				if String(eq[slot]) != "" and count_of(String(eq[slot])) <= 0:
					eq[slot] = ""
					changed = true
	if changed and do_save:
		save()
	return changed


## 寵物解鎖了沒（2026-12-07 David：寵物 = 解鎖制）：底下照舊是 items[id] >= 1（舊存檔、Steam 收藏庫的物品都直接算數），
## 介面上不寫件數、不能拿去合成。
func is_unlocked(id: String) -> bool:
	return count_of(id) >= 1


## 已經解鎖的寵物（id -> true）：本機／試玩版開蛋、合成擲骰時傳給 PrizeTable.roll／roll_rarity 的 exclude，不再擲出重複的寵物。
func unlocked_pets(prizes: PrizeTable) -> Dictionary:
	var out := {}
	for id in items.keys() + starter.keys():
		if count_of(id) >= 1 and PrizeTable.is_pet(prizes.by_id.get(id, {})):
			out[id] = true
	return out


## First launch (2026-12-13 David): the pet the player picked in the StarterPicker is unlocked for free, for good.
## Kept in `starter` (saved), not in items: in Steam mode items mirrors the Steam inventory and a sync would drop it;
## count_of / is_unlocked / unlocked_pets all see it. Not marked NEW (the player just picked it). Pets only. Saves.
func grant_starter(item: Dictionary) -> bool:
	var id := String(item.get("id", ""))
	if id == "" or not PrizeTable.is_pet(item) or PrizeTable.is_custom(item):
		return false
	starter[id] = true
	save()
	return true


## 拿到一件：堆疊 +1。listable = 收藏頁看得到（PrizeTable.has_art）：不自動穿上（2026-10-16 David：獎品不自己換裝），第一件標 NEW；
## 不是：照舊有裝備欄且該欄空著就自動裝備（§11 第 4 步；收藏頁選不到，不自動就永遠用不到）。回傳是否自動裝備了。存檔。
func grant(item: Dictionary, listable: bool) -> bool:
	var id := String(item.get("id", ""))
	if id.is_empty():
		return false
	var first := count_of(id) == 0
	items[id] = int(items.get(id, 0)) + 1
	var auto := false
	if listable:
		if first:
			unseen[id] = true
	else:
		var slot := PrizeTable.slot_of(item)
		var blocked := slot == "skin" and String(equipped.get("character", "")) != ""
		if slot != "" and String(equipped.get(slot, "")) == "" and not blocked and can_wear(item):
			equipped[slot] = id
			auto = true
			if slot == "character":
				equipped["skin"] = ""
	save()
	return auto


func is_new(id: String) -> bool:
	return unseen.has(id)


func has_new() -> bool:
	return not unseen.is_empty()


## 收藏頁點過了：拿掉 NEW（有變才存檔）。
func mark_seen(id: String) -> bool:
	if not unseen.erase(id):
		return false
	save()
	return true


## 裝備：必須持有且物品型別對得上該欄、別隻沒把每一件都穿走（can_wear）。成功回 true。acct = 哪個帳號那隻（不給 = 預設帳號）。
## 2026-09-27 David 定：換上同部位的裝飾品要自動取代，不用先卸下——皮膚帶招牌配件（image + slot）時，
## 該部位已裝的配件一起卸下（否則配件優先、頭盔／金冠看不到，玩家得先點帽子取下）。
func equip(slot: String, item: Dictionary, acct := "") -> bool:
	var eq := outfit_of(acct)
	if not eq.has(slot) or PrizeTable.slot_of(item) != slot or not can_wear(item, acct):
		return false
	_set_outfit(acct, equip_rules(eq, slot, item))
	save()
	return true


## 穿上的規則（不存檔、回傳新的一份，試穿預覽也用）：角色、皮膚互斥；皮膚的招牌配件擠掉同部位的配件。
static func equip_rules(eq: Dictionary, slot: String, item: Dictionary) -> Dictionary:
	var out := eq.duplicate()
	out[slot] = String(item.get("id", ""))
	if slot == "character":
		out["skin"] = ""
	elif slot == "skin" and out.has("character"):
		out["character"] = ""
	var piece := skin_piece_slot(item)
	if piece != "" and out.has(piece):
		out[piece] = ""
	return out


static func unequip_rules(eq: Dictionary, slot: String) -> Dictionary:
	var out := eq.duplicate()
	if out.has(slot):
		out[slot] = ""
	return out


## 一次換成整套（收藏頁按「穿上」）：有換的欄都要持有、型別對得上；有一欄不合就整套不換。存檔。
## 沒換的欄不檢查（2026-10-18 Daniel 按「穿上」都沒反應）：舊存檔裡穿著已經從目錄拿掉的東西（10-05 刪掉的窩飾 straw 等、
## skin_cyber），以前每次都整套被擋掉；那一欄照舊留著，只是不再擋別欄。
## 2026-12-10：有換的欄還要 can_wear（別隻沒把每一件都穿走）。acct = 哪個帳號那隻（不給 = 預設帳號）。
func set_equipped(target: Dictionary, prizes: PrizeTable, acct := "") -> bool:
	var eq := outfit_of(acct)
	for slot in target:
		if not eq.has(slot):
			return false
		var id := String(target[slot])
		if id == "" or id == String(eq[slot]):
			continue
		var it: Dictionary = prizes.by_id.get(id, {})
		if it.is_empty() or PrizeTable.slot_of(it) != slot or not can_wear(it, acct):
			return false
	var out := eq.duplicate()
	for slot in target:
		out[slot] = String(target[slot])
	_set_outfit(acct, out)
	save()
	return true


## 皮膚的招牌配件占哪個配件欄（"hat" / "face" / "neck"）；不是皮膚、沒有招牌配件回 ""。
static func skin_piece_slot(item: Dictionary) -> String:
	if PrizeTable.slot_of(item) != "skin" or not item.has("image"):
		return ""
	return String(item.get("slot", ""))


## 讀檔後：穿在不對的欄位的物品搬回它現在的欄（2026-10-19 David：武士雞、鎏金母雞從皮膚改成帽子，舊存檔還穿在皮膚欄）。
## 那一欄空著就搬過去，不空就只從舊欄卸下（本來就是那件配件優先畫，樣子不變）；目錄裡沒有的照舊留著。有改才存檔。
func fix_slots(prizes: PrizeTable) -> void:
	var changed := false
	var all: Array = [equipped]
	for acct in equipped_by:
		if not is_same(equipped_by[acct], equipped):
			all.append(equipped_by[acct])
	for eq: Dictionary in all:
		for slot in eq:
			var it: Dictionary = prizes.by_id.get(String(eq[slot]), {})
			var real := PrizeTable.slot_of(it)
			if real == "" or real == slot:
				continue
			if String(eq.get(real, "")) == "":
				eq[real] = String(it.id)
			eq[slot] = ""
			changed = true
	if changed:
		save()


func unequip(slot: String, acct := "") -> void:
	var eq := outfit_of(acct)
	if not eq.has(slot) or String(eq[slot]) == "":
		return
	_set_outfit(acct, unequip_rules(eq, slot))
	save()


## 這件還能拿去合成幾件：持有數，每隻雞身上穿著的那幾件都保留不能放（2026-12-10：別隻穿著的也不能合掉）。
func spare_of(id: String) -> int:
	return maxi(count_of(id) - worn_count(id), 0)


## 合成格 pot 裡已經放了這些 id，再放一件 id 合不合規則。
## 規則（2026-09-18）：最多 craft_cost 件、全部同稀有度（第一件決定）、該稀有度還有下一級、每種都不超過 spare_of。
## 寵物永遠不能放（2026-12-07：寵物是解鎖的，不是材料；Steam 收藏庫裡就算有兩隻也一樣）。
func can_add_to_craft(prizes: PrizeTable, pot: Array, id: String) -> bool:
	var it: Dictionary = prizes.by_id.get(id, {})
	if not prizes.valid or it.is_empty() or PrizeTable.is_pet(it) or pot.size() >= prizes.craft_cost or pot.count(id) >= spare_of(id):
		return false
	if pot.is_empty():
		return prizes.next_rarity(String(it.rarity)) != ""
	return String(it.rarity) == prizes.rarity_of(String(pot[0]))


## 這組 ids（玩家放進合成格的物品，可重複）合得出來的稀有度；不合規則（can_add_to_craft 一件件放不進去、或不是剛好 craft_cost 件）回空字串。
func craft_target(prizes: PrizeTable, ids: Array) -> String:
	if not prizes.valid or ids.size() != prizes.craft_cost:
		return ""
	var pot: Array = []
	for id in ids:
		if not can_add_to_craft(prizes, pot, String(id)):
			return ""
		pot.append(String(id))
	return prizes.next_rarity(prizes.rarity_of(pot[0]))


## 合成：扣掉 ids 這 cost 件，抽一件高一級稀有度的物品並 grant。回傳拿到的物品（不合規則回空、什麼都不扣）。
## 本機模式用；Steam 模式由 Steam 的 exchange 配方抽，結果回來才 apply_craft。已經解鎖的寵物不會再合出來（unlocked_pets）。
func craft(prizes: PrizeTable, rng: RandomNumberGenerator, ids: Array) -> Dictionary:
	var to := craft_target(prizes, ids)
	if to == "":
		return {}
	var item := prizes.roll_rarity(rng, to, unlocked_pets(prizes))
	if item.is_empty():
		return {}
	apply_craft(ids, item, prizes.has_art(item))
	return item


## 合成的結果寫進收藏庫：扣掉 ids（每個 id 一件）、合成次數 +1、grant 成品。存檔。
func apply_craft(ids: Array, item: Dictionary, listable: bool) -> void:
	for id in ids:
		var left := count_of(String(id)) - 1
		if left > 0:
			items[String(id)] = left
		else:
			items.erase(String(id))
			unseen.erase(String(id))
	crafted += 1
	grant(item, listable)


## Steam 模式（2026-11-18）：收藏以 Steam 為準，counts = Steam 收藏庫裡每件的數量（prize id -> 數量，窩裡那顆蛋的不算）。
## 本機快取照抄：第一次有（0 → 有）的標 NEW（跟 grant 一樣，只標收藏頁看得到的）；沒了的拿掉 NEW、穿在身上的卸下。
## 目錄裡沒有的 id 不收（沒圖、畫不出來）。有變才存檔，回傳有沒有變。
func sync_counts(counts: Dictionary, prizes: PrizeTable) -> bool:
	var fresh := {}
	for id in counts:
		var n := int(counts[id])
		if n > 0 and prizes.by_id.has(String(id)):
			fresh[String(id)] = n
	if fresh == items:
		return false
	for id in fresh:
		if count_of(id) == 0 and prizes.has_art(prizes.by_id[id]):
			unseen[id] = true
	for id in items:
		if not fresh.has(id):
			unseen.erase(id)
	items = fresh
	enforce_copies(prizes, true, false)   # 沒了的卸下；件數變少、穿的比有的多：多的卸下（預設帳號那隻優先留著）
	save()
	return true
