extends Node
## 曬圖卡「分享胖胖卡」（Share Chonk Card；2026-12-04 上市計畫「build the viral loop」）：一鍵把母雞現在的樣子做成一張 PNG——
## 她幾級、多重（好笑的體重）、今天吃掉多少 token（DailyBurn）、誰在餵她（Claude / Codex / Grok：名字跟顏色是參數，AGENTS）。
## 存到「圖片/Token Eater」，再放進剪貼簿，貼到 X、Discord、Reddit 就好；或按「分享」開系統的分享視窗，玩家自己挑 app（open_share）。
## 畫法：離屏 SubViewport 用遊戲真的素材重畫一次（切件骨架 + 身上的配件 + 窩、窩飾，同 OutfitPreview），不是截桌面（主視窗是透明的）。
## 尺寸 1200×675（16:9）：X 時間軸不裁切的建議尺寸，Discord、Reddit 的預覽也是整張。
## 第二版（2026-12-04 David 看第一版：「This looks so bad. This looks super AI.」——放射光、漸層、描邊陰影大字、到處撒硬幣、
## 每個字都包膠囊、迷因稱號、遊戲裡沒有的體重計）：照真的遊戲取樣。安靜的配色（收藏頁 DashUI 的米色紙、暖棕字，不用純黑）＋主題色，
## 最多兩種字重，不用漸層／光暈／放射光，只用遊戲裡真的圖，一張卡只有一個好玩的東西。
## 四種樣子（玩家在收藏頁的分享面板挑，記在 window.json；--share-style=a|b|c|d 開發期指定）。David 12-04 看第二版：A、C、D 好，
## A 當預設、玩家要能選；B 的底要換（見 _build_b）：
##   A 母雞護照（動物森友會 NH 護照、NL 村民卡）：米色紙＋同色系小蛋花紋、圓角方形大頭照（她在窩裡）、
##     蓋歪的 Lv 橡皮章（主題色、油墨有點斑駁）、她說一句話的對話框、細線隔開的欄位、底下「Reg. 日期」＋一排 ‹‹‹。
##   B 一個數字（Duolingo 連續天數分享卡）：一張白卡寫三行「我的雞今天吃了 / 12.4M / token」（主題色），只有數字大；
##     第三版的底不用主題色：奶油黃＋淡淡的遊戲金幣花紋（David 12-04 從三種裡挑的：「looks less AI slop」）。
##   C 桌面快照（Unpacking 的白邊貼紙、Bongo Cat 的底欄）：歪一點的白框照片，拍她在桌面上真的樣子（素色桌布、我們的底欄、
##     Windows 工作列），照片角落貼三張白邊貼紙（遊戲裡的金蛋、金幣，一張 Lv），照片下面手寫一行「今天 12.4M token」。
##   D 母雞卡（Spotify Wrapped 的收藏卡；樣子照收藏頁的物品格）：白底、稀有度色的框（Lv1 普通灰 → Lv4 神話金）、奶油色小窗裡她在窩裡、
##     名字、「餵食：Claude Code」當類型那行、三行安靜的數字；右邊一句白話「我的雞今天吃了 12.4M token。」
## 今天最好的連吃（DailyBurn.best_combo；2026-12-04 David：「the combo number also has to be in the share card」）四種都放，
## 用遊戲裡連吃計數器真的樣子（ComboCounter 的字、里程碑顏色、×1000 起的彩虹）：A 一欄、B 句子下面一小行、C 照遊戲裡飄在她上面、D 一行；
## 今天還沒有連吃就不畫（不寫 ×0）。
## 剪貼簿：Godot 只能放字，Windows 開一次性的 PowerShell（WinForms Clipboard，STA），macOS 用 osascript；在背景執行緒跑。
## 分享視窗：Windows 一次性的 PowerShell 叫 Windows 的分享視窗（SHARE_PS），macOS 在 Finder 裡選好那張。
## 不上傳、不連網，只存本機＋剪貼簿；要貼到哪裡是玩家自己在分享視窗裡挑。
## 不註冊 class_name：Main、Dashboard、測試用 preload（新檔不用等 --import 重建全域類別快取）。

const SIZE := Vector2i(1200, 675)
const STYLES := ["a", "b", "c", "d"]
## 誰在餵她：名字（品牌名，不翻）、主題色（橡皮章、B 的底、C 的 Lv 貼紙）。Claude 橘、Codex 藍紫同 Hen 的羽毛色；Grok 炭黑；Antigravity 天藍（12-06）。
const AGENTS := {
	"claude": {"name": "Claude Code", "color": Color("#D97757")},
	"codex": {"name": "Codex", "color": Color("#7A73F5")},
	"grok": {"name": "Grok Build", "color": Color("#34343A")},
	"antigravity": {"name": "Antigravity", "color": Color("#38BDF8")},
	"pet": {"name": "我", "color": Color("#E0A21B")},   # Pet-Only Mode: fed by hand (TokenEngine.PET_BOOK)
}
const FOLDER := "Token Eater"   # 圖片資料夾底下的子資料夾
## 收藏頁標題列那顆按鈕的圖示（相機）：DashUI.icon 的 COLOR 佔位字照樣換
const ICON_CAMERA := '<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 8.5A1.5 1.5 0 0 1 5.5 7h2.4l1.6-2.3h5l1.6 2.3h2.4A1.5 1.5 0 0 1 20 8.5v9a1.5 1.5 0 0 1-1.5 1.5h-13A1.5 1.5 0 0 1 4 17.5z"/><circle cx="12" cy="12.8" r="3.4"/></svg>'

## 窩、雞的幾何同 Main 的 World（Main 沒有 class_name，抄過來；CoopHen 也是這樣抄）
const NEST_SCALE := 1.5
const NEST_FRONT_Y := 40
const NEST_HOLLOW_DY := 22.0
const NEST_SEAT_DY := 6.0
const NEST_SEAT_DX := 4.0
const LV4_GLOW := Color(1.0, 0.95, 0.8)   # Lv4 的金光（遊戲裡一明一暗，卡片取一半）
const HAT_ROOM := 70.0                    # 算倍率時 Lv4 頭上留給帽子的高度（World px，同遊戲裡的大小）

## 體重（公斤）：胖瘦進度 0 → 100% 對到 KG_MIN → KG_MAX，夾在她那一級的範圍裡（級數跟體重不會打架）
const KG_MIN := 1.2
const KG_MAX := 6.0
const HEN_NAME := "金蛋母雞"   # 同收藏頁標題（Dashboard）；the default hen. Any other pet prints its own name (pet_name)
const SAYS := ["還沒吃飽。", "再來一點？", "好撐…", "嗝。"]   # A 的對話框：她說的話，照級數（越胖越撐）

## 顏色：全部取自收藏頁（DashUI），再加主題色
const PAPER := DashUI.BG          # 米色紙
const BAND := DashUI.UNOWNED      # 護照中間那條（紙的深一階）
const INK := DashUI.INK           # 字：暖棕，不用純黑
const MUTED := DashUI.MUTED       # 次要的字
const HAIR := Color("#E3D3B4")    # 細分隔線（DashUI.LINE 深一點點）
const WHITE := Color("#FFFDF7")   # 大頭照框、對話框
const KRAFT := DashUI.TRACK       # C：照片放在這個顏色的桌上
const EDGE := Color("#DAD3C6")    # C：貼紙白邊外面那圈淺灰（Unpacking 的貼紙也有）

## C 照片裡的桌面：素色桌布、Windows 11 淺色工作列（48 px 高）；我們的底欄同 Main 的 BAR_*（Main 沒有 class_name，抄過來）
const WALLPAPER := Color("#A9CBE3")
const TASKBAR := Color("#EDF0F5")
const TASKBAR_LINE := Color("#D5DAE2")
const TASKBAR_INK := Color("#1C1C1C")
const TASKBAR_H := 48.0
const BAR_H := 28.0
const BAR_BOX_W := 120.0
const BAR_SEP := 6.0
const BAR_MARGIN := 1.0
const BAR_BOTTOM_MARGIN := 4.0
const BAR_BG := Color(0.93, 0.93, 0.93)
const BAR_INK := Color(0.15, 0.15, 0.15)
const NEST_OVER_BAR := -5.0   # 窩圖底到底欄那條的距離（World px：Main 的 BASE_WINDOW 高 475、窩圖底在 480，草堆實底在 474.5）

## D：級數挑稀有度（框色同 prizes.json 的 rarities，test_share_card 對過）；物品格放大 CARD_K 倍（框粗細、圓角）
const RARITY_OF_LEVEL := ["common", "rare", "legendary", "mythic"]
const RARITY_COLORS := {"common": Color("#b8b8b8"), "rare": Color("#4aa3ff"), "legendary": Color("#c060ff"), "mythic": Color("#ffb000")}
const CARD_K := 2.4

## B 的底（第三版）：奶油黃（金幣的淡色），上面淡淡的金幣花紋
const B_BG := Color("#F4E2B0")

## 只畫剪影（顏色 tint、形狀照貼圖的透明度）：A 的淡金蛋浮水印、C 貼紙的白邊
const FLAT_SHADER := "shader_type canvas_item;\nuniform vec4 tint : source_color = vec4(1.0);\nvoid fragment() {\n\tCOLOR = vec4(tint.rgb, texture(TEXTURE, UV).a * tint.a);\n}\n"
## 橡皮章的油墨：照畫面位置拿 grain（白 = 有墨、黑 = 沒沾到），印起來有點斑駁
const INK_SHADER := "shader_type canvas_item;\nuniform sampler2D grain : filter_nearest, repeat_enable;\nvoid fragment() {\n\tCOLOR.a *= texture(grain, FRAGCOORD.xy / 128.0).r;\n}\n"

static var _fonts := {}
static var _flat := {}
static var _ink: ShaderMaterial
static var _rainbow: Shader


## 自己畫的形狀（小蛋花紋、尾巴、‹‹‹、章的框）：paint.call(這個 Control)。
class Painter extends Control:
	var paint: Callable

	func _draw() -> void:
		if paint.is_valid():
			paint.call(self)


# ---------------------------------------------------------------- 資料

## 一隻雞的卡片資料（Main 那隻、Codex 那隻、之後 Grok 那隻都用這個）：
##   agent  = AGENTS 的 key；look = Main._look_of 的格式 {dir, level, acc: {slot: {tex, placement}}, tint}
##   hen、nest_front = 畫面上那隻跟她的窩前緣（拿羽毛色、窩、金幣、金蛋的貼圖、窩飾）
##   ratio  = 胖瘦進度 0–1（session %／引擎的消風週期；-1 = 不知道 → 體重取那一級的中間）；bands = 肥度分界（AppConfig.fatness_ratios）
##   tokens = 今天吃掉幾個 token（DailyBurn.today）；combo = 今天最好的連吃（DailyBurn.best_combo，0 = 沒有）；
##   tokens_per = 一口幾個 token（cfg.tokens_per_count：C 裡連吃計數器的「+N tokens」那行）
##   bond (optional, added by the caller: data["bond"] = PetBond.card(pet id, shiny)) = the pet's personality + friendship
##   hearts; every style then gets one small footer line "Personality · ♥ 7/10" (the heart in the friendship colour,
##   + a gold SHINY tag for a shiny pet), see _bond_line
##   name   = who is on the card: pet_name(prizes, the equipped character id). The card runs it through Lang.t when drawing
##            (prizes.json names are i18n keys; a custom pet's own name has no entry and prints as written).
static func make_data(agent: String, look: Dictionary, hen: Hen, nest_front: Sprite2D, ratio: float, bands: Array, tokens: int,
		combo := 0, tokens_per := 10000, name := HEN_NAME) -> Dictionary:
	var decos: Array = []
	if nest_front != null:
		for c in nest_front.get_children():
			if c is Sprite2D and c.visible and c.texture != null:
				decos.append({"tex": c.texture, "offset": c.offset, "position": c.position, "scale": c.scale})
	return {
		"agent": agent,
		"look": look,
		"name": name if name != "" else HEN_NAME,
		"feather": hen.feather(),
		"nest_tex": hen.texture_for("nest.png", false),
		"front_tex": hen.texture_for("nest_front.png", false),
		"coin_tex": hen.texture_for("coin_4.png", false),
		"egg_tex": hen.texture_for("egg_gold_2.png", false),
		"decos": decos,
		"ratio": ratio,
		"bands": bands,
		"tokens": tokens,
		"combo": combo,
		"tokens_per": tokens_per,
		"date": Time.get_date_string_from_system(),
		"time": Time.get_time_string_from_system().substr(0, 5),
	}


## The name the card prints for the equipped pet: the prizes.json name of that character (Capybara, Mini Dragon, a
## custom pack's own name, ...), HEN_NAME for the default hen (no character equipped) or an id the table no longer has.
static func pet_name(prizes: PrizeTable, character_id: String) -> String:
	if prizes == null or character_id == "":
		return HEN_NAME
	var item: Dictionary = prizes.by_id.get(character_id, {})
	var n := String(item.get("name", "")).strip_edges()
	return n if n != "" else HEN_NAME


static func agent_of(data: Dictionary) -> Dictionary:
	return AGENTS.get(String(data.get("agent", "claude")), AGENTS["claude"])


static func level_of(data: Dictionary) -> int:
	return clampi(int((data.get("look", {}) as Dictionary).get("level", 1)), 1, 4)


## 好笑的體重（公斤，一位小數）：ratio（0–1）線性對到 KG_MIN–KG_MAX，夾在這一級的範圍（bands 的分界）裡；ratio < 0 = 不知道，取那一級的中間。
static func weight_kg(level: int, ratio: float, bands: Array = [0.0, 0.25, 0.5, 0.8]) -> float:
	var i := clampi(level, 1, 4) - 1
	var lo: float = float(bands[i]) if i < bands.size() else 0.0
	var hi: float = float(bands[i + 1]) if i + 1 < bands.size() else 1.0
	var r := (lo + hi) / 2.0 if ratio < 0.0 else clampf(ratio, lo, hi)
	return snappedf(lerpf(KG_MIN, KG_MAX, r), 0.1)


static func weight_text(data: Dictionary) -> String:
	return "%.1f kg" % weight_kg(level_of(data), float(data.get("ratio", -1.0)), data.get("bands", [0.0, 0.25, 0.5, 0.8]))


## 今天吃掉的 token，短短的：英文 12.4M／850K／1.05B；中文萬、億（日文万、億，韓文만、억；同 ComboCounter）：1,240 萬／3.5 萬／1.2 億。
static func short_tokens(n: int, lang: String) -> String:
	n = maxi(n, 0)
	var units: Array = {"zh": [" 萬", " 億"], "ja": ["万", "億"], "ko": ["만", "억"]}.get(lang, [])   # 各語言原文（數字單位，不翻）
	if not units.is_empty():
		if n >= 100000000:
			return _trim(n / 100000000.0, 2) + String(units[1])
		if n >= 1000000:
			return PyCompat.commas(roundi(n / 10000.0)) + String(units[0])
		if n >= 10000:
			return _trim(n / 10000.0, 1) + String(units[0])
		return PyCompat.commas(n)
	if n >= 1000000000:
		return _trim(n / 1000000000.0, 2) + "B"
	if n >= 1000000:
		return _trim(n / 1000000.0, 1) + "M"
	if n >= 1000:
		return _trim(n / 1000.0, 1) + "K"
	return str(n)


## 小數點後最多 digits 位、去掉尾巴的 0（12.0 → 12、1.50 → 1.5）。
static func _trim(v: float, digits: int) -> String:
	var s := String.num(v, digits)
	if "." in s:
		s = s.rstrip("0").rstrip(".")
	return s


# ---------------------------------------------------------------- 一鍵：畫、存、放剪貼簿

static var dir_override := ""   # 測試用：卡片改存這裡（不碰玩家的圖片資料夾；那個常常被 OneDrive 同步）


## 卡片存哪：圖片資料夾底下的 Token Eater（拿不到圖片資料夾就放遊戲資料夾的 share_cards）。
static func save_dir() -> String:
	if dir_override != "":
		return dir_override
	var pics := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if pics != "" and DirAccess.dir_exists_absolute(pics):
		return pics.path_join(FOLDER)
	return AppConfig.data_dir().path_join("share_cards")


## 給玩家看的資料夾（最後兩層，例如 Pictures/Token Eater）。
static func short_dir(path: String) -> String:
	var dir := path.get_base_dir()
	return dir.get_base_dir().get_file().path_join(dir.get_file())


## 一鍵：畫好 → 存 PNG → 放進剪貼簿。回傳 {path（空 = 沒存成）, copied}。dir 空 = save_dir()。
func share(data: Dictionary, style: String, dir := "") -> Dictionary:
	var img := await render(data, style)
	return await deliver(img, data, dir)


## 畫好的那張（render 的；收藏頁分享面板按「複製圖片」「分享」時就是玩家剛看到的預覽）→ 存 PNG → 放進剪貼簿（copy = false 就不碰剪貼簿：
## 「分享」只要檔案）。回傳同 share。
func deliver(img: Image, data: Dictionary, dir := "", copy := true) -> Dictionary:
	if img == null or img.is_empty():
		return {"path": "", "copied": false}
	if dir == "":
		dir = save_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var stamp := Time.get_datetime_string_from_system(false, false).replace(":", "").replace("T", "-")   # 2026-12-04-153012
	var path := dir.path_join("token-eater-%s-%s.png" % [String(data.get("agent", "claude")), stamp])
	if img.save_png(path) != OK:
		push_warning("[share] 存不了 %s" % path)
		return {"path": "", "copied": false}
	var copied := false
	if copy:
		copied = await copy_png(path)
	print("[share] %s（剪貼簿：%s）" % [path, "有" if copied else "沒有"])
	return {"path": path, "copied": copied}


## 把 PNG 放進系統剪貼簿：在背景執行緒跑 clipboard_command（PowerShell 要一兩秒才起來），這邊每幀看它好了沒。回 true = 放進去了。
func copy_png(path: String) -> bool:
	var cmd := clipboard_command(path)
	if cmd.is_empty():
		return false
	var t := Thread.new()
	t.start(func() -> int: return OS.execute(String(cmd[0]), PackedStringArray(cmd[1]), [], false))
	while t.is_alive():
		await get_tree().process_frame
	return int(t.wait_to_finish()) == 0


## 放剪貼簿的指令 [程式, 參數]（不支援的平台回空）。Windows：一次性的 PowerShell，WinForms Clipboard 要 STA；
## 同時放點陣圖（每個 app 都認得）跟 PNG 格式（Chrome 系的 X、Discord 貼上不失真），copy = true（程式結束後還在）、忙的話重試 10 次。
## 路徑走環境變數（不用在指令裡跳脫引號）。macOS：osascript 讀成 «class PNGf»。
static func clipboard_command(path: String) -> Array:
	match OS.get_name():
		"Windows":
			OS.set_environment("TOKEN_EATER_CARD", ProjectSettings.globalize_path(path))
			var ps := "; ".join(PackedStringArray([
				"$ErrorActionPreference = 'Stop'",
				"Add-Type -AssemblyName System.Windows.Forms",
				"Add-Type -AssemblyName System.Drawing",
				"$png = [System.IO.MemoryStream]::new([System.IO.File]::ReadAllBytes($env:TOKEN_EATER_CARD))",
				"$img = [System.Drawing.Image]::FromStream($png)",
				"$data = New-Object System.Windows.Forms.DataObject",
				"$data.SetImage($img)",
				"$data.SetData('PNG', $false, $png)",
				"[System.Windows.Forms.Clipboard]::SetDataObject($data, $true, 10, 100)"]))
			return ["powershell", ["-NoProfile", "-NonInteractive", "-STA", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden", "-Command", ps]]
		"macOS":
			return ["osascript", ["-e", "on run argv", "-e", "set the clipboard to (read (POSIX file (item 1 of argv)) as «class PNGf»)",
				"-e", "end run", ProjectSettings.globalize_path(path)]]
	return []


## 「分享」（2026-12-04 David：除了複製，要一顆分享鈕，玩家貼到自己想用的 app）：開系統的分享視窗，分享剛存好的那張 PNG。
## Windows：一次性的 PowerShell 跑 SHARE_PS（Windows 的分享視窗 DataTransferManager；它自己開一個 1×1 的小窗當分享視窗的主人，
## 擺在 at（收藏頁中間，螢幕座標；不在任何螢幕上就放主螢幕中間：主人在螢幕外，分享視窗不出來））。玩家挑好 app 或關掉分享視窗它才結束（分享的資料在它那裡，app 拿完才能走；最多等 10 分鐘）；
## 4 秒內分享視窗沒出來（舊 Windows）或出錯：改開檔案總管、選好那張。結果一行一行寫在 SHARE_LOG（測試看）。
## macOS：沒有指令叫得出分享選單，在 Finder 裡選好那張（右鍵 → 分享）。
## 不等它：開了就回來。回 "sheet"（Windows 分享視窗）、"reveal"（Finder）、""（開不了）。
static func open_share(path: String, at := Vector2i.ZERO) -> String:
	var file := ProjectSettings.globalize_path(path)
	match OS.get_name():
		"Windows":
			var ps := ProjectSettings.globalize_path("user://share_sheet.ps1")
			var f := FileAccess.open(ps, FileAccess.WRITE)
			if f == null:
				return ""
			f.store_string(SHARE_PS)
			f.close()
			OS.set_environment("TOKEN_EATER_CARD", file)
			var spot := _on_screen(at)
			OS.set_environment("TOKEN_EATER_SHARE_AT", "%d,%d" % [spot.x, spot.y])
			OS.set_environment("TOKEN_EATER_SHARE_LOG", ProjectSettings.globalize_path(SHARE_LOG))
			var pid := OS.create_process("powershell", ["-NoProfile", "-NonInteractive", "-STA", "-ExecutionPolicy", "Bypass",
				"-WindowStyle", "Hidden", "-File", ps])
			return "sheet" if pid > 0 else ""
		"macOS":
			return "reveal" if OS.create_process("open", ["-R", file]) > 0 else ""
	return ""


## at 在某個螢幕上就照用，不然主螢幕（可用範圍）的中間。
static func _on_screen(at: Vector2i) -> Vector2i:
	for s in DisplayServer.get_screen_count():
		if DisplayServer.screen_get_usable_rect(s).has_point(at):
			return at
	return DisplayServer.screen_get_usable_rect(DisplayServer.get_primary_screen()).get_center()


const SHARE_LOG := "user://share_sheet.log"
## open_share 在 Windows 跑的 PowerShell（寫成 user://share_sheet.ps1 再 -File 跑；只用 ASCII：PowerShell 5.1 把沒有 BOM 的檔當 ANSI 讀）。
## 環境變數：TOKEN_EATER_CARD（PNG）、TOKEN_EATER_SHARE_AT（"x,y"）、TOKEN_EATER_SHARE_LOG；TOKEN_EATER_SHARE_TEST=1（share_flow 用）：
## 分享視窗出來 1.5 秒就關掉結束、出不來也不開檔案總管。PowerShell 先設成 per-monitor DPI aware：座標跟 Godot 一樣是實際像素。
## IDataTransferManagerInterop 只能從 C# 叫（PowerShell 看不到 COM 介面的方法），所以 Add-Type 一小段；其餘是 PowerShell 的 WinRT。
const SHARE_PS := """# Token Eater: open the Windows share sheet for one saved card PNG (written and run by ShareCard.gd).
$ErrorActionPreference = 'Stop'
$path = [System.IO.Path]::GetFullPath($env:TOKEN_EATER_CARD)   # Godot gives C:/a/b.png; StorageFile and explorer /select want backslashes
$log = $env:TOKEN_EATER_SHARE_LOG
$test = $env:TOKEN_EATER_SHARE_TEST -eq '1'
if ($log) { Set-Content -LiteralPath $log -Value 'start' -Encoding UTF8 }
function Note([string]$s) { if ($log) { Add-Content -LiteralPath $log -Value $s -Encoding UTF8 } }
function Reveal {
	if ($test) { Note 'reveal (test: skipped)'; return }
	Start-Process explorer.exe -ArgumentList ('/select,"' + $path + '"')
	Note 'reveal'
}
try {
	Add-Type -AssemblyName System.Windows.Forms
	Add-Type -AssemblyName System.Runtime.WindowsRuntime
	Add-Type -TypeDefinition '
using System; using System.Runtime.InteropServices;
[ComImport, Guid("3A3DCD6C-3EAB-43DC-BCDE-45671CE800C8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IDataTransferManagerInterop {
	IntPtr GetForWindow([In] IntPtr appWindow, [In] ref Guid riid);
	void ShowShareUIForWindow(IntPtr appWindow);
}
public static class TokenEaterShare {
	[DllImport("user32.dll")] static extern bool SetProcessDpiAwarenessContext(IntPtr value);
	[DllImport("user32.dll")] static extern bool SetProcessDPIAware();
	public static void Dpi() { try { if (!SetProcessDpiAwarenessContext(new IntPtr(-4))) SetProcessDPIAware(); } catch { SetProcessDPIAware(); } }
	[DllImport("combase.dll", PreserveSig = false)]
	static extern void RoGetActivationFactory([MarshalAs(UnmanagedType.HString)] string id, [In] ref Guid iid,
		[MarshalAs(UnmanagedType.Interface)] out IDataTransferManagerInterop factory);
	static IDataTransferManagerInterop Factory() {
		Guid iid = typeof(IDataTransferManagerInterop).GUID; IDataTransferManagerInterop f;
		RoGetActivationFactory("Windows.ApplicationModel.DataTransfer.DataTransferManager", ref iid, out f); return f;
	}
	public static object ForWindow(IntPtr hwnd) {
		Guid iid = new Guid("a5caee9b-8708-49d1-8d36-67d25a8da00c");
		IntPtr p = Factory().GetForWindow(hwnd, ref iid);
		try { return Marshal.GetObjectForIUnknown(p); } finally { Marshal.Release(p); }
	}
	public static void Show(IntPtr hwnd) { Factory().ShowShareUIForWindow(hwnd); }
	[DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
	public static bool InFront(IntPtr hwnd) { return GetForegroundWindow() == hwnd; }
}
'
	[TokenEaterShare]::Dpi()
	$null = [Windows.ApplicationModel.DataTransfer.DataTransferManager, Windows.ApplicationModel.DataTransfer, ContentType = WindowsRuntime]
	$null = [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
	$asTask = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
		$_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
	$task = $asTask.MakeGenericMethod([Windows.Storage.StorageFile]).Invoke($null, @([Windows.Storage.StorageFile]::GetFileFromPathAsync($path)))
	$null = $task.Wait(-1)
	$script:file = $task.Result
	$at = @(($env:TOKEN_EATER_SHARE_AT -split ',') | ForEach-Object { [int]$_ })
	$form = New-Object System.Windows.Forms.Form
	$form.FormBorderStyle = 'None'
	$form.ShowInTaskbar = $false
	$form.StartPosition = 'Manual'
	$form.Size = New-Object System.Drawing.Size 1, 1
	$form.Location = New-Object System.Drawing.Point $at[0], $at[1]
	$form.Show()
	$form.Activate()
	Note ('front ' + [TokenEaterShare]::InFront($form.Handle))
	$dtm = [TokenEaterShare]::ForWindow($form.Handle)
	$script:state = ''
	$dtm.add_DataRequested({ param($s, $e)
		$d = $e.Request.Data
		$d.Properties.Title = 'Token Eater'
		$d.Properties.ApplicationName = 'Token Eater'
		$items = New-Object 'System.Collections.Generic.List[Windows.Storage.IStorageItem]'
		$items.Add($script:file)
		$d.SetStorageItems($items)
		$d.SetBitmap([Windows.Storage.Streams.RandomAccessStreamReference]::CreateFromFile($script:file))
		try {
			$d.add_ShareCompleted({ $script:state = 'completed' })
			$d.add_ShareCanceled({ $script:state = 'canceled' })
		} catch { }
		$script:state = 'requested'
		Note ('requested at ' + $at[0] + ',' + $at[1])
	})
	[TokenEaterShare]::Show($form.Handle)
	$t0 = Get-Date
	$shown = $null
	while ($true) {
		[System.Windows.Forms.Application]::DoEvents()
		Start-Sleep -Milliseconds 50
		$sec = ((Get-Date) - $t0).TotalSeconds
		if ($script:state -eq '' -and $sec -gt 6) { Note 'no sheet'; Reveal; break }
		if ($script:state -eq 'completed' -or $script:state -eq 'canceled') { break }
		if ($test -and $script:state -eq 'requested') {
			if ($shown -eq $null) { $shown = Get-Date } elseif (((Get-Date) - $shown).TotalSeconds -gt 1.5) { break }
		}
		if ($sec -gt 600) { break }
	}
	Note ('done ' + $script:state)
	$form.Close()
} catch {
	Note ('error ' + $_)
	Reveal
}
"""


# ---------------------------------------------------------------- 畫

## 照 style（a / b / c / d，不認得 = a）畫一張卡。要在場景樹裡、有視窗（headless 畫不出來，回 null）。
func render(data: Dictionary, style := "a") -> Image:
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.transparent_bg = false
	vp.disable_3d = true
	vp.gui_disable_input = true
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR   # 平滑風格的圖：線性取樣（同 Main）
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var root := Control.new()
	root.size = Vector2(SIZE)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	vp.add_child(root)
	match style.to_lower():
		"b":
			_build_b(root, data)
		"c":
			_build_c(root, data)
		"d":
			_build_d(root, data)
		_:
			_build_a(root, data)
	# 等它真的畫出來（容器排版要一幀、畫要一幀）；主視窗沒在畫（macOS 被擋住）也不會卡死：最多等 3 秒
	var start := Engine.get_frames_drawn()
	var t0 := Time.get_ticks_msec()
	while Engine.get_frames_drawn() < start + 3 and Time.get_ticks_msec() - t0 < 3000:
		await get_tree().process_frame
	var img: Image = null
	if DisplayServer.get_name() != "headless":
		img = vp.get_texture().get_image()
	vp.queue_free()
	return img


## A 母雞護照（NH 護照）：上面一條「PASSPORT」、中間花紋那條放大頭照＋欄位、下面登記日跟一排 ‹‹‹。
## 好玩的只有一個：蓋歪在大頭照角上的 Lv 橡皮章。今天有連吃就多一欄「最佳連吃 ×N」（×N 是遊戲裡連吃計數器的樣子）。
func _build_a(root: Control, data: Dictionary) -> void:
	var agent := agent_of(data)
	var col: Color = agent.color
	var lv := level_of(data)
	var lang := Lang.current()
	var combo := int(data.get("combo", 0))
	_rect(root, Rect2(Vector2.ZERO, Vector2(SIZE)), PAPER)
	_paint(root, func(c: Control) -> void:   # 頂上一排虛線（護照的騎縫線）
		var x := 40.0
		while x < SIZE.x - 40.0:
			c.draw_line(Vector2(x, 20), Vector2(minf(x + 46.0, SIZE.x - 40.0), 20), HAIR, 3.0)
			x += 58.0)
	# 抬頭：PASSPORT 夾在兩條線中間
	var head := Lang.t("護照")
	var hf := font(500, 5)
	var hw := hf.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	_text(root, head, Rect2(0, 38, SIZE.x, 46), 26, MUTED, hf, HORIZONTAL_ALIGNMENT_CENTER)
	_rect(root, Rect2(SIZE.x / 2.0 - hw / 2.0 - 30.0 - 140.0, 60, 140, 2), Color(MUTED, 0.5))
	_rect(root, Rect2(SIZE.x / 2.0 + hw / 2.0 + 30.0, 60, 140, 2), Color(MUTED, 0.5))
	# 中間那條：同色系的小蛋花紋（收藏頁那顆蛋的形狀），右下一顆淡淡的金蛋剪影（NH 右下的島）
	var band := _rect(root, Rect2(0, 104, SIZE.x, 434), BAND)
	band.clip_contents = true
	_eggs(band, BAND.darkened(0.03))
	_silhouette(band, data.get("egg_tex"), 2, 0, Vector2(1062, 330), 380.0, BAND.darkened(0.055))
	# 大頭照：白框圓角方形，裡面淡淡的主題色，她在窩裡（照這隻自己的大小填滿，窩底被框切掉一點）
	var frame := Rect2(116, 146, 338, 338)
	_panel(root, frame, WHITE, Color.TRANSPARENT, 0, 66)
	var win := _panel(root, frame.grow(-14), col.lerp(WHITE, 0.8), Color.TRANSPARENT, 0, 54)
	win.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_stage(win, data, Rect2(16, 14, win.size.x - 32, win.size.y + 4), 9.0, true, false)
	_stamp(root, Vector2(214, 492), "Lv%d" % lv, col, -8.0)
	# 對話框：她說一句話
	_bubble(root, Vector2(504, 126), Lang.t(SAYS[lv - 1]))
	# 欄位（細線隔開）：誰餵的、幾級多重、名字、今天吃掉、今天最好的連吃（沒有就不列；有的話每欄擠一點）
	var x := 512.0
	var w := 540.0
	var rows: Array[String] = ["fed", "lv", "name", "ate"]
	if combo > 0:
		rows.append("combo")
	var tight := combo > 0
	var y := 206.0 if tight else 208.0
	var pad := 8.0 if tight else 12.0
	for i in rows.size():
		var h := (64.0 if tight else 72.0) if rows[i] == "name" else (46.0 if tight else 50.0)
		var mid := y + h / 2.0
		match rows[i]:
			"fed":
				_dot(root, Vector2(x + 14, mid), 10.0, col)
				_text(root, Lang.t("餵食：%s") % Lang.t(agent.name), Rect2(x + 38, y, w - 38, h), 30, INK, font(500))
			"lv":
				_text(root, "Lv%d · %s" % [lv, weight_text(data)], Rect2(x + 4, y, w, h), 30, INK, font(500))
			"name":
				_text(root, Lang.t(String(data.get("name", HEN_NAME))), Rect2(x + 2, y, w, h), 48 if tight else 52, INK, font(700))
			"ate":
				_sprite(root, data.get("coin_tex"), 4, 0, Vector2(x + 14, mid), 30.0)
				_text(root, Lang.t("今天吃了 %s token") % short_tokens(int(data.get("tokens", 0)), lang), Rect2(x + 38, y, w - 38, h), 30, INK, font(500))
			"combo":
				var label := Lang.t("最佳連吃")
				var lw := font(500).get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
				_text(root, label, Rect2(x + 4, y, lw + 6, h), 30, INK, font(500))
				_combo_n(root, combo, Vector2(x + 4 + lw + 18, mid), 36)
		y += h
		if i < rows.size() - 1:
			y += pad
			_rect(root, Rect2(x, y, w, 2), HAIR)
			y += 2.0 + pad
	_bond_line(root, data, Rect2(x, 542, w + 24, 36), 22, MUTED)   # personality + hearts: just under the band, in line with the fields
	# 底下：登記日、機器讀的那排 ‹‹‹、Token Eater
	_text(root, Lang.t("登記 %s") % String(data.get("date", "")), Rect2(122, 582, 440, 48), 26, MUTED, font(500))
	_chevrons(root, Rect2(610, 596, 300, 20), Color(MUTED, 0.55))
	_text(root, "Token Eater", Rect2(880, 582, 196, 48), 26, MUTED, font(700), HORIZONTAL_ALIGNMENT_RIGHT)


## B 一個數字（Duolingo 分享卡）：一張白卡三行字（只有數字大）、卡片裡左下小字 Token Eater；
## 今天有連吃就在句子下面多一小行「最佳連吃 ×N」（×N 是遊戲裡連吃計數器的樣子，但比 token 數字小很多）。
## 第三版的底（2026-12-04 David：「the whole background being that color is ugly. Just keep the text the same color as the AI agent.
## But change the background to other pattern and colors. Maybe piles of tokens?」）：底不用主題色了，卡片裡的字還是主題色。
## 畫了三種給他挑（深藍＋金幣山、天空藍＋金幣山、奶油黃＋金幣花紋），他挑奶油黃（「looks less AI slop」），金幣山那兩種拿掉了：
## 奶油黃＋淡淡的金幣花紋（遊戲裡的金幣，排法同 A 的蛋花紋）；她跟第二版一樣大、頭壓到卡片、被右邊切掉。
func _build_b(root: Control, data: Dictionary) -> void:
	_rect(root, Rect2(Vector2.ZERO, Vector2(SIZE)), B_BG)
	_coin_pattern(root, data.get("coin_tex"), 0.22)
	var card := _b_card(root, data)
	_bond_line(root, data, Rect2(card.position.x + 62.0, card.end.y + 10.0, card.size.x - 62.0, 44), 24, INK)   # personality + hearts: under the white card
	# 她：照這隻自己的大小放到約 600 px 寬（最多 3.4 倍，再大就糊），頭壓進卡片右邊 44 px，右邊、窩底被圖切掉；頭頂留 30 px
	var h := _hen(root, data, false)
	var box: Rect2 = h.box
	var body: Rect2 = h.hen
	var k := minf(600.0 / body.size.x, 3.4)
	var bottom := maxf(30.0 - box.position.y * k, SIZE.y + 20.0)
	_place(h, k, Vector2(card.end.x - 44.0 - body.position.x * k, bottom))


## B 的白卡：三行字（主題色，只有數字大）、連吃那行、卡片裡左下的 Token Eater。回傳卡片的框。
func _b_card(parent: Control, data: Dictionary) -> Rect2:
	var col: Color = agent_of(data).color
	var combo := int(data.get("combo", 0))
	var card := Rect2(84, 84, 600, 507)
	_panel(parent, card, Color.WHITE, Color.TRANSPARENT, 0, 36)
	var x := card.position.x + 62.0
	var w := 450.0
	var f := font(700)
	var y := 136.0 if combo > 0 else 150.0
	_text(parent, Lang.t("我的雞今天吃了"), Rect2(x, y, w, 60), 44, col, f)
	_text(parent, short_tokens(int(data.get("tokens", 0)), Lang.current()), Rect2(x - 6, y + 60, w, 180), 168, col, f)
	_text(parent, Lang.t("個 token"), Rect2(x, y + 242, w, 60), 44, col, f)
	if combo > 0:
		var label := Lang.t("最佳連吃")
		var lw := font(500).get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		_text(parent, label, Rect2(x, y + 318, lw + 6, 48), 30, col, font(500))
		_combo_n(parent, combo, Vector2(x + lw + 16, y + 342), 38)
	_text(parent, "Token Eater", Rect2(x, 518 if combo > 0 else 506, w, 44), 30, INK, f)
	return card


## C 桌面快照（Unpacking 的白框＋貼紙、Bongo Cat 的底欄）：歪 1.5° 的白框照片，拍她在桌面上的樣子；
## 照片下面手寫一行今天吃掉多少；角上三張白邊貼紙：遊戲裡的金蛋、金幣，一張 Lv。
func _build_c(root: Control, data: Dictionary) -> void:
	var col: Color = agent_of(data).color
	_rect(root, Rect2(Vector2.ZERO, Vector2(SIZE)), KRAFT)
	var outer := Rect2(196, 30, 796, 604)
	var pol := Control.new()
	pol.position = outer.position
	pol.size = outer.size
	pol.pivot_offset = outer.size / 2.0
	pol.rotation_degrees = -1.5
	pol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(pol)
	_panel(pol, Rect2(Vector2(8, 10), outer.size), Color(INK, 0.1), Color.TRANSPARENT, 0, 4)   # 硬陰影（不糊）
	_panel(pol, Rect2(Vector2.ZERO, outer.size), Color.WHITE, Color.TRANSPARENT, 0, 4)
	var photo := _panel(pol, Rect2(26, 26, outer.size.x - 52, 474), WALLPAPER, Color.TRANSPARENT, 0, 2)
	photo.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_desktop(photo, data)
	var lang := Lang.current()
	_text(pol, Lang.t("今天 %s token") % short_tokens(int(data.get("tokens", 0)), lang), Rect2(40, 506, outer.size.x - 80, 92), 50, INK,
		hand_font() if lang == "en" else font(500), HORIZONTAL_ALIGNMENT_CENTER)   # 手寫字型沒有中日韓字：那幾種語言用內文字
	_bond_line(root, data, Rect2(outer.position.x, 644, outer.size.x, 28), 20, INK, HORIZONTAL_ALIGNMENT_CENTER)   # personality + hearts: on the desk under the photo
	_sticker(root, data.get("egg_tex"), 2, 0, Vector2(222, 76), 132.0, -14.0)
	_sticker(root, data.get("coin_tex"), 4, 0, Vector2(984, 66), 92.0, 11.0)
	_lv_sticker(root, Vector2(958, 574), "Lv%d" % level_of(data), col, -6.0)


## C 照片裡面：素色桌布、右下角她坐在窩裡、窩下面我們的底欄（真的 UsageBar ＋ ≡）、最下面 Windows 工作列（右邊時鐘）；
## 今天有連吃就把最好的那次照遊戲裡的樣子飄在她上面、尾巴那側（ComboCounter 的三行、歪 6°、同 anchor）。
## 大小照遊戲裡的比例：UI 放大 ui 倍，雞再乘遊戲的 zoom（底欄不跟著 zoom，同 Main）；zoom 照放得下這隻（含帽子、連吃）算，像玩家自己調大。
func _desktop(photo: Control, data: Dictionary) -> void:
	var size := photo.size
	var ui := 1.25
	var task_top := size.y - TASKBAR_H * ui
	_rect(photo, Rect2(0, task_top, size.x, TASKBAR_H * ui), TASKBAR)
	_rect(photo, Rect2(0, task_top, size.x, 1), TASKBAR_LINE)
	var clock := SystemFont.new()
	clock.font_names = PackedStringArray(["Segoe UI Variable Text", "Segoe UI", "SF Pro Text", "Helvetica Neue"])
	_text(photo, String(data.get("time", "10:24")), Rect2(0, task_top + 5 * ui, size.x - 16 * ui, 20 * ui), int(12 * ui), TASKBAR_INK, clock, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(photo, String(data.get("date", "")), Rect2(0, task_top + 23 * ui, size.x - 16 * ui, 20 * ui), int(12 * ui), TASKBAR_INK, clock, HORIZONTAL_ALIGNMENT_RIGHT)
	var strip_top := task_top - (BAR_H + BAR_MARGIN + BAR_BOTTOM_MARGIN) * ui
	var h := _hen(photo, data, false)
	var box: Rect2 = h.box
	var body: Rect2 = h.hen
	var combo := int(data.get("combo", 0))
	var tokens_per := int(data.get("tokens_per", 10000))
	var p := Juice.preset(null, "combo")
	var need := -box.position.y   # 窩底以上要多高（World px）
	var extent := Vector2.ZERO
	if combo > 0:
		extent = _combo_extent(combo, tokens_per)
		need = maxf(need, -(body.position.y + float(p.anchor_y) * body.size.y) + extent.y)
	var k := minf(1.9, (strip_top - 22.0) / (need + NEST_OVER_BAR))   # 世界倍率（= ui × 遊戲的 zoom）
	var nest := Vector2(size.x * 0.64, strip_top - NEST_OVER_BAR * k)
	_place(h, k, nest)
	if combo > 0:
		var hb := Rect2(nest + body.position * k, body.size * k)
		var half := extent * k / 2.0
		var at := Vector2(hb.end.x - float(p.anchor_x) * hb.size.x, hb.position.y + float(p.anchor_y) * hb.size.y - half.y)
		at.x = clampf(at.x, half.x + 10.0, size.x - half.x - 10.0)
		at.y = maxf(at.y, half.y + 10.0)
		_combo_block(photo, combo, tokens_per, k, at)
	var bar_w := (BAR_BOX_W + BAR_SEP + BAR_H) * ui
	var bx := nest.x - bar_w / 2.0
	var by := strip_top + BAR_MARGIN * ui
	var bar := UsageBar.new()
	bar.font_size = roundi(UsageBar.FONT_SIZE * ui)
	bar.outline_px = roundi(UsageBar.OUTLINE_PX * ui)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	photo.add_child(bar)
	bar.position = Vector2(bx, by)
	bar.size = Vector2(BAR_BOX_W, BAR_H) * ui
	var ratio := float(data.get("ratio", -1.0))
	if ratio >= 0.0:
		bar.set_still(ratio * 100.0)   # session %：血條定在現在的 %（不填、不抖、不出聲）
	else:
		bar.set_text(PyCompat.commas(int(data.get("tokens", 0))))
	var menu := Button.new()   # ≡（同 Main._build_bar）
	menu.text = "≡"
	menu.focus_mode = Control.FOCUS_NONE
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.add_theme_font_size_override("font_size", roundi(18 * ui))
	menu.add_theme_color_override("font_color", BAR_INK)
	menu.add_theme_stylebox_override("normal", PrizeArt.make_style(BAR_BG, Color.TRANSPARENT, roundi(6 * ui), 0))
	photo.add_child(menu)
	menu.position = Vector2(bx + (BAR_BOX_W + BAR_SEP) * ui, by)
	menu.size = Vector2(BAR_H, BAR_H) * ui


## D 母雞卡（收藏頁的物品格放大；Spotify Wrapped 那種收藏卡）：白底、稀有度色的框（級數挑稀有度：Lv1 普通灰、Lv2 稀有藍、
## Lv3 傳說紫、Lv4 神話金；顏色同 prizes.json、框粗細同 DashUI.RARITY_BORDER，放大 CARD_K 倍），奶油色小窗裡她在窩裡，
## 下面名字、「餵食：Claude Code」當類型那行（同獎品卡上稀有度那行），再三行安靜的數字（今天吃掉、最好的連吃、Lv 跟體重）；
## 卡片右邊一句白話。沒有閃卡、反光、星星（收藏頁傳說、神話格上那層會動的光也不畫）。
func _build_d(root: Control, data: Dictionary) -> void:
	var agent := agent_of(data)
	var lv := level_of(data)
	var lang := Lang.current()
	var combo := int(data.get("combo", 0))
	var rarity: String = RARITY_OF_LEVEL[lv - 1]
	var rc: Color = RARITY_COLORS[rarity]
	_rect(root, Rect2(Vector2.ZERO, Vector2(SIZE)), PAPER)   # 收藏頁視窗的底色
	var rows: Array[String] = ["ate"]
	if combo > 0:
		rows.append("combo")
	rows.append("lv")
	var bw := float(DashUI.RARITY_BORDER.get(rarity, 4)) * CARD_K
	var inner := bw + 14.0
	var art_h := 250.0
	var row_h := 42.0
	var w := 404.0
	var h := inner + art_h + 10.0 + 50.0 + 34.0 + 12.0 + rows.size() * row_h + (rows.size() - 1) * 14.0 + inner
	var card := Control.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.size = Vector2(w, h)
	card.position = Vector2(150, (SIZE.y - h) / 2.0)
	card.pivot_offset = card.size / 2.0
	card.rotation_degrees = -2.0
	root.add_child(card)
	_panel(card, Rect2(Vector2(0, 8), card.size), Color(INK, 0.1), Color.TRANSPARENT, 0, int(12 * CARD_K))   # 硬陰影（不糊）
	_panel(card, Rect2(Vector2.ZERO, card.size), Color.WHITE, rc, int(bw), int(12 * CARD_K))
	var art := Rect2(inner, inner, w - inner * 2.0, art_h)
	var win := _panel(card, art, DashUI.EMPTY, Color.TRANSPARENT, 0, 18)
	win.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_stage(win, data, Rect2(16, 16, art.size.x - 32, art.size.y - 30), 9.0, false, false)
	var y := art.end.y + 10.0
	_text(card, Lang.t(String(data.get("name", HEN_NAME))), Rect2(inner, y, w - inner * 2.0, 50), 36, INK, font(700), HORIZONTAL_ALIGNMENT_CENTER)
	y += 50.0
	_text(card, Lang.t("餵食：%s") % Lang.t(agent.name), Rect2(inner, y, w - inner * 2.0, 34), 24, agent.color, font(500), HORIZONTAL_ALIGNMENT_CENTER)
	y += 34.0 + 12.0
	var x := inner + 8.0
	var rw := w - x * 2.0
	_rect(card, Rect2(x, y - 8.0, rw, 2), HAIR)
	for i in rows.size():
		var mid := y + row_h / 2.0
		match rows[i]:
			"ate":
				_sprite(card, data.get("coin_tex"), 4, 0, Vector2(x + 12, mid), 26.0)
				_text(card, Lang.t("今天 %s token") % short_tokens(int(data.get("tokens", 0)), lang), Rect2(x + 34, y, rw - 34, row_h), 24, INK, font(500))
			"combo":
				var label := Lang.t("最佳連吃")
				var lw := font(500).get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
				_text(card, label, Rect2(x + 2, y, lw + 6, row_h), 24, INK, font(500))
				_combo_n(card, combo, Vector2(x + 2 + lw + 14, mid), 30)
			"lv":
				_text(card, "Lv%d · %s" % [lv, weight_text(data)], Rect2(x + 2, y, rw, row_h), 24, INK, font(500))
		y += row_h
		if i < rows.size() - 1:
			_rect(card, Rect2(x, y + 6.0, rw, 2), HAIR)
			y += 14.0
	# 卡片右邊：一句白話＋小小的 Token Eater
	_para(root, Lang.t("我的雞今天吃了 %s token。") % short_tokens(int(data.get("tokens", 0)), lang), Rect2(660, 210, 470, 250), 58, INK, font(700))
	_bond_line(root, data, Rect2(660, 486, 470, 44), 26, MUTED)   # personality + hearts: under the sentence
	_text(root, "Token Eater", Rect2(660, 582, 450, 48), 26, MUTED, font(700), HORIZONTAL_ALIGNMENT_RIGHT)


# ---------------------------------------------------------------- 零件

## The words of the footer line before the heart: "Tiger Mom ·" (in the current language).
static func bond_text(bond: Dictionary) -> String:
	return Lang.t(String(bond.get("personality", PetBond.CUSTOM_DEFAULT))) + " ·"


## Personality + Friendship Hearts footer (PetBond, 2026-12-13): one line "Personality · ♥ 7/10" inside rect (shrunk to
## fit): the personality in the card's own ink, a small flat heart in the pet's friendship colour (10 hearts: iridium,
## no star), the hearts as "7/10" / "10/10", and after it a small gold tag with a white four-point star + SHINY when the
## pet is shiny. No glow, no gradient. Nothing is drawn when the card data has no "bond". Returns true when it drew the line.
func _bond_line(parent: Control, data: Dictionary, rect: Rect2, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> bool:
	var bond: Dictionary = data.get("bond", {})
	if bond.is_empty():
		return false
	var f := font(500)
	var bold := font(700)
	var text := bond_text(bond)
	var hearts := clampi(int(bond.get("hearts", 0)), 0, PetBond.MAX_HEARTS)
	var num := PetBond.score(hearts)
	var shiny := bool(bond.get("shiny", false))
	var tag := PetDna.shiny_name()
	var s := size
	var tw := 0.0
	var nw := 0.0
	var gw := 0.0
	var total := 0.0
	while true:
		tw = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
		nw = bold.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
		gw = bold.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(s * 0.8)).x + s * 1.9 if shiny else 0.0   # star + padding
		total = tw + s * 1.75 + nw + (gw + s * 0.6 if shiny else 0.0)   # words, gap + heart + gap, number, tag
		if s <= 12 or total <= rect.size.x:
			break
		s -= 2
	var x := rect.position.x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x += (rect.size.x - total) / 2.0
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x += rect.size.x - total
	_text(parent, text, Rect2(x, rect.position.y, tw + 4.0, rect.size.y), s, color, f)
	var hc := Vector2(x + tw + s * 0.9, rect.position.y + rect.size.y / 2.0)
	var hs := float(s)
	_paint(parent, func(c: Control) -> void:
		PetBond.draw_heart(c, hc, hs, PetBond.color(hearts)))
	_text(parent, num, Rect2(x + tw + s * 1.75, rect.position.y, nw + 4.0, rect.size.y), s, color, bold)
	if shiny:
		var th := s * 1.4
		var tr := Rect2(x + total - gw, rect.position.y + (rect.size.y - th) / 2.0, gw, th)

		_panel(parent, tr, PetDna.SHINY_COLOR, Color.TRANSPARENT, 0, int(th / 2.0))
		var c0 := Vector2(tr.position.x + s * 0.8, tr.get_center().y)
		var r := s * 0.42
		_paint(parent, func(c: Control) -> void:
			var pts := PackedVector2Array()
			for i in 8:
				pts.append(c0 + Vector2.from_angle(TAU * float(i) / 8.0 - PI / 2.0) * (r if i % 2 == 0 else r * 0.36))
			c.draw_colored_polygon(pts, Color.WHITE))
		_text(parent, tag, Rect2(tr.position.x + s * 1.35, tr.position.y, gw - s * 1.35, th), roundi(s * 0.8), Color.WHITE, bold)
	return true

## 窩＋雞（座標同 Main 的 World：原點 = 窩底中心；身上的配件、羽毛色、Lv4 金光照遊戲裡），還沒縮放、還沒擺位置（見 _place）。
## 回傳 {stage, flip, box = 窩＋這隻（含帽子、窩飾）的外框, hen = 只有她（含帽子）, ref = 窩 ∪ Lv4 最胖的身體＋一頂帽子的高度}：
## World px，flip 已經翻好。
## 遊戲裡她面向左（螢幕中間）；face_right = 翻回原圖的面向右（A 她在左、看著右邊的欄位）。
func _hen(parent: Node, data: Dictionary, face_right: bool) -> Dictionary:
	var k := float(Hen.K)
	var stage := Node2D.new()
	parent.add_child(stage)
	var nest_tex: Texture2D = data.get("nest_tex")
	var nest := Sprite2D.new()
	nest.centered = false
	nest.texture = nest_tex
	nest.offset = Vector2(-64, -64) * k
	nest.scale = Vector2.ONE * NEST_SCALE / k
	stage.add_child(nest)
	var look: Dictionary = data.get("look", {})
	var lv := level_of(data)
	var holder := Node2D.new()
	holder.position = Vector2(NEST_SEAT_DX + float(Hen.SEAT_ADJ_X_FAT[lv - 1]), -NEST_HOLLOW_DY + NEST_SEAT_DY + float(Hen.SEAT_ADJ_FAT[lv - 1]))
	holder.scale = Vector2.ONE * Hen.BASE_SCALE * float(Hen.SCALES_FAT[lv - 1])
	stage.add_child(holder)
	var box := Rect2(Vector2(-64, -64) * NEST_SCALE, Vector2(128, 64) * NEST_SCALE)   # 窩（128×64 格 × 1.5）
	var ref := box
	var body := box
	var rig := HenRig.new()
	holder.add_child(rig)
	if rig.setup(null, String(look.get("dir", "")), Hen.CELL):
		rig.set_level(lv)
		var acc: Dictionary = look.get("acc", {})
		for slot in HenRig.SLOTS:
			var a: Dictionary = acc.get(slot, {})
			if not a.is_empty():
				rig.set_accessory(slot, a.get("tex"), a.get("placement", {}))
		var tint: Color = look.get("tint", Color.WHITE)
		rig.modulate = tint * LV4_GLOW if lv == 4 else tint
		var feather: Color = data.get("feather", Color(0, 0, 0, 0))
		if feather.a > 0.0:
			rig.set_feather(feather)
		body = holder.transform * rig.content_box(lv)
		box = box.merge(body)
		# 倍率照「最胖的 Lv4 + 一頂帽子的高度」算：四級同一個倍率，瘦雞在窩裡小小一隻、胖雞塞滿
		var lv4 := Transform2D(0.0, Vector2.ONE * Hen.BASE_SCALE * float(Hen.SCALES_FAT[3]), 0.0,
			Vector2(NEST_SEAT_DX + float(Hen.SEAT_ADJ_X_FAT[3]), -NEST_HOLLOW_DY + NEST_SEAT_DY + float(Hen.SEAT_ADJ_FAT[3])))
		var fat := lv4 * rig.body_box(4)
		ref = ref.merge(Rect2(fat.position - Vector2(0, HAT_ROOM), fat.size + Vector2(0, HAT_ROOM)))
	else:
		push_warning("[share] 畫不出切件骨架：%s" % look.get("dir", ""))
		rig.queue_free()
	var front := Sprite2D.new()   # 窩前緣草堆：蓋住她的肚子（同 Main 的 NestFront，z 1）
	front.centered = false
	front.z_index = 1
	var front_tex: Texture2D = data.get("front_tex")
	if front_tex != null:
		front.texture = front_tex
		front.offset = nest.offset
	elif nest_tex != null:
		front.texture = nest_tex
		front.region_enabled = true
		front.region_rect = Rect2(0, NEST_FRONT_Y * k, 128 * k, (64 - NEST_FRONT_Y) * k)
		front.offset = nest.offset + Vector2(0, NEST_FRONT_Y * k)
	front.scale = nest.scale
	stage.add_child(front)
	for d in data.get("decos", []):
		var s := Sprite2D.new()
		s.centered = false
		s.texture = d.tex
		s.offset = d.offset
		s.position = d.position
		s.scale = d.scale
		front.add_child(s)
	if face_right:
		box = Rect2(-box.end.x, box.position.y, box.size.x, box.size.y)
		ref = Rect2(-ref.end.x, ref.position.y, ref.size.x, ref.size.y)
		body = Rect2(-body.end.x, body.position.y, body.size.x, body.size.y)
	return {"stage": stage, "flip": face_right, "box": box, "hen": body, "ref": ref}


## 把 _hen 做好的那組縮成 k 倍、窩底中心擺在 at。
func _place(h: Dictionary, k: float, at: Vector2) -> void:
	var stage: Node2D = h.stage
	stage.scale = Vector2(-k if bool(h.flip) else k, k)
	stage.position = at


## 擺進 area：縮放 = min(want, 放得下的)，窩底貼 area 底邊、左右置中。same_scale = 照 ref（四級同一個倍率）；false = 照這隻自己的大小填滿。
func _stage(parent: Control, data: Dictionary, area: Rect2, want: float, face_right := true, same_scale := true) -> void:
	var h := _hen(parent, data, face_right)
	var box: Rect2 = h.box
	var ref: Rect2 = h.ref if same_scale else box
	var fit := minf(want, minf(area.size.x / ref.size.x, area.size.y / ref.size.y))
	fit = minf(fit, minf(area.size.x / maxf(box.size.x, 1.0), area.size.y / maxf(box.size.y, 1.0)))
	var x := area.get_center().x - ref.get_center().x * fit
	x = clampf(x, area.position.x - box.position.x * fit, area.end.x - box.end.x * fit) if box.size.x * fit <= area.size.x else x
	_place(h, fit, Vector2(x, area.end.y - box.end.y * fit))


## Fredoka（同連吃計數器、商店圖）指定字重；中日韓字退回系統字（DashUI.font，同字重）。卡片只用兩種字重：500 內文、700 強調。
## spacing = 字距（px，A 的 PASSPORT）。
static func font(weight: int, spacing := 0) -> Font:
	var key := "%d/%d" % [weight, spacing]
	if not _fonts.has(key):
		var v := FontVariation.new()
		var base: FontFile = load(ComboCounter.FONT_PATH) as FontFile if ResourceLoader.exists(ComboCounter.FONT_PATH) else null
		if base != null:
			v.base_font = base
			v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
			v.fallbacks = [DashUI.font(weight)]
		else:
			v.base_font = DashUI.font(weight)
		v.spacing_glyph = spacing
		_fonts[key] = v
	return _fonts[key]


## C 照片下面的手寫字：系統的手寫字型（Windows Ink Free、macOS Bradley Hand…），中日韓字退回 Fredoka 那串。
static func hand_font() -> Font:
	if not _fonts.has("hand"):
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Ink Free", "Segoe Print", "Bradley Hand", "Noteworthy", "Chalkboard SE"])
		f.fallbacks = [font(500)]
		_fonts["hand"] = f
	return _fonts["hand"]


## 一行字放進 rect（垂直置中；太寬就縮小字級）。字要先 Lang.t 過（Label 不再自動翻）。
func _text(parent: Control, text: String, rect: Rect2, size: int, color: Color, f: Font, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.text = text
	var ls := LabelSettings.new()
	ls.font = f
	ls.font_color = color
	var s := size
	while s > 12 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > rect.size.x:
		s -= 2
	ls.font_size = s
	l.label_settings = ls
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = rect.position
	l.size = rect.size
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## 色塊（直角）。
func _rect(parent: Control, rect: Rect2, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.position = rect.position
	r.size = rect.size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


## 圓角色塊（描邊 border_w，0 = 不描）。
func _panel(parent: Control, rect: Rect2, fill: Color, border: Color, border_w: int, radius: int) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	p.add_theme_stylebox_override("panel", sb)
	p.position = rect.position
	p.size = rect.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


## 蓋滿 parent 的一張 Painter（paint 自己畫）。
func _paint(parent: Control, paint: Callable) -> Painter:
	var p := Painter.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size = parent.size
	p.paint = paint
	parent.add_child(p)
	return p


## 主題色的小圓點（「餵食」前面）。
func _dot(parent: Control, center: Vector2, r: float, color: Color) -> void:
	_paint(parent, func(c: Control) -> void: c.draw_circle(center, r, color, true, -1.0, true))


## 遊戲裡的一格圖（hframes 格裡的第 frame 格），中心 center、高 height（縮小用線性取樣：像素金幣縮小用最近取樣會鋸齒）。
func _sprite(parent: Node, tex: Texture2D, hframes: int, frame: int, center: Vector2, height: float) -> Sprite2D:
	if tex == null:
		return null
	var s := Sprite2D.new()
	s.texture = tex
	s.hframes = hframes
	s.frame = frame
	s.position = center
	s.scale = Vector2.ONE * height / float(tex.get_height())
	parent.add_child(s)
	return s


## 同一格圖的剪影（只有形狀、一個顏色）：A 的淡金蛋浮水印。
func _silhouette(parent: Node, tex: Texture2D, hframes: int, frame: int, center: Vector2, height: float, color: Color) -> void:
	var s := _sprite(parent, tex, hframes, frame, center, height)
	if s != null:
		s.material = _flat_material(color)


static func _flat_material(color: Color) -> ShaderMaterial:
	var key := color.to_html()
	if not _flat.has(key):
		var sh := Shader.new()
		sh.code = FLAT_SHADER
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("tint", color)
		_flat[key] = m
	return _flat[key]


## 收藏頁那顆蛋（DashUI.ICON_EGG 的路徑，20×24 格：上面尖、下面圓）的外形：中心 center、高 h、轉 rot 弧度。
static func egg_points(center: Vector2, h: float, rot := 0.0) -> PackedVector2Array:
	var raw: Array[Vector2] = []
	for i in 10:   # 左上：(10,2) → (2,15)
		raw.append(_cubic(Vector2(10, 2), Vector2(5, 2), Vector2(2, 10), Vector2(2, 15), i / 10.0))
	for i in 12:   # 下半圓：圓心 (10,15)、半徑 8，經過 (10,23)
		raw.append(Vector2(10, 15) + Vector2.from_angle(PI - PI * i / 12.0) * 8.0)
	for i in 10:   # 右上：(18,15) → (10,2)
		raw.append(_cubic(Vector2(18, 15), Vector2(18, 10), Vector2(15, 2), Vector2(10, 2), i / 10.0))
	var pts := PackedVector2Array()
	for p in raw:
		pts.append(center + ((p - Vector2(10, 12.5)) * (h / 21.0)).rotated(rot))
	return pts


static func _cubic(a: Vector2, b: Vector2, c: Vector2, d: Vector2, t: float) -> Vector2:
	var u := 1.0 - t
	return a * u * u * u + b * 3.0 * u * u * t + c * 3.0 * u * t * t + d * t * t * t


## A 中間那條的花紋：交錯排的小蛋，一左一右歪一點，顏色只比底深一點點（NH 護照的葉子花紋）。
func _eggs(parent: Control, color: Color) -> void:
	_paint(parent, func(c: Control) -> void:
		var step := 64.0
		var row := 0
		var y := 26.0
		while y < c.size.y + 20.0:
			var x := 24.0 + (step / 2.0 if row % 2 == 1 else 0.0)
			var i := 0
			while x < c.size.x + 20.0:
				c.draw_colored_polygon(egg_points(Vector2(x, y), 22.0, 0.3 if (i + row) % 2 == 0 else -0.3), color)
				x += step
				i += 1
			y += step * 0.87
			row += 1)


## B 的花紋：遊戲裡的金幣（coin_4.png 正面那格）淡淡的、交錯排，一左一右歪一點（同 A 的蛋花紋的排法）。
## 第一次試畫成「圈＋雞腳印」的線條：縮小了像一排「下載」圖示，改用真的金幣圖。
func _coin_pattern(parent: Control, tex: Texture2D, alpha: float) -> void:
	if tex == null:
		return
	var fw := float(tex.get_width()) / 4.0
	var fh := float(tex.get_height())
	_paint(parent, func(c: Control) -> void:
		var step := 96.0
		var row := 0
		var y := 44.0
		while y < c.size.y + 30.0:
			var x := 44.0 + (step / 2.0 if row % 2 == 1 else 0.0)
			var i := 0
			while x < c.size.x + 30.0:
				var s := 50.0 / fw
				c.draw_set_transform(Vector2(x, y), 0.3 if (i + row) % 2 == 0 else -0.3, Vector2(s, s))
				c.draw_texture_rect_region(tex, Rect2(-fw / 2.0, -fh / 2.0, fw, fh), Rect2(0, 0, fw, fh), Color(1, 1, 1, alpha))
				x += step
				i += 1
			y += step * 0.87
			row += 1
		c.draw_set_transform(Vector2.ZERO))


## A 的對話框：白色圓角、左下一個小尾巴（指向大頭照），字是暖棕。
func _bubble(parent: Control, at: Vector2, text: String) -> void:
	var f := font(500)
	var size := Vector2(f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x + 64.0, 60.0)
	_paint(parent, func(c: Control) -> void:
		c.draw_colored_polygon(PackedVector2Array([at + Vector2(26, size.y - 4), at + Vector2(58, size.y - 4), at + Vector2(12, size.y + 20)]), WHITE))
	_panel(parent, Rect2(at, size), WHITE, Color.TRANSPARENT, 0, 30)
	_text(parent, text, Rect2(at, size), 30, MUTED, f, HORIZONTAL_ALIGNMENT_CENTER)


## A 底下那排機器讀的 ‹‹‹（NH 護照右下）。
func _chevrons(parent: Control, rect: Rect2, color: Color) -> void:
	_paint(parent, func(c: Control) -> void:
		var x := rect.position.x
		while x + 10.0 <= rect.end.x:
			c.draw_polyline(PackedVector2Array([Vector2(x + 9, rect.position.y), Vector2(x + 1, rect.get_center().y), Vector2(x + 9, rect.end.y)]), color, 2.5, true)
			x += 20.0)


## A 的橡皮章：雙線圓角框、左邊一顆實心的蛋（收藏頁那顆）、右邊「Lv4」，主題色油墨；歪 deg 度，油墨有點斑駁（_ink_material）。
func _stamp(parent: Control, center: Vector2, text: String, ink: Color, deg: float) -> void:
	var f := font(700)
	var size := Vector2(f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x + 108.0, 76.0)
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size = size
	holder.position = center - size / 2.0
	holder.pivot_offset = size / 2.0
	holder.rotation_degrees = deg
	holder.material = _ink_material()
	parent.add_child(holder)
	var outer := StyleBoxFlat.new()
	outer.draw_center = false
	outer.border_color = ink
	outer.set_border_width_all(4)
	outer.set_corner_radius_all(14)
	outer.anti_aliasing = true
	var inner := outer.duplicate() as StyleBoxFlat
	inner.set_border_width_all(2)
	inner.set_corner_radius_all(9)
	var p := _paint(holder, func(c: Control) -> void:
		c.draw_style_box(outer, Rect2(Vector2(2, 2), size - Vector2(4, 4)))
		c.draw_style_box(inner, Rect2(Vector2(9, 9), size - Vector2(18, 18)))
		c.draw_colored_polygon(egg_points(Vector2(40, size.y / 2.0), 38.0, -0.12), ink))
	p.use_parent_material = true
	var l := _text(holder, text, Rect2(66, 0, size.x - 76, size.y), 40, ink, f, HORIZONTAL_ALIGNMENT_CENTER)
	l.use_parent_material = true


## 橡皮章的油墨斑：128×128 的灰階圖（固定種子：每次一樣），大部分 0.92（有墨），撒一些沒沾到墨的小點。
static func _ink_material() -> ShaderMaterial:
	if _ink == null:
		var img := Image.create(128, 128, false, Image.FORMAT_L8)
		img.fill(Color(0.92, 0.92, 0.92))
		var rng := RandomNumberGenerator.new()
		rng.seed = 20261204
		for i in 320:
			var p := Vector2(rng.randf() * 128.0, rng.randf() * 128.0)
			var r := rng.randf_range(0.5, 1.9)
			var v := 0.0 if rng.randf() < 0.65 else 0.55
			for y in range(floori(p.y - r), ceili(p.y + r) + 1):
				for x in range(floori(p.x - r), ceili(p.x + r) + 1):
					if Vector2(x, y).distance_to(p) <= r:
						img.set_pixel(posmod(x, 128), posmod(y, 128), Color(v, v, v))
		var sh := Shader.new()
		sh.code = INK_SHADER
		_ink = ShaderMaterial.new()
		_ink.shader = sh
		_ink.set_shader_parameter("grain", ImageTexture.create_from_image(img))
	return _ink


## C 的貼紙：遊戲裡的一格圖，外面一圈厚白邊（剪下來的貼紙）再一圈淺灰；歪 deg 度。
func _sticker(parent: Control, tex: Texture2D, hframes: int, frame: int, center: Vector2, height: float, deg: float) -> void:
	if tex == null:
		return
	var holder := Node2D.new()
	holder.position = center
	holder.rotation_degrees = deg
	parent.add_child(holder)
	for ring in [[12.0, EDGE], [10.0, Color.WHITE], [5.0, Color.WHITE]]:
		for i in 24:
			var s := _sprite(holder, tex, hframes, frame, Vector2.from_angle(TAU * i / 24.0) * float(ring[0]), height)
			s.material = _flat_material(ring[1])
	_sprite(holder, tex, hframes, frame, Vector2.ZERO, height)


## C 的 Lv 貼紙：主題色圓角牌、白字，外面同樣一圈白邊＋淺灰。
func _lv_sticker(parent: Control, center: Vector2, text: String, col: Color, deg: float) -> void:
	var f := font(700)
	var size := Vector2(f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x + 48.0, 72.0)
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size = size
	holder.position = center - size / 2.0
	holder.pivot_offset = size / 2.0
	holder.rotation_degrees = deg
	parent.add_child(holder)
	_panel(holder, Rect2(-12, -12, size.x + 24, size.y + 24), EDGE, Color.TRANSPARENT, 0, 32)
	_panel(holder, Rect2(-10, -10, size.x + 20, size.y + 20), Color.WHITE, Color.TRANSPARENT, 0, 30)
	_panel(holder, Rect2(Vector2.ZERO, size), col, Color.TRANSPARENT, 0, 20)
	_text(holder, text, Rect2(Vector2.ZERO, size), 44, Color.WHITE, f, HORIZONTAL_ALIGNMENT_CENTER)


## 一段字（會換行）放進 rect：太高就縮小字級；垂直置中。
func _para(parent: Control, text: String, rect: Rect2, size: int, color: Color, f: Font) -> Label:
	var s := size
	while s > 16 and f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x, s).y > rect.size.y:
		s -= 2
	var l := _text(parent, text, rect, s, color, f)
	l.label_settings.font_size = s
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## 遊戲裡連吃計數器的字（同 ComboCounter._settings：ComboCounter.font()、墨色粗外框、往下的硬陰影；Juice 的 combo 那組，
## 玩家沒改設定 = 預設 B）。num = ×N 那行：照 n 的里程碑換色（×10 橘、×25 紅…，tier_colors），×1000 起白字＋跑馬燈彩虹
## （ComboCounter.RAINBOW_SHADER）；不是 num = 奶油色（「連吃」、「+N tokens」那兩行）。
func _combo_label(text: String, size: int, n: int, num: bool) -> Label:
	var p := Juice.preset(null, "combo")
	var ink: Color = p.ink
	var ls := LabelSettings.new()
	ls.font = ComboCounter.font()
	ls.font_size = size
	ls.font_color = p.cream
	ls.outline_size = roundi(size * float(p.outline))
	ls.outline_color = ink
	ls.shadow_size = ls.outline_size
	ls.shadow_color = Color(ink, float(p.shadow_alpha))
	ls.shadow_offset = Vector2(0.0, size * float(p.shadow_drop))
	var l := Label.new()
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.label_settings = ls
	l.text = text
	if num:
		var tier := ComboCounter.tier_for(n, p.get("milestones", []), int(p.get("milestone_every", 0)))
		var colors: Array = p.get("tier_colors", [])
		var rainbow_from := int(p.get("rainbow_from", -1))
		if rainbow_from >= 0 and tier >= rainbow_from:
			ls.font_color = Color.WHITE
			var m := ShaderMaterial.new()
			if _rainbow == null:
				_rainbow = Shader.new()
				_rainbow.code = ComboCounter.RAINBOW_SHADER
			m.shader = _rainbow
			m.set_shader_parameter("hz", float(p.get("rainbow_hz", 1.0)))
			m.set_shader_parameter("span", float(p.get("rainbow_span", 2.6)) * size)
			m.set_shader_parameter("sat", float(p.get("rainbow_s", 0.6)))
			l.material = m
		elif tier >= 0 and not colors.is_empty():
			var c: Variant = colors[clampi(tier, 0, colors.size() - 1)]
			ls.font_color = c if c is Color else Color(String(c))
		else:
			ls.font_color = p.num_color
	return l


## 一行「×N」（遊戲裡連吃計數器的數字）：左邊中點在 left_mid。
func _combo_n(parent: Control, n: int, left_mid: Vector2, size: int) -> void:
	var l := _combo_label("×%d" % n, size, n, true)
	parent.add_child(l)
	l.size = l.get_minimum_size()
	l.position = left_mid - Vector2(0.0, l.size.y / 2.0)


## 連吃計數器三行（「連吃」/ ×N /「+N tokens」）的行高（World px，Juice 的字級；同 ComboCounter._refresh 的疊法）。
static func _combo_rows(n: int, tokens_per: int) -> Array:
	var p := Juice.preset(null, "combo")
	return [[Lang.t("連吃"), float(p.size_label), false], ["×%d" % n, float(p.size_n), true],
		[ComboCounter.token_text(n * tokens_per, Lang.current()), float(p.size_tokens), false]]


## 那整塊歪 tilt_deg 之後的外接框（World px，縮放前）。
static func _combo_extent(n: int, tokens_per: int) -> Vector2:
	var p := Juice.preset(null, "combo")
	var f := ComboCounter.font()
	var w := 0.0
	var h := (ComboCounter.GAP_LABEL + ComboCounter.GAP_TOKENS) * float(p.size_n)
	for r in _combo_rows(n, tokens_per):
		w = maxf(w, f.get_string_size(String(r[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(r[1])).x + float(r[1]) * float(p.outline))
		h += float(r[1]) * ComboCounter.LINE_H
	var a := deg_to_rad(absf(float(p.tilt_deg)))
	return Vector2(w * cos(a) + h * sin(a), w * sin(a) + h * cos(a))


## C 照片裡飄在她上面的那塊（ComboCounter 的三行，各自置中、照它的行距疊緊、整塊歪 tilt_deg），字級 × k，中心擺在 center。
func _combo_block(parent: Control, n: int, tokens_per: int, k: float, center: Vector2) -> void:
	var p := Juice.preset(null, "combo")
	var block := Node2D.new()
	block.position = center
	block.rotation_degrees = float(p.tilt_deg)
	parent.add_child(block)
	var rows := _combo_rows(n, tokens_per)
	var sn := float(p.size_n) * k
	var heights: Array[float] = []
	var total := (ComboCounter.GAP_LABEL + ComboCounter.GAP_TOKENS) * sn
	for r in rows:
		heights.append(float(r[1]) * k * ComboCounter.LINE_H)
		total += heights[-1]
	var y := -total / 2.0
	for i in rows.size():
		var l := _combo_label(String(rows[i][0]), roundi(float(rows[i][1]) * k), n, bool(rows[i][2]))
		block.add_child(l)
		l.size = l.get_minimum_size()
		l.position = Vector2(0.0, y + heights[i] / 2.0) - l.size / 2.0
		y += heights[i] + (ComboCounter.GAP_LABEL if i == 0 else ComboCounter.GAP_TOKENS) * sn
