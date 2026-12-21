class_name PrizeTable
extends RefCounted
## 獎品目錄（repo 根的 prizes.json，M2）：稀有度權重、合成規則、物品清單。
## 引擎（TokenEngine）與 tail 模式（EventTailer）共用同一份；開蛋擲骰：先依權重抽稀有度，再在該稀有度內均勻抽一件。
## 載入失敗 valid = false、error 說明原因；呼叫端照樣開蛋，只是沒獎品。
## 2026-09-23 David 定：蛋與合成只擲「有畫好的圖」的物品（item.image 在 accessory_dir 存在）；程式畫 placeholder 的皮膚／吃法／窩飾
## 留在目錄裡（收藏庫舊物、fake_events --grant 還認得），但不會再擲出。沒有任何可擲物品的稀有度在抽稀有度時跳過（權重歸其他級），
## 合成的目標級沒有可擲物品就不能合。accessory_dir 傳空字串 = 不過濾（測試權重用）。
## 2026-09-24：皮膚（skin）可帶一件招牌配件：image（accessory_dir 下的檔名）+ slot（hat / face / neck / back），位置欄位同配件；
## 窩飾（nest_deco）的 image 也放 accessory_dir，掛在窩左前緣（Main.NEST_DECO_ANCHOR）。所以有圖的皮膚／窩飾一樣擲得出來。
## 2026-10-09：角色（character）= 粉絲畫的整隻角色包（dir = assets/sprites/characters/<dir>/，tools/fan_template.py 的模板畫的，
## 骨架、蛋都換掉；image 是獎品卡用的縮圖，一樣放 accessory_dir）。要擲得出來得「有縮圖 + 包裡有 rig/anchors.json」。
## 角色跟皮膚互斥（染色套在人家的畫上很怪）；帽／臉／頸配件照掛——模板的頭跟雞同錨點，配件位置不用重調。
## 2026-12-04 David：試玩版（AppConfig.demo）不擲 item.demo = false 的物品——小馬（配件還沒配小馬）。目錄、收藏頁照舊，只是蛋、合成抽不到。

const ACCESSORY_DIR := "res://assets/sprites/accessories/"   # 跟 AppConfig.accessory_dir 預設相同

const SLOTS := ["skin", "eat_anim", "nest_deco", "hat", "face", "neck", "character"]   # 裝備欄 = 物品類型（寵物／吃法／窩／帽／臉／頸）；2026-09-18 起沒有 material，每件物品都有欄位
const SKIN_PIECE_SLOTS := ["hat", "face", "neck", "back"]   # 皮膚招牌配件能掛的 rig 插槽（Main 只掃 ACCESSORY_SLOTS，back 要等欄位開了才會畫）
const CHARACTERS_DIR := "res://assets/sprites/characters/"   # 角色包根目錄；item.dir = 底下的資料夾名
const ACCESSORY_SLOTS := ["hat", "face", "neck"]   # 切件骨架的配件插槽（HenRig.set_accessory）；item.image = accessories/ 下的檔名。HenRig 另有 back 插槽（背包、翅膀），等有物品再開欄位

var valid := false
var error := ""
var items: Array = []          # 目錄順序的 Dictionary
var by_id := {}                # id -> item
var rarities := {}             # rarity -> {name, weight, color}
var rarity_order: Array = []   # prizes.json 裡的順序（普通 → 神話）
var craft_cost := 10           # 合成：craft_cost 件同稀有度 → 1 件高一級（next_rarity）
var _by_rarity := {}           # rarity -> Array[item]（目錄裡全部）
var _rollable := {}            # rarity -> Array[item]（有畫好的圖、擲得出來的）
var _acc_dir := ACCESSORY_DIR
## Steam Inventory Service（2026-11-18，DESIGN §07）：prizes.json 的 steam 區塊、rarities.*.steam_def、items[].steam_def。
## 號碼有錯只影響 Steam 模式（steam_error 非空 = Steam 模式不能用）；本機擲骰照舊。
var steam_app_id := 0
var playtime_def := 0          # playtimegenerator：遊戲呼叫 TriggerItemDrop 用的 itemdef
var steam_error := ""
var _by_def := {}              # itemdef -> item
var _rarity_defs := {}         # rarity -> itemdef（該稀有度的 generator；合成的 exchange 目標）
## Players' own pets (CustomPets, 2026-12-12): in by_id so outfits, the Pets tab and HenLook find them, but NOT in items /
## the drop table / Steam itemdefs - they are never rolled, crafted or counted.
var custom_pets: Array = []    # CustomPets.item_of() dictionaries, in the order CustomPets.scan returned them
var _custom_root := ""         # folder the last refresh_custom_pets scanned ("" = CustomPets.root())


func _init(path: String, accessory_dir := ACCESSORY_DIR) -> void:
	_acc_dir = accessory_dir
	if not FileAccess.file_exists(path):
		error = "找不到 %s" % path
		return
	var parsed = GameConfig._strip_comments(PyCompat.read_json(path))
	error = _load(parsed)
	valid = error == ""


## 這件擲不擲得出來：有畫好的圖（item.image 指的檔案在 accessory_dir 存在）。accessory_dir 為空 = 全部都算。
func has_art(item: Dictionary) -> bool:
	if _acc_dir == "":
		return true
	var file := String(item.get("image", ""))
	if file == "" or not ResourceLoader.exists(_acc_dir + file):
		return false
	if String(item.get("type", "")) == "character":
		return character_ready(character_dir(item))   # 角色包還沒進來就先別擲出
	return true


## 這件試玩版裡擲不擲得出來：正式版全部都算；試玩版排除 item.demo = false 的（小馬，David 12-04）。
static func in_demo(item: Dictionary) -> bool:
	return not AppConfig.demo() or bool(item.get("demo", true))


## 角色包的資料夾（res://…/characters/<dir>/）；不是角色或沒 dir 回空字串。
static func character_dir(item: Dictionary) -> String:
	if item.has("custom_dir"):
		return String(item.custom_dir)   # a player's custom pack: absolute folder under <data_dir>/custom_pets/
	var d := String(item.get("dir", ""))
	return CHARACTERS_DIR + d + "/" if d != "" else ""


## 角色包齊了沒：至少要有 rig/anchors.json（HenRig.setup 的必要檔之一；json 不是 Resource，用 FileAccess）。
static func character_ready(dir: String) -> bool:
	return dir != "" and FileAccess.file_exists(dir + "rig/anchors.json")


## 這個稀有度有沒有擲得出來的物品。
func rollable(rarity: String) -> bool:
	return not (_rollable.get(rarity, []) as Array).is_empty()


func _load(d) -> String:
	if not (d is Dictionary) or not (d.get("rarities") is Dictionary) or not (d.get("items") is Array):
		return "prizes.json 格式錯誤（需要 rarities 物件與 items 陣列）"
	rarities = {}
	rarity_order = []
	for r in d["rarities"]:
		var spec = d["rarities"][r]
		if not (spec is Dictionary) or float(spec.get("weight", 0)) < 0:
			return "稀有度 %s 設定錯誤" % r
		rarities[r] = spec
		rarity_order.append(r)
		_by_rarity[r] = []
		_rollable[r] = []
	if d.get("craft") is Dictionary:
		craft_cost = int(d["craft"].get("cost", craft_cost))
	items = []
	by_id = {}
	for it in d["items"]:
		if not (it is Dictionary) or not it.has("id") or not it.has("name"):
			return "物品缺少 id / name"
		var id := String(it["id"])
		if by_id.has(id):
			return "物品 id 重複：%s" % id
		if not rarities.has(it.get("rarity")):
			return "物品 %s 的稀有度不認得：%s" % [id, it.get("rarity")]
		if String(it.get("type", "")) not in SLOTS:
			return "物品 %s 的 type 不認得：%s" % [id, it.get("type")]
		if String(it.get("type", "")) == "skin" and it.has("image") and String(it.get("slot", "")) not in SKIN_PIECE_SLOTS:
			return "皮膚 %s 有 image 就要有 slot（%s）：%s" % [id, "/".join(SKIN_PIECE_SLOTS), it.get("slot")]
		if String(it.get("type", "")) == "character" and String(it.get("dir", "")) == "":
			return "角色 %s 要有 dir（assets/sprites/characters/ 下的資料夾名）" % id
		items.append(it)
		by_id[id] = it
		_by_rarity[it["rarity"]].append(it)
		if has_art(it) and in_demo(it):
			_rollable[it["rarity"]].append(it)
	for r in rarities:
		if float(rarities[r]["weight"]) > 0 and _by_rarity[r].is_empty():
			return "稀有度 %s 權重 > 0 但沒有任何物品" % r
	if craft_cost <= 0:
		return "craft.cost 必須是正整數"
	steam_error = _load_steam(d)
	if steam_error != "":
		push_warning("prizes.json 的 Steam 編號不能用（%s）——Steam 模式不會生蛋" % steam_error)
	return ""


## Steam 編號：每件物品、每個稀有度、playtime 都要有、都是正整數、彼此不重複。
func _load_steam(d: Dictionary) -> String:
	var s = d.get("steam")
	if not (s is Dictionary):
		return "沒有 steam 區塊"
	steam_app_id = int(s.get("app_id", 0))
	playtime_def = int(s.get("playtime_def", 0))
	if steam_app_id <= 0 or playtime_def <= 0:
		return "steam.app_id / steam.playtime_def 要是正整數"
	var seen := {playtime_def: "playtime_def"}
	for r in rarity_order:
		var def := int(rarities[r].get("steam_def", 0))
		if def <= 0 or seen.has(def):
			return "稀有度 %s 的 steam_def 缺少或重複：%s" % [r, rarities[r].get("steam_def")]
		seen[def] = r
		_rarity_defs[r] = def
	for it in items:
		var def := int(it.get("steam_def", 0))
		if def <= 0 or seen.has(def):
			return "物品 %s 的 steam_def 缺少或重複：%s" % [it.id, it.get("steam_def")]
		seen[def] = it.id
		_by_def[def] = it
	return ""


## Steam itemdef → 物品（不認得回空 Dictionary）。
func item_for_def(def: int) -> Dictionary:
	return _by_def.get(def, {})


## 物品的 itemdef（沒有回 0）。
func steam_def_of(id: String) -> int:
	return int(by_id.get(id, {}).get("steam_def", 0))


## 稀有度的 generator itemdef（合成：ExchangeItems 要生的那個）；沒有回 0。
func rarity_def(rarity: String) -> int:
	return int(_rarity_defs.get(rarity, 0))


## A player's own pet from <data_dir>/custom_pets/ (always unlocked, never dropped or crafted).
static func is_custom(item: Dictionary) -> bool:
	return bool(item.get("custom", false))


## Scan the custom pets folder (dir "" = CustomPets.root()) and list what is there now; packs that are gone leave by_id.
## inv: its custom ids are updated too (they count as unlocked) and outfits wearing a pack that is gone go back to the
## default hen. Returns true when an outfit changed. Safe to call again at any time (the Pets tab "Reload" button).
func refresh_custom_pets(inv: Inventory = null, dir := "") -> bool:
	if dir != "":
		_custom_root = dir
	for it: Dictionary in custom_pets:
		by_id.erase(String(it.id))
	custom_pets = []
	for pack: Dictionary in CustomPets.scan(custom_root()):
		var it := CustomPets.item_of(pack)
		if by_id.has(String(it.id)):
			continue
		custom_pets.append(it)
		by_id[String(it.id)] = it
	if inv == null:
		return false
	var ids := {}
	for it: Dictionary in custom_pets:
		ids[String(it.id)] = true
	return inv.set_custom_pets(ids)


## The custom pets folder this table reads (the one given to refresh_custom_pets, else <data_dir>/custom_pets).
func custom_root() -> String:
	return _custom_root if _custom_root != "" else CustomPets.root()


## 寵物（type = character，2026-12-07 David：寵物改成「解鎖」——拿到一次就永久解鎖、不堆疊、不能拿去合成，在 Dashboard 的寵物頁換）。
static func is_pet(item: Dictionary) -> bool:
	return String(item.get("type", "")) == "character"


## 開蛋：依權重抽稀有度（只算有可擲物品的級），再在該稀有度內均勻抽一件。目錄無效或整本沒有可擲物品回空 Dictionary。
## exclude（id -> true）：本機／試玩版擲骰時傳已經解鎖的寵物（Inventory.unlocked_pets），不再擲出重複的寵物；稀有度的權重不變。
func roll(rng: RandomNumberGenerator, exclude := {}) -> Dictionary:
	if not valid:
		return {}
	var pool: Array = []
	var total := 0.0
	for r in rarity_order:
		if rollable(r):
			pool.append(r)
			total += float(rarities[r]["weight"])
	if pool.is_empty() or total <= 0.0:
		return {}
	var x := rng.randf() * total
	var acc := 0.0
	var picked: String = pool[pool.size() - 1]
	for r in pool:
		acc += float(rarities[r]["weight"])
		if x < acc:
			picked = r
			break
	return roll_rarity(rng, picked, exclude)


## 在指定稀有度內均勻抽一件可擲的（合成用）；該級沒有可擲物品回空。
## exclude 同 roll：先拿掉這些再抽；拿掉之後一件都不剩（這級只有已解鎖的寵物）就照原本整級抽，擲骰永遠不會因此回空。
func roll_rarity(rng: RandomNumberGenerator, rarity: String, exclude := {}) -> Dictionary:
	var pool: Array = _rollable.get(rarity, [])
	if pool.is_empty():
		return {}
	if not exclude.is_empty():
		var left := pool.filter(func(it: Dictionary) -> bool: return not exclude.has(String(it.id)))
		if not left.is_empty():
			pool = left
	return pool[rng.randi_range(0, pool.size() - 1)]


## 高一級的稀有度（rarity_order 的下一個）；最高級、不認得、或下一級沒有可擲物品都回空字串 = 不能合成。
func next_rarity(rarity: String) -> String:
	var i := rarity_order.find(rarity)
	if i < 0 or i + 1 >= rarity_order.size():
		return ""
	var nxt := String(rarity_order[i + 1])
	return nxt if rollable(nxt) else ""


## 物品對應的裝備欄（= type）；type 不認得回空字串。
static func slot_of(item: Dictionary) -> String:
	var t := String(item.get("type", ""))
	return t if t in SLOTS else ""


## 物品的稀有度；id 不認得回空字串。
func rarity_of(id: String) -> String:
	return String(by_id.get(id, {}).get("rarity", ""))


func rarity_color(rarity: String) -> Color:
	var spec: Dictionary = rarities.get(rarity, {})
	return Color.html(String(spec.get("color", "#ffffff")))


func rarity_name(rarity: String) -> String:
	var spec: Dictionary = rarities.get(rarity, {})
	return Lang.t(String(spec.get("name", rarity)))   # 介面語言（Lang.gd）


static func item_color(item: Dictionary) -> Color:
	return Color.html(String(item.get("color", "#cccccc")))
