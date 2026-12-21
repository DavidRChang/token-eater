extends SceneTree
## 曬圖卡「分享胖胖卡」（ShareCard.gd、DailyBurn.gd，2026-12-04）測試。要開視窗（SubViewport 在 --headless 畫不出來）：
## 主視窗擺到所有螢幕右邊外面（Windows 螢幕外照樣畫），幾秒就跑完。
##   godot --path godot -s res://tests/test_share_card.gd -- [輸出目錄] [--clipboard] [--styles=a,b1,b2] [--tag=v3]
## [1] 不用畫的：體重（每級在自己的範圍、越胖越重）、token 縮寫（英文 K/M/B、中文萬/億、日文万、韓文만）、三種 AI 的名字跟顏色、
##     新字串都有英文、日文、韓文。
## [2] DailyBurn：分天、只留 14 天、存檔讀回來、壞檔不炸、今天最好的連吃（只記大的、同一個檔）（暫存資料夾，不碰玩家的 daily_burn.json）。
## [3] 四種樣子 × 三隻雞（fat：Lv4 戴巫師帽＋墨鏡、吃很多的 Claude 雞，連吃 ×1234；slim：Lv1 什麼都沒戴、藍紫羽毛的 Codex 雞，
##     連吃 ×37；mid：Lv2 沒戴帽子的 Claude 雞，今天沒有連吃）× 中英文各畫一張，A 再加日文：1200×675、不透明、不是一片空白；
##     雞真的有畫上去（跟畫不出骨架的同一張比，大頭照那塊不一樣）。
##     給了輸出目錄：每張 PNG（<樣子>_<雞>_<語言>_<tag>.png）＋ 中英文各一張總覽（contact_sheet_<tag>_en.png / _zh.png）存進去給 David 挑。
##     --styles 只畫這幾種（例如 a,b），--tag 檔名後綴（預設 v2）。
## [4] --clipboard：真的放一次剪貼簿再讀回來（會蓋掉剪貼簿；原本是字的話測完放回去）。不給就不碰剪貼簿。
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。

const MainScript := preload("res://scripts/Main.gd")
const ShareCard := preload("res://scripts/ShareCard.gd")
const DailyBurn := preload("res://scripts/DailyBurn.gd")
const HEN_DIR := "res://assets/sprites/hen/"
const ACC_DIR := "res://assets/sprites/accessories/"
const STYLE_NAMES := {"a": "A  hen passport", "b": "B  tokens", "c": "C  desktop snapshot", "d": "D  hen card"}
const WHO := ["fat", "slim", "mid"]
const WHO_NAMES := ["Lv4 Claude + wizard hat + shades, combo ×1234", "Lv1 Codex, combo ×37", "Lv2 Claude, no hat, no combo"]
## 這次新加、玩家看得到的字（都要有英文、日文、韓文）
const NEW_KEYS := ["分享胖胖卡", "做卡中…", "已複製！也存到 %s", "已存到 %s", "存不了卡片", "餵食：%s", "護照", "登記 %s",
	"今天吃了 %s token", "我的雞今天吃了", "個 token", "今天 %s token", "還沒吃飽。", "再來一點？", "好撐…", "嗝。", "金蛋母雞",
	"最佳連吃", "我的雞今天吃了 %s token。", "護照卡", "Token 卡", "桌面卡", "母雞卡", "複製圖片", "分享",
	"選一個 app 分享！也存到 %s", "已存到 %s，在 Finder 裡按右鍵分享"]

var _fails := 0
var _out := ""
var _clipboard := false
var _styles: Array = ShareCard.STYLES
var _tag := "v2"
var _card: ShareCard
var _prizes: PrizeTable


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--clipboard":
			_clipboard = true
		elif a.begins_with("--styles="):
			_styles = Array(a.trim_prefix("--styles=").split(",", false))
		elif a.begins_with("--tag="):
			_tag = a.trim_prefix("--tag=")
		elif not a.begins_with("--"):
			_out = a
	var right := 0
	for s in DisplayServer.get_screen_count():
		right = maxi(right, DisplayServer.screen_get_position(s).x + DisplayServer.screen_get_size(s).x)
	DisplayServer.window_set_position(Vector2i(right + 200, 0))   # 不要出現在桌面上
	_run.call_deferred()


func _run() -> void:
	_prizes = PrizeTable.new(AppConfig.repo_root().path_join("prizes.json"))
	_card = ShareCard.new()
	root.add_child(_card)
	_test_pure()
	_test_daily_burn()
	await _test_render()
	if _clipboard:
		await _test_clipboard()
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


# ---------------------------------------------------------------- [1]

func _test_pure() -> void:
	print("[1] 體重、token 縮寫、AI、字串")
	var prev := 0.0
	var bands := [0.0, 0.25, 0.5, 0.8]
	for lv in range(1, 5):
		var mid := ShareCard.weight_kg(lv, -1.0)
		var lo := snappedf(lerpf(ShareCard.KG_MIN, ShareCard.KG_MAX, bands[lv - 1]), 0.1)
		var hi := snappedf(lerpf(ShareCard.KG_MIN, ShareCard.KG_MAX, bands[lv] if lv < 4 else 1.0), 0.1)
		_check(mid >= lo and mid <= hi and mid > prev, "Lv%d 不知道進度：%.1f kg（在 %.1f–%.1f、比上一級重）" % [lv, mid, lo, hi])
		prev = mid
	_check(is_equal_approx(ShareCard.weight_kg(1, 0.0), ShareCard.KG_MIN) and is_equal_approx(ShareCard.weight_kg(4, 1.0), ShareCard.KG_MAX), "0% = 最輕、100% = 最重")
	_check(ShareCard.weight_kg(2, 0.05) == ShareCard.weight_kg(2, 0.25), "進度跟級數對不上（Lv2 但 5%）：夾在 Lv2 的範圍裡")
	_check(ShareCard.weight_kg(3, 0.6) < ShareCard.weight_kg(3, 0.7), "同一級越滿越重")
	var en := {0: "0", 999: "999", 1500: "1.5K", 850000: "850K", 12400000: "12.4M", 1050000000: "1.05B", 2000000: "2M"}
	for n in en:
		_check(ShareCard.short_tokens(n, "en") == en[n], "英文 %d → %s（%s）" % [n, en[n], ShareCard.short_tokens(n, "en")])
	var zh := {9999: "9,999", 35000: "3.5 萬", 12400000: "1,240 萬", 120000000: "1.2 億", 100000: "10 萬"}
	for n in zh:
		_check(ShareCard.short_tokens(n, "zh") == zh[n], "中文 %d → %s（%s）" % [n, zh[n], ShareCard.short_tokens(n, "zh")])
	_check(ShareCard.short_tokens(12400000, "ja") == "1,240万" and ShareCard.short_tokens(35000, "ko") == "3.5만", "日文万、韓文만")
	for id in Accounts.SERVICES:   # 每一家（2026-12-06 多 Antigravity）都要有名字跟顏色
		_check(ShareCard.AGENTS.has(id) and String(ShareCard.AGENTS[id].name) != "", "AI %s 有名字跟顏色" % id)
	_check(ShareCard.agent_of({"agent": "nope"}).name == "Claude Code", "不認得的 AI 當 Claude")
	_check(String(ShareCard.AGENTS.grok.name) == "Grok Build", "Grok 那家寫產品名 Grok Build（不是 X 上的 Grok）")
	_test_pet_name()
	var same := true
	for r in ShareCard.RARITY_COLORS:
		same = same and _prizes.rarity_color(r).is_equal_approx(ShareCard.RARITY_COLORS[r])
	_check(same, "D 的框色 = prizes.json 的稀有度色")
	for lang in ["en", "ja", "ko"]:
		Lang.apply(lang)
		var missing := []
		for k in NEW_KEYS:
			if Lang.t(k) == k:
				missing.append(k)
		_check(missing.is_empty(), "新字串都有 %s.json %s" % [lang, "" if missing.is_empty() else "：缺 %s" % ", ".join(missing)])
	Lang.apply("en")
	_check(ShareCard.short_dir("C:/Users/x/Pictures/Token Eater/a.png") == "Pictures/Token Eater", "跟玩家說的資料夾只留最後兩層")


## The card names the pet that is on it (2026-12-12 clip review: a Capybara's passport said "Golden Egg Hen").
## pet_name: prizes.json name of the equipped character; default hen / unknown id = HEN_NAME; a custom pack = its own name.
## Styles A and D print the name: built the way render builds them, then every Label text is read back.
func _test_pet_name() -> void:
	_check(ShareCard.pet_name(_prizes, "") == ShareCard.HEN_NAME and ShareCard.pet_name(_prizes, "char_nope") == ShareCard.HEN_NAME
		and ShareCard.pet_name(null, "char_duck") == ShareCard.HEN_NAME, "卡上的名字：預設母雞（沒裝角色、表裡沒有的 id）= 金蛋母雞")
	var want := {"char_capybara": "Capybara", "char_dragon": "Mini Dragon", "char_duck": "Duck", "char_sheep": "Little Lamb", "char_pony": "Pony",
		"char_bunny": "White Bunny", "char_inkbox": "Inkbox Octopus"}
	Lang.apply("en")
	for id in want:
		_check(Lang.t(ShareCard.pet_name(_prizes, id)) == want[id], "卡上的名字：%s → %s（%s）" % [id, want[id], Lang.t(ShareCard.pet_name(_prizes, id))])
	for lang in ["en", "ja", "ko"]:   # every pet in prizes.json has a name in every language (a zh key left as is = missing)
		Lang.apply(lang)
		var missing := []
		for item: Dictionary in _prizes.items:
			if String(item.get("type", "")) == "character" and Lang.t(ShareCard.pet_name(_prizes, String(item.id))) == String(item.name):
				missing.append(String(item.id))
		_check(missing.is_empty(), "每隻寵物的名字都有 %s.json %s" % [lang, "" if missing.is_empty() else "：缺 %s" % ", ".join(missing)])
	Lang.apply("en")
	_prizes.by_id["custom:moon_cat"] = {"id": "custom:moon_cat", "name": "Moon Cat", "type": "character", "custom": true}
	_check(ShareCard.pet_name(_prizes, "custom:moon_cat") == "Moon Cat", "自訂寵物：寫它自己的名字（Moon Cat）")
	_prizes.by_id.erase("custom:moon_cat")
	var hen := _data("claude", _look(3, []), 0.6, 1234567, Color(0, 0, 0, 0))   # no "name" in the data = the default hen
	for style in ["a", "d"]:
		var capy := hen.duplicate()
		capy["name"] = ShareCard.pet_name(_prizes, "char_capybara")
		var moon := hen.duplicate()
		moon["name"] = "Moon Cat"
		var t_hen := _card_texts(hen, style)
		var t_capy := _card_texts(capy, style)
		_check(t_hen.has("Golden Egg Hen"), "%s：預設母雞的卡寫 Golden Egg Hen" % style)
		_check(t_capy.has("Capybara") and not t_capy.has("Golden Egg Hen"), "%s：水豚的卡寫 Capybara，不是 Golden Egg Hen" % style)
		_check(_card_texts(moon, style).has("Moon Cat"), "%s：自訂寵物的卡寫 Moon Cat" % style)
	Lang.apply("ja")
	_check(_card_texts({"agent": "claude", "look": _look(3, []), "decos": [], "name": ShareCard.pet_name(_prizes, "char_capybara")}, "a").has("カピバラ"), "a：日文的卡寫 カピバラ")
	Lang.apply("en")


## Every Label text on a card of this style (built the way ShareCard.render builds it, without drawing).
func _card_texts(data: Dictionary, style: String) -> Array:
	var holder := Control.new()
	holder.size = Vector2(ShareCard.SIZE)
	_card.add_child(holder)
	_card.call("_build_" + style, holder, data)
	var out: Array = holder.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	_card.remove_child(holder)
	holder.free()
	return out


# ---------------------------------------------------------------- [2]

func _test_daily_burn() -> void:
	print("[2] DailyBurn")
	var dir := OS.get_user_data_dir().path_join("test_share_card")
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join("daily_burn.json")
	for p in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	DailyBurn.open(path)
	var now := Time.get_unix_time_from_system()
	_check(DailyBurn.today("claude") == 0, "新的一本：今天 0")
	DailyBurn.add("claude", 100, now)
	DailyBurn.add("claude", 50)
	DailyBurn.add("claude", -5)
	DailyBurn.add("codex", 7)
	_check(DailyBurn.today("claude") == 150 and DailyBurn.today("codex") == 7, "每隻雞各記各的（Claude 150、Codex 7，負的不算）")
	for d in range(1, 21):
		DailyBurn.add("claude", 1000 + d, now - d * 86400.0)
	_check(DailyBurn.on_day("claude", DailyBurn.day_key(now - 20 * 86400.0)) == 0, "只留 14 天：20 天前的丟掉")
	_check(DailyBurn.on_day("claude", DailyBurn.day_key(now - 86400.0)) == 1001, "昨天的另外記")
	_check(DailyBurn.today("claude") == 150, "以前的日子不算進今天")
	_check(DailyBurn.best_combo("claude") == 0, "今天還沒有連吃：0")
	for n in [3, 4, 5, 12, 3]:
		DailyBurn.note_combo("claude", n)
	DailyBurn.note_combo("claude", 99, now - 86400.0)
	DailyBurn.note_combo("codex", 37)
	_check(DailyBurn.best_combo("claude") == 12 and DailyBurn.best_combo("codex") == 37, "今天最好的連吃：取最大的（Claude ×12、Codex ×37；昨天的 ×99 不算）")
	_check(DailyBurn.today("claude") == 150, "連吃不混進 token 數")
	DailyBurn.flush()
	_check(FileAccess.file_exists(path), "寫了 daily_burn.json")
	DailyBurn.open(path)
	_check(DailyBurn.today("claude") == 150 and DailyBurn.today("codex") == 7, "重開讀回來")
	_check(DailyBurn.best_combo("claude") == 12, "連吃也讀回來（同一個檔）")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{not json")
	f.close()
	DailyBurn.open(path)
	_check(DailyBurn.today("claude") == 0, "壞掉的檔：從零開始、不炸")
	DailyBurn.open("")   # 收掉：之後的 add 只在記憶體
	for p in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


# ---------------------------------------------------------------- [3]

## Main._look_of 的格式：雞的骨架、這一級、身上的配件（圖 + 位置欄位）。
func _look(lv: int, items: Array, dir := HEN_DIR) -> Dictionary:
	var acc := {}
	for id in items:
		var item: Dictionary = _prizes.by_id[id]
		acc[String(item.type)] = {"tex": load(ACC_DIR + String(item.image)), "placement": MainScript.placement_for(item, ACC_DIR)}
	return {"dir": dir, "level": lv, "acc": acc, "tint": Color.WHITE}


func _data(agent: String, look: Dictionary, ratio: float, tokens: int, feather: Color) -> Dictionary:
	return {"agent": agent, "look": look, "feather": feather, "nest_tex": load(HEN_DIR + "nest.png"), "front_tex": load(HEN_DIR + "nest_front.png"),
		"coin_tex": load(HEN_DIR + "coin_4.png"), "egg_tex": load(HEN_DIR + "egg_gold_2.png"), "decos": [], "ratio": ratio,
		"bands": [0.0, 0.25, 0.5, 0.8], "tokens": tokens, "combo": 0, "tokens_per": 10000, "date": "2026-12-04", "time": "10:24"}


func _test_render() -> void:
	print("[3] 四種樣子 × 三隻雞 × 中英文（A 加日文）")
	var fat := _data("claude", _look(4, ["hat_wizard", "face_shades"]), 0.92, 12400000, Color(0, 0, 0, 0))
	fat["combo"] = 1234
	var slim := _data("codex", _look(1, []), 0.12, 850000, Hen.CODEX_PURPLE)
	slim["combo"] = 37
	var hens := {"fat": fat, "slim": slim, "mid": _data("claude", _look(2, []), 0.37, 3180000, Color(0, 0, 0, 0))}
	var shots := {}   # "en/a/fat" -> Image
	for lang in ["en", "zh", "ja"]:
		Lang.apply(lang)
		for style in _styles:
			if lang == "ja" and style != "a":
				continue
			for who in WHO:
				var img: Image = await _card.render(hens[who], style)
				var tag := "%s %s %s" % [lang, style, who]
				_check(img != null and img.get_size() == ShareCard.SIZE, "%s：%s" % [tag, "1200×675" if img != null else "畫不出來"])
				if img == null:
					continue
				_check(_opaque(img) and _colors(img, Rect2i(Vector2i.ZERO, ShareCard.SIZE)) > 200, "%s：不透明、有東西（%d 色）" % [tag, _colors(img, Rect2i(Vector2i.ZERO, ShareCard.SIZE))])
				shots["%s/%s/%s" % [lang, style, who]] = img
				if _out != "":
					DirAccess.make_dir_recursive_absolute(_out)
					img.save_png(_out.path_join("%s_%s_%s_%s.png" % [style, who, lang, _tag]))
	# 雞真的有畫上去：同一張卡、骨架讀不到（只剩窩），雞那塊要差很多
	Lang.apply("en")
	var broken := fat.duplicate()
	broken["look"] = _look(4, [], "res://nope/")
	var img_none: Image = await _card.render(broken, "a")
	if shots.has("en/a/fat") and img_none != null:
		var diff := _diff(shots["en/a/fat"], img_none, Rect2i(130, 160, 310, 310))
		_check(diff > 0.12, "A 的大頭照裡真的有雞（跟沒有雞的差 %.0f%% 像素）" % (diff * 100.0))
	# Personality + Friendship Hearts footer (PetBond, 2026-12-13): with data["bond"] every style draws one more line
	# (personality · heart in the friendship colour · 7/10), and a gold SHINY tag for a shiny pet; without it the card is
	# the same as before. Saved as <style>_bond_shiny_en_<tag>.png (7 hearts, red) and <style>_bond_max_en_<tag>.png (10 hearts).
	var bond_areas := {"a": Rect2i(512, 542, 564, 36), "b": Rect2i(146, 601, 538, 44), "c": Rect2i(196, 644, 796, 28), "d": Rect2i(660, 486, 470, 44)}
	var bond := {"personality": "亞洲虎媽", "hearts": 7, "shiny": true}
	var plain := bond.duplicate()
	plain["shiny"] = false
	for style in _styles:
		if not bond_areas.has(style) or not shots.has("en/%s/fat" % style):
			continue
		var with_bond := fat.duplicate()
		with_bond["bond"] = bond
		var img_shiny: Image = await _card.render(with_bond, style)
		with_bond["bond"] = plain
		var img_plain: Image = await _card.render(with_bond, style)
		with_bond["bond"] = {"personality": "傲嬌", "hearts": 10, "shiny": false}
		var img_max: Image = await _card.render(with_bond, style)
		with_bond["bond"] = {"personality": "焦慮暖心小天使", "hearts": 0, "shiny": false}
		var img_zero: Image = await _card.render(with_bond, style)
		if img_shiny == null or img_plain == null or img_max == null or img_zero == null:
			_check(false, "%s：個性＋好感度那行畫不出來" % style)
			continue
		var area: Rect2i = bond_areas[style]
		var d_line := _diff(shots["en/%s/fat" % style], img_plain, area)
		var d_tag := _diff(img_plain, img_shiny, area)
		_check(d_line > 0.01, "%s：有 bond 就多一行（個性＋好感度，那塊差 %.1f%% 像素）" % [style, d_line * 100.0])
		_check(d_tag > 0.005 and _count(img_shiny, area, PetDna.SHINY_COLOR) > 300, "%s：閃亮的寵物多一塊金色 SHINY 標（%d 個金色像素）" % [style, _count(img_shiny, area, PetDna.SHINY_COLOR)])
		_check(_count(img_plain, area, PetBond.color(7)) > 60 and _count(img_plain, area, PetBond.color(0)) == 0, "%s：7 顆心 = 紅色的愛心（%d 個紅色像素）" % [style, _count(img_plain, area, PetBond.color(7))])
		_check(_count(img_zero, area, PetBond.color(0)) > 60 and _count(img_zero, area, PetBond.color(7)) == 0, "%s：0 顆心 = 藍色的愛心（%d 個藍色像素）" % [style, _count(img_zero, area, PetBond.color(0))])
		_check(_count(img_max, area, PetBond.color(10)) > 40 and _count(img_max, area, PetDna.SHINY_COLOR) == 0, "%s：10 顆心 = 只有銥紫愛心，沒有金星（%d 紫、%d 金）" % [style, _count(img_max, area, PetBond.color(10)), _count(img_max, area, PetDna.SHINY_COLOR)])
		_check(_diff(shots["en/%s/fat" % style], img_shiny, Rect2i(0, 0, 1200, 100)) < 0.001, "%s：卡片其他地方沒變" % style)
		if _out != "":
			img_shiny.save_png(_out.path_join("%s_bond_shiny_en_%s.png" % [style, _tag]))
			img_max.save_png(_out.path_join("%s_bond_max_en_%s.png" % [style, _tag]))
	if _out != "":
		for lang in ["en", "zh"]:
			var sheet: Image = await _contact_sheet(shots, lang)
			if sheet != null:
				sheet.save_png(_out.path_join("contact_sheet_%s_%s.png" % [_tag, lang]))
		print("  存到 %s" % ProjectSettings.globalize_path(_out))


## How many pixels of `area` are (almost exactly) colour c.
static func _count(img: Image, area: Rect2i, c: Color) -> int:
	var n := 0
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var p := img.get_pixel(x, y)
			if absf(p.r - c.r) < 0.04 and absf(p.g - c.g) < 0.04 and absf(p.b - c.b) < 0.04:
				n += 1
	return n


static func _opaque(img: Image) -> bool:
	for p in [Vector2i(0, 0), Vector2i(599, 337), Vector2i(1199, 674), Vector2i(300, 600)]:
		if img.get_pixelv(p).a < 0.99:
			return false
	return true


## 區域裡（每 4 px 取一點）有幾種顏色（大略）。
static func _colors(img: Image, r: Rect2i) -> int:
	var seen := {}
	for y in range(r.position.y, r.end.y, 4):
		for x in range(r.position.x, r.end.x, 4):
			seen[img.get_pixel(x, y).to_rgba32() & 0xF0F0F0F0] = true
	return seen.size()


## 兩張圖在區域裡（每 3 px 取一點）明顯不同的比例。
static func _diff(a: Image, b: Image, r: Rect2i) -> float:
	var n := 0
	var d := 0
	for y in range(r.position.y, r.end.y, 3):
		for x in range(r.position.x, r.end.x, 3):
			n += 1
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.15:
				d += 1
	return float(d) / maxf(float(n), 1.0)


## 總覽：每種樣子一排（A–D）× 三欄（fat、slim、mid），每張縮一半，上面一行樣子的名字。也是用 SubViewport 畫（字要排版）。
func _contact_sheet(shots: Dictionary, lang: String) -> Image:
	var thumb := Vector2(600, 337.5)
	var pad := 24.0
	var cap := 44.0
	var size := Vector2i(int(pad * 4 + thumb.x * 3), int(pad + (cap + thumb.y + pad) * _styles.size()))
	var vp := SubViewport.new()
	vp.size = size
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var bg := ColorRect.new()
	bg.color = Color("#2B1B17")
	bg.size = Vector2(size)
	vp.add_child(bg)
	var y := pad
	for style in _styles:
		var l := Label.new()
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.text = "%s   (--share-style=%s)      %s" % [STYLE_NAMES.get(style, style), style, "  ·  ".join(PackedStringArray(WHO_NAMES))]
		l.add_theme_font_override("font", ComboCounter.font())
		l.add_theme_font_size_override("font_size", 24)
		l.add_theme_color_override("font_color", Color("#FFF4DC"))
		l.position = Vector2(pad, y)
		vp.add_child(l)
		y += cap
		for i in WHO.size():
			var img: Image = shots.get("%s/%s/%s" % [lang, style, WHO[i]])
			if img == null:
				continue
			var t := TextureRect.new()
			t.texture = ImageTexture.create_from_image(img)
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.stretch_mode = TextureRect.STRETCH_SCALE
			t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			t.position = Vector2(pad + i * (thumb.x + pad), y)
			t.size = thumb
			vp.add_child(t)
		y += thumb.y + pad
	for i in 4:
		await RenderingServer.frame_post_draw
	var out := vp.get_texture().get_image()
	vp.queue_free()
	return out


# ---------------------------------------------------------------- [4]

func _test_clipboard() -> void:
	print("[4] 剪貼簿（%s）" % OS.get_name())
	var old := "" if DisplayServer.clipboard_has_image() else DisplayServer.clipboard_get()
	var dir := OS.get_user_data_dir().path_join("test_share_card")
	var res: Dictionary = await _card.share(_data("claude", _look(4, ["hat_wizard"]), 0.9, 3200000, Color(0, 0, 0, 0)), "a", dir)
	_check(String(res.path) != "" and FileAccess.file_exists(String(res.path)), "存了 PNG：%s" % res.path)
	_check(bool(res.copied), "PowerShell／osascript 說放進剪貼簿了")
	var back := DisplayServer.clipboard_get_image() if DisplayServer.clipboard_has_image() else null
	_check(back != null and back.get_size() == ShareCard.SIZE, "剪貼簿讀回來是一張 1200×675 的圖")
	if String(res.path) != "":
		DirAccess.remove_absolute(String(res.path))   # 測完刪掉（不留在 user://）
	if old != "":
		DisplayServer.clipboard_set(old)
