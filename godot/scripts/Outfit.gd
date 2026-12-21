class_name Outfit
extends RefCounted
## 收藏頁的試穿（juice pass 1b，2026-10-16 David：每次換配件都先預覽成鬼影，按「穿上」才變身）。
## 試穿選擇 = [{slot, id}]：id = 要穿上的那件；id "" = 試脫（脫掉那一欄現在穿的）。
## 純函式，不碰存檔：Main 用來畫預覽、「穿上」時算出要存的那一套；測試直接驗。

## 點了一件（item）之後的新選擇：
##   原本就選了要穿它      → 取消（再點一次 = 不試了）
##   它正穿著              → 那一欄有選別的就回到原樣；沒選就改成試脫它
##   其他                  → 取代那一欄原本的選擇
static func toggle(sel: Array, base: Dictionary, item: Dictionary) -> Array:
	var id := String(item.get("id", ""))
	var slot := PrizeTable.slot_of(item)
	var out: Array = []
	var had := false
	var same := false
	for s in sel:
		if String(s.slot) == slot:
			had = true
			same = String(s.id) == id
			continue
		out.append(s)
	if same:
		return out
	if String(base.get(slot, "")) == id:
		if not had:
			out.append({"slot": slot, "id": ""})
		return out
	out.append({"slot": slot, "id": id})
	return out


## 把選擇照順序套到 base 上（穿／脫的規則同 Inventory，皮膚的招牌配件會擠掉同部位的配件），不存檔。
static func fold(base: Dictionary, sel: Array, prizes: PrizeTable) -> Dictionary:
	var eq := base.duplicate()
	for s in sel:
		var id := String(s.id)
		if id == "":
			eq = Inventory.unequip_rules(eq, String(s.slot))
		else:
			eq = Inventory.equip_rules(eq, String(s.slot), prizes.by_id.get(id, {"id": id}))
	return eq


## 試穿前後比一比：哪些 id 會穿上（"add"）、哪些會脫掉（"remove"）。收藏頁的格子照這個標「試穿」「試脫」。
static func marks(base: Dictionary, eq: Dictionary) -> Dictionary:
	var out := {}
	for slot in eq:
		var a := String(base.get(slot, ""))
		var b := String(eq[slot])
		if a == b:
			continue
		if b != "":
			out[b] = "add"
		if a != "":
			out[a] = "remove"
	return out


## 收藏頁試穿那一排的字：「試穿：巫師帽、墨鏡｜試脫：領結」。
static func summary(prizes: PrizeTable, m: Dictionary) -> String:
	var adds: Array = []
	var removes: Array = []
	for id in m:
		var name := Lang.t(String(prizes.by_id.get(id, {}).get("name", id)))
		if m[id] == "add":
			adds.append(name)
		else:
			removes.append(name)
	var parts: Array = []
	if not adds.is_empty():
		parts.append(Lang.t("試穿：") + Lang.t("、").join(PackedStringArray(adds)))
	if not removes.is_empty():
		parts.append(Lang.t("試脫：") + Lang.t("、").join(PackedStringArray(removes)))
	return Lang.t("｜").join(PackedStringArray(parts))
