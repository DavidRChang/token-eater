class_name Lang
extends RefCounted
## 介面語言（2026-11-08，Steam 商店頁寫了英文介面；2026-11-27 加日文、韓文）。
## 中文字串本身就是翻譯鍵：程式照舊寫中文，各語言對照放 res://i18n/<語言>.json（{"中文": "譯文"}，"//" 開頭的鍵是註解）：
## en.json 英文、ja.json 日文、ko.json 韓文；中文是原文，不用檔。再加語言：放一個 <語言>.json，加進 FILES、CHOICES、LOCALES，
## 設定頁那排（Dashboard._language_row）補一顆用自己語言寫的按鈕。
## Label／Button／視窗標題會自動翻（Godot 的 auto_translate，鍵要整句一模一樣）；
## 有 % 格式的句子、物品名、稀有度名要自己 Lang.t()（先翻格式字串再 %）。
## 語言選擇存 window.json 的 "language"：auto / en / zh / ja / ko；auto = 系統語言是中文、日文、韓文就用那個，其他都英文；
## 命令列 --lang=en|zh|ja|ko 只管這次。

const I18N_DIR := "res://i18n/"
const FILES := ["en", "ja", "ko"]                    # 有翻譯檔的語言（res://i18n/<語言>.json）
const CHOICES := ["auto", "en", "zh", "ja", "ko"]    # 設定頁那排的順序
const LOCALES := {"en": "en", "zh": "zh_TW", "ja": "ja", "ko": "ko"}   # 給 TranslationServer 的 locale（zh_TW = 專案 fallback，沒有翻譯檔 = 原文）
const WJ := "\u2060"   # WORD JOINER：看不見、寬度 0、這裡不能換行（韓文用，見 keep_words）

static var _loaded := false


## auto → 看系統語言；回傳實際用的 "en" / "zh" / "ja" / "ko"。
static func resolve(choice: String) -> String:
	if LOCALES.has(choice):
		return choice
	var sys := OS.get_locale_language()
	return sys if sys in ["zh", "ja", "ko"] else "en"


## 切語言（開機時與設定頁切換時叫）；已經在畫面上的 Label／Button 會自己換，格式化過的字要呼叫端重畫。
## 介面的系統字型（DashUI.font）也換成那個語言的字型（日文的漢字不用繁中字形，韓文用韓文字型）。
static func apply(choice: String) -> String:
	if not _loaded:
		_load()
	var lang := resolve(choice)
	TranslationServer.set_locale(LOCALES[lang])
	DashUI.use_fonts_for(lang)
	return lang


## 目前的介面語言 "en" / "zh" / "ja" / "ko"（還沒 apply 過 = 專案 fallback zh_TW = "zh"）。
static func current() -> String:
	var loc := TranslationServer.get_locale()
	for lang in FILES:
		if loc.begins_with(lang):
			return lang
	return "zh"


## 翻一句（靜態函式、RefCounted 裡也能用；沒有對照就原樣回傳）。
static func t(s: String) -> String:
	return String(TranslationServer.translate(s))


## The plain hen's name as a pet ("Hen"; StarterPicker, Pets tab. 2026-12-13 David: was "Default Hen" / 預設母雞).
## Chinese: 母雞. That string used to be the key of the settings row too ("Hens"; open-source edition v0.3.1: that row is
## 「Agent 數量」 / "Number of agents"), so the other languages use the old key.
static func hen_name() -> String:
	return "母雞" if current() == "zh" else t("預設母雞")


static func _load() -> void:
	_loaded = true
	for lang in FILES:
		var path: String = I18N_DIR + lang + ".json"
		var parsed = PyCompat.read_json(path) if FileAccess.file_exists(path) else null
		if not parsed is Dictionary:
			push_warning("讀不到 %s，這個語言只會顯示中文" % path)
			continue
		var tr := Translation.new()
		tr.locale = LOCALES[lang]
		for k in parsed:
			if not String(k).begins_with("//"):
				var v := String(parsed[k])
				tr.add_message(String(k), keep_words(v) if lang == "ko" else v)
		TranslationServer.add_translation(tr)


## 韓文只在空白換行（어절 단위，不從「나비넥타이」中間斷成「나비넥／타이」）：Godot 的換行（ICU）把韓文當成中文，字跟字之間都能斷，
## 所以載入 ko.json 時在韓文字跟它前後的非空白字（另一個韓文字、Claude가 的 e、%d개 的 d、標點）之間插 WJ。
## 中文、日文本來就是字跟字之間斷（日文的「ー」「ゃ」等 ICU 會避開行首），不用。字串比對要先 .replace(Lang.WJ, "")。
static func keep_words(s: String) -> String:
	var out := ""
	for i in s.length():
		if i > 0 and _joins(s[i - 1], s[i]):
			out += WJ
		out += s[i]
	return out


static func _joins(a: String, b: String) -> bool:
	if a.strip_edges() == "" or b.strip_edges() == "":
		return false
	return _hangul(a) or _hangul(b)


static func _hangul(c: String) -> bool:
	var u := c.unicode_at(0)
	return (u >= 0xAC00 and u <= 0xD7A3) or (u >= 0x1100 and u <= 0x11FF) or (u >= 0x3130 and u <= 0x318F)
