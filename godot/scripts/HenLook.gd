class_name HenLook
extends RefCounted
## 一套裝備（Inventory 的裝備欄 eq）畫在一隻雞身上要用的東西（2026-12-10 per-hen-outfits：每個帳號那隻各穿各的，
## 主視窗 Main._apply_equipment 跟旁邊的 CoopHen.apply_outfit 共用這裡的規則，收藏頁的小預覽、分享卡也是）。
## 純函式，不碰存檔。

const PLACEMENT_KEYS := ["offset", "tilt_deg", "lean_deg", "scale", "clip_behind", "flash_sec", "behind_head"]   # prizes.json 配件的位置欄位（HenRig.set_accessory）；flash_image 另外載成 flash_tex

static var _missing := {}   # 還沒畫的配件圖：只印一次


## 這套的角色包資料夾（"" = 雞）：命令列 --character 蓋過收藏庫。
static func char_dir(cfg: AppConfig, prizes: PrizeTable, eq: Dictionary) -> String:
	if cfg.character != "":
		return cfg.characters_dir + cfg.character + "/"
	var character: Dictionary = prizes.by_id.get(String(eq.get("character", "")), {})
	return "" if character.is_empty() else PrizeTable.character_dir(character)


## 這件配件跟這個角色是否相容（角色標 "accessories": false 或 "incompatible_accessories" 列出該 id 時不相容）。
static func is_compatible(ch: Dictionary, item_id: String) -> bool:
	if ch.is_empty():
		return true
	if not bool(ch.get("accessories", true)):
		return false
	var bad: Variant = ch.get("incompatible_accessories", [])
	return not (bad is Array and bad.has(item_id))


## 這一欄要畫哪件：明確裝的配件優先；空著才用皮膚的招牌配件補（角色在身上時皮膚不算；
## 角色標 "accessories": false 或 "incompatible_accessories" 時不穿，除非命令列 --character 審圖）。char_on = 那隻現在真的是角色包。
static func slot_item(cfg: AppConfig, prizes: PrizeTable, eq: Dictionary, skin: Dictionary, slot: String, char_on: bool) -> Dictionary:
	var ch: Dictionary = {}
	if char_on and cfg.character == "":
		ch = prizes.by_id.get(String(eq.get("character", "")), {})
		if not bool(ch.get("accessories", true)):
			return {}
	var acc: Dictionary = prizes.by_id.get(String(eq.get(slot, "")), {})
	if not acc.is_empty() and not is_compatible(ch, String(acc.get("id", ""))):
		return {}
	if acc.is_empty() and not char_on and skin.has("image") and String(skin.get("slot", "")) == slot:
		acc = skin   # 皮膚的招牌配件補這個空位（位置欄位 / by_level 同配件）
	return acc


## 配件貼圖：有畫好的圖（accessory_dir/<item.image>）就用；沒有就依 slot 畫剪影（顏色 = 物品色）。
static func accessory_texture(cfg: AppConfig, slot: String, item: Dictionary) -> Texture2D:
	var file := String(item.get("image", ""))
	if file != "":
		var p := cfg.accessory_dir + file
		if ResourceLoader.exists(p):
			return load(p)
		if not _missing.has(p):
			_missing[p] = true
			print("[prize] 配件 %s 的圖還沒畫（%s），先用剪影" % [item.get("id", "?"), p])
	return PrizeArt.make_accessory_texture(slot, PrizeTable.item_color(item), Hen.K)


## 配件的位置欄位原樣往下傳；by_level：{"4": {...}} 某一級個別覆寫，其中 image 換成載好的 tex。
static func placement_for(acc: Dictionary, accessory_dir: String) -> Dictionary:
	var placement := {"id": String(acc.get("id", ""))}   # HenRig：角色包 anchors 的 hat_fit 照物品 id 查
	for key in PLACEMENT_KEYS:
		if acc.has(key):
			placement[key] = acc[key]
	# flash_image：咬一口／點雞時短暫換成這張（雷射眼）
	if acc.has("flash_image") and ResourceLoader.exists(accessory_dir + String(acc["flash_image"])):
		placement["flash_tex"] = load(accessory_dir + String(acc["flash_image"]))
	# front_image：neck 配件的前領那層（皮夾克），畫在頭前面、固定在身體上
	if acc.has("front_image") and ResourceLoader.exists(accessory_dir + String(acc["front_image"])):
		placement["front_tex"] = load(accessory_dir + String(acc["front_image"]))
	# front_facing：{image, offset, tilt_deg, scale…}（2026-12-14 David：章魚面向我們，側面的領結戴起來是歪的）——
	# anchors.json 那一級標 "front_facing": true 的角色改用這一組（正面畫的圖，HenRig._build_accessory）；其他角色照舊。
	var front: Variant = acc.get("front_facing")
	if front is Dictionary:
		var fentry := {}
		for key in PLACEMENT_KEYS:
			if front.has(key):
				fentry[key] = front[key]
		var fimg := accessory_dir + String(front.get("image", ""))
		if front.has("image") and ResourceLoader.exists(fimg):
			fentry["tex"] = load(fimg)
			var ffront := accessory_dir + String(front.get("front_image", ""))
			if String(front.get("front_image", "")) != "" and ResourceLoader.exists(ffront):
				fentry["front_tex"] = load(ffront)   # 項鍊：頭前面那一段（同 front_image）
			placement["front_facing"] = fentry   # 圖還沒畫就不換（照舊戴側面那張）
	var by_level := {}
	var raw_levels: Dictionary = acc.get("by_level", {})
	for lv in raw_levels:
		var o: Dictionary = raw_levels[lv]
		var entry := {}
		for key in PLACEMENT_KEYS:
			if o.has(key):
				entry[key] = o[key]
		var p := accessory_dir + String(o.get("image", ""))
		if o.has("image") and ResourceLoader.exists(p):
			entry["tex"] = load(p)
		var fp := accessory_dir + String(o.get("flash_image", ""))
		if o.has("flash_image") and ResourceLoader.exists(fp):
			entry["flash_tex"] = load(fp)
		var fr := accessory_dir + String(o.get("front_image", ""))
		if o.has("front_image") and ResourceLoader.exists(fr):
			entry["front_tex"] = load(fr)
		by_level[int(lv)] = entry
	placement["by_level"] = by_level
	return placement


## 這套在這隻（h 現在的骨架、角色）身上每一欄畫哪件：{slot: 物品}，沒有的欄不列。
static func drawn(cfg: AppConfig, prizes: PrizeTable, eq: Dictionary, h: Hen) -> Dictionary:
	var char_on := h.character_dir() != ""
	var skin: Dictionary = prizes.by_id.get(String(eq.get("skin", "")), {})
	var out := {}
	for slot in PrizeTable.ACCESSORY_SLOTS:
		var item := slot_item(cfg, prizes, eq, skin, slot, char_on)
		if not item.is_empty():
			out[slot] = item
	return out


## 收藏頁小預覽（OutfitPreview）、分享卡要畫的樣子：跟 h 同一套骨架、同一級，穿上 eq 那套
## （配件、皮膚招牌配件補空位、皮膚染色）。畫不出切件骨架回空字典。
static func look_of(cfg: AppConfig, prizes: PrizeTable, eq: Dictionary, h: Hen) -> Dictionary:
	var dir := h.rig_dir()
	if dir == "":
		return {}
	var char_on := h.character_dir() != ""
	var skin: Dictionary = prizes.by_id.get(String(eq.get("skin", "")), {})
	var acc := {}
	var items := drawn(cfg, prizes, eq, h)
	for slot in items:
		acc[slot] = {"tex": accessory_texture(cfg, slot, items[slot]), "placement": placement_for(items[slot], cfg.accessory_dir)}
	var tint := Color.WHITE
	if not skin.is_empty() and not char_on:
		tint = Color.html(String(skin.get("tint", "#ffffff")))
	return {"dir": dir, "level": h.shown_level(), "acc": acc, "tint": tint}
