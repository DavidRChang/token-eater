class_name DashUI
extends RefCounted
## Dashboard / 合成視窗共用的樣式（DESIGN §08「Dashboard」，2026-09-18 依 Claude Design 稿）：米色底、墨色 2px 描邊、金黃主按鈕（底邊加厚當硬陰影）。
## 圖示用 SVG 字串即時轉成貼圖（Image.load_svg_from_string），不另外放檔。

const BG := Color("#FBF4E4")          # 視窗底
const INK := Color("#3B2A1E")         # 主文字、描邊
const MUTED := Color("#7A6553")       # 次要文字
const FAINT := Color("#B3A38C")       # 停用文字、「?」
const LINE := Color("#E6D6B8")        # 卡片／次要按鈕的框
const DASH := Color("#D6C4A4")        # 空格的框
const GOLD := Color("#F2B434")        # 主按鈕、開著的 toggle
const TRACK := Color("#EFE3CB")       # 分頁底
const EMPTY := Color("#F6EEDD")       # 空格底
const UNOWNED := Color("#F3EAD7")     # 未取得格底
const OFF_BG := Color("#EFE6D4")      # 停用的主按鈕底
const OFF_FG := Color("#8C7B68")
const GREEN := Color("#2E9E5B")       # 裝備中的勾
const RED := Color("#C8442C")         # 關閉母雞
const PAD := 16
const GAP := 12

const ICON_EGG := '<svg xmlns="http://www.w3.org/2000/svg" width="20" height="24" viewBox="0 0 20 24" fill="#FFF6DC" stroke="#3B2A1E" stroke-width="2"><path d="M10 2C5 2 2 10 2 15a8 8 0 0 0 16 0C18 10 15 2 10 2z"/></svg>'
const ICON_GRID := '<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" rx="1.5"/></svg>'
const ICON_SLIDERS := '<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2.2" stroke-linecap="round"><path d="M4 7h10M18 7h2M4 17h2M10 17h10"/><circle cx="16" cy="7" r="2"/><circle cx="8" cy="17" r="2"/></svg>'
const ICON_STAR := '<svg xmlns="http://www.w3.org/2000/svg" width="SIZE" height="SIZE" viewBox="0 0 24 24" fill="FILL" stroke="COLOR" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3l2.2 5.3L20 9l-4.3 3.9L17 19l-5-3-5 3 1.3-6.1L4 9l5.8-.7z"/></svg>'
const ICON_COIN := '<svg xmlns="http://www.w3.org/2000/svg" width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2"><circle cx="12" cy="12" r="8"/><circle cx="12" cy="12" r="4"/></svg>'
const ICON_NEST := '<svg xmlns="http://www.w3.org/2000/svg" width="22" height="20" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2" stroke-linecap="round"><path d="M3 12h18a9 7 0 0 1-18 0z"/><path d="M6 9l3 3M18 9l-3 3M12 7v5"/></svg>'
const ICON_HAT := '<svg xmlns="http://www.w3.org/2000/svg" width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3l6 15H6z"/><path d="M4 20h16"/></svg>'
const ICON_GLASSES := '<svg xmlns="http://www.w3.org/2000/svg" width="22" height="20" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2" stroke-linecap="round"><circle cx="7" cy="13" r="4"/><circle cx="17" cy="13" r="4"/><path d="M11 13h2M3 12l1-4M21 12l-1-4"/></svg>'
const ICON_BOW := '<svg xmlns="http://www.w3.org/2000/svg" width="22" height="20" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2" stroke-linejoin="round"><path d="M10 12L3 7v10zM14 12l7-5v10z"/><rect x="10" y="10" width="4" height="4" rx="1"/></svg>'
const ICON_CLOSE := '<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2.6" stroke-linecap="round"><path d="M6 6l12 12M18 6L6 18"/></svg>'
const ICON_ARROW := '<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12h14M13 6l6 6-6 6"/></svg>'
const ICON_KNOB := '<svg xmlns="http://www.w3.org/2000/svg" width="22" height="22" viewBox="0 0 22 22"><circle cx="11" cy="11" r="9" fill="#F2B434" stroke="#3B2A1E" stroke-width="2"/></svg>'
## 設定頁音效開關（2026-11-11 David：上班時要能關掉音效；原本的勾選框看不出是開關）：開 = 喇叭＋聲波，關 = 喇叭＋叉
const ICON_SOUND_ON := '<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 9h4l5-4v14l-5-4H3z" fill="COLOR"/><path d="M15.5 8.5a5 5 0 0 1 0 7M18.5 5.5a9 9 0 0 1 0 13"/></svg>'
const ICON_SOUND_OFF := '<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 9h4l5-4v14l-5-4H3z" fill="COLOR"/><path d="M15.5 9l6 6M21.5 9l-6 6"/></svg>'
const ICON_CHECK :='<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12l5 5 9-10"/></svg>'
## 設定頁（2026-11-21 David 選 C：標題列快捷鈕＋一張清單卡）：關閉母雞、回到右下角、各排左邊的小圖示
const ICON_POWER := '<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2.5" stroke-linecap="round"><path d="M12 3.5v8"/><path d="M6.6 7a7.5 7.5 0 1 0 10.8 0"/></svg>'
const ICON_CORNER := '<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"><path d="M20 12.5V20h-7.5"/><path d="M19.5 19.5L6 6"/></svg>'
const ICON_RESIZE := '<svg xmlns="http://www.w3.org/2000/svg" width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"><path d="M14 4h6v6M10 20H4v-6M20 4l-6.5 6.5M4 20l6.5-6.5"/></svg>'
const ICON_GLOBE := '<svg xmlns="http://www.w3.org/2000/svg" width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="8.5"/><path d="M3.5 12h17M12 3.5c2.5 2.6 3.5 5.5 3.5 8.5s-1 5.9-3.5 8.5c-2.5-2.6-3.5-5.5-3.5-8.5s1-5.9 3.5-8.5z"/></svg>'
const ICON_BARS := '<svg xmlns="http://www.w3.org/2000/svg" width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2.2" stroke-linejoin="round"><rect x="3.5" y="5.5" width="17" height="5" rx="2"/><rect x="3.5" y="13.5" width="11" height="5" rx="2"/></svg>'
const ICON_TERMINAL := '<svg xmlns="http://www.w3.org/2000/svg" width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4.5" width="18" height="15" rx="2.5"/><path d="M7 10l3 2.5L7 15M12.5 15H17"/></svg>'   # Codex 母雞（第二隻雞）：終端機
const ICON_LOOP := '<svg xmlns="http://www.w3.org/2000/svg" width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"><path d="M19.5 12a7.5 7.5 0 1 1-2.2-5.3"/><path d="M19.5 4.5V9H15"/></svg>'
const ICON_BOOT := '<svg xmlns="http://www.w3.org/2000/svg" width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="12" rx="2"/><path d="M8 20h8M12 16v4"/><path d="M10.5 7.8l3.6 2.2-3.6 2.2z" fill="COLOR"/></svg>'   # 開機時自動打開：螢幕＋播放
const ICON_TICKET := '<svg xmlns="http://www.w3.org/2000/svg" width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"><path d="M3 7.5A1.5 1.5 0 0 1 4.5 6h15A1.5 1.5 0 0 1 21 7.5v2a2.5 2.5 0 0 0 0 5v2a1.5 1.5 0 0 1-1.5 1.5h-15A1.5 1.5 0 0 1 3 16.5v-2a2.5 2.5 0 0 0 0-5z"/><path d="M15 6.5v1.5M15 11.2v1.6M15 16v1.5"/></svg>'   # 免費重置券：兩側缺口的票＋撕線
const ICON_BELL := '<svg xmlns="http://www.w3.org/2000/svg" width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"><path d="M6 16.5V11a6 6 0 0 1 12 0v5.5l1.5 1.5h-15z"/><path d="M10 20.5a2 2 0 0 0 4 0"/></svg>'   # Claude 做完、問你時叫一聲：鈴
const ICON_PAW := '<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 24 24" fill="COLOR" stroke="none"><ellipse cx="5.2" cy="10.4" rx="2.3" ry="2.9"/><ellipse cx="9.4" cy="5.6" rx="2.3" ry="2.9"/><ellipse cx="14.6" cy="5.6" rx="2.3" ry="2.9"/><ellipse cx="18.8" cy="10.4" rx="2.3" ry="2.9"/><path d="M12 11.2c-3.3 0-6.2 3.7-6.2 6.4 0 1.9 1.4 2.9 3.1 2.9 1.3 0 2.1-.6 3.1-.6s1.8.6 3.1.6c1.7 0 3.1-1 3.1-2.9 0-2.7-2.9-6.4-6.2-6.4z"/></svg>'   # 寵物頁（2026-12-07）
const ICON_LOCK := '<svg xmlns="http://www.w3.org/2000/svg" width="11" height="11" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"><rect x="4.5" y="10.5" width="15" height="10.5" rx="2.2"/><path d="M8 10.5V7.5a4 4 0 0 1 8 0v3"/></svg>'   # 還沒解鎖的寵物
const ICON_HIDE :='<svg xmlns="http://www.w3.org/2000/svg" width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"><path d="M3 12s3.3-6 9-6 9 6 9 6-3.3 6-9 6-9-6-9-6z"/><circle cx="12" cy="12" r="2.6"/><path d="M4.5 19.5l15-15"/></svg>'   # 會議模式：劃掉的眼睛

## 稀有度框（2026-10-18 David：每個稀有度的框都加粗；傳說、神話要更 juicy）：收藏格、合成格共用。
const RARITY_BORDER := {"common": 4, "rare": 4, "legendary": 5, "mythic": 5}
## 傳說、神話的框上效果（RARITY_FX_SHADER 畫在格子內容上面）：內側光暈一明一暗、每幾秒一道斜斜的反光；
## 傳說的框上有一道白光繞著跑，神話的框整圈金色在流動（淡金、橘金輪流，不帶綠：2026-10-18 試過彩虹，綠的那段像別的稀有度）、
## 四個角輪流閃小星星。ring = 0：框不畫（裝備中、試穿中的框是別的顏色）。
const RARITY_FX_SHADER := """
shader_type canvas_item;
uniform vec2 size = vec2(80.0, 76.0);
uniform float radius = 12.0;
uniform float border = 5.0;
uniform vec4 base_color : source_color = vec4(0.75, 0.38, 1.0, 1.0);
uniform float mythic = 0.0;
uniform float ring = 1.0;
uniform float phase = 0.0;

float sd_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

float sparkle(vec2 p, float r) {
	vec2 a = abs(p) / max(r, 0.001);
	return clamp(max(1.0 - a.x * 4.0 - a.y, 1.0 - a.y * 4.0 - a.x), 0.0, 1.0);
}

vec4 over(vec4 dst, vec4 src) {
	float a = src.a + dst.a * (1.0 - src.a);
	vec3 c = (src.rgb * src.a + dst.rgb * dst.a * (1.0 - src.a)) / max(a, 0.0001);
	return vec4(c, a);
}

vec4 twinkle(vec4 col, vec2 px, vec2 at, float t, float offset) {
	float life = fract(t * 0.5 + offset);
	float k = sin(life * 3.14159);
	k *= k;
	return over(col, vec4(1.0, 0.98, 0.85, sparkle(px - at * size, 8.0 * k) * k));
}

void fragment() {
	vec2 px = UV * size;
	vec2 c = size * 0.5;
	float d = sd_box(px - c, c, radius);
	float inside = 1.0 - smoothstep(-0.5, 0.5, d);
	float t = TIME + phase;
	float ang = fract(atan(px.y - c.y, px.x - c.x) / 6.2831853 + 0.5);
	float band = smoothstep(-border - 0.75, -border + 0.25, d) * inside * ring;
	vec4 col = vec4(base_color.rgb, 0.0);
	float pulse = 0.5 + 0.5 * sin(t * mix(2.4, 3.6, mythic));
	float glow = exp(min(d, 0.0) / mix(7.0, 9.0, mythic)) * inside * mix(0.22, 0.3, mythic) * (0.55 + 0.45 * pulse);
	col = over(col, vec4(base_color.rgb, glow));
	if (mythic > 0.5) {
		float a = fract(ang - t * 0.22);
		vec3 gold = mix(base_color.rgb, vec3(1.0, 0.97, 0.82), 0.5 + 0.5 * sin(6.2831853 * a * 2.0 - t * 2.0));
		vec3 warm = mix(gold, vec3(1.0, 0.55, 0.35), 0.25 * (0.5 + 0.5 * sin(6.2831853 * a * 3.0 + 1.3)));
		col = over(col, vec4(warm, band));
	} else {
		float a = fract(ang - t * 0.35);
		col = over(col, vec4(mix(base_color.rgb, vec3(1.0), 0.85), band * pow(a, 10.0)));
	}
	float s = fract(t / mix(3.2, 2.4, mythic)) * 2.6 - 0.8;
	float diag = (px.x / size.x) * 0.75 + (px.y / size.y) * 0.45;
	col = over(col, vec4(1.0, 1.0, 1.0, (1.0 - smoothstep(0.0, 0.07, abs(diag - s))) * inside * 0.32));
	if (mythic > 0.5) {
		col = twinkle(col, px, vec2(0.16, 0.17), t, 0.0);
		col = twinkle(col, px, vec2(0.85, 0.2), t, 0.25);
		col = twinkle(col, px, vec2(0.82, 0.84), t, 0.5);
		col = twinkle(col, px, vec2(0.19, 0.8), t, 0.75);
	}
	COLOR = col;
}
"""

## 還沒解鎖的寵物（寵物頁，2026-12-07）：照縮圖的 alpha 塗成一整塊深色剪影，不用另外畫圖。
const SILHOUETTE_SHADER := """
shader_type canvas_item;
uniform vec4 fill : source_color = vec4(0.235, 0.227, 0.267, 1.0);
void fragment() {
	COLOR = vec4(fill.rgb, texture(TEXTURE, UV).a * fill.a);
}
"""

## 各介面語言先找的系統字型（2026-11-27 加日文、韓文）：英文、中文照舊繁中優先；日文先找日文字型（漢字字形跟繁中不一樣），
## 韓文先找韓文字型；後面都接繁中那串，再缺字就是 SystemFont 自己的系統 fallback。Windows 內建游ゴシック UI、Malgun Gothic，Mac 內建 Hiragino、Apple SD Gothic Neo。
const FONTS_TC := ["Noto Sans TC", "Microsoft JhengHei UI", "Microsoft JhengHei", "PingFang TC", "Noto Sans CJK TC"]
const FONTS_JA := ["Noto Sans JP", "Yu Gothic UI", "Meiryo UI", "Meiryo", "Hiragino Sans", "Hiragino Kaku Gothic ProN", "Noto Sans CJK JP"]
const FONTS_KO := ["Noto Sans KR", "Malgun Gothic", "Apple SD Gothic Neo", "Noto Sans CJK KR"]

static var _fonts := {}
static var _font_lang := ""
static var _icons := {}
static var _no_focus := StyleBoxEmpty.new()
static var _rarity_shader: Shader
static var _silhouette_shader: Shader
static var _portraits := {}   # 骨架資料夾 + 等級 -> 那一級身體＋頭拼起來的縮圖（rig_portrait）


## 系統字型（照介面語言挑，見 FONTS_*），依字重快取；找不到就退回 Godot 內建字型的系統 fallback。
static func font(weight := 400) -> Font:
	if not _fonts.has(weight):
		var f := SystemFont.new()
		f.font_names = _font_names(_font_lang)
		f.font_weight = weight
		_fonts[weight] = f
	return _fonts[weight]


## Lang.apply 換語言時叫：已經做好的字型直接換字型名單（用到它的 Label／Button 會自己重畫），之後新做的也照這個語言。
static func use_fonts_for(lang: String) -> void:
	if lang == _font_lang:
		return
	_font_lang = lang
	var names := _font_names(lang)
	for w in _fonts:
		(_fonts[w] as SystemFont).font_names = names


static func _font_names(lang: String) -> PackedStringArray:
	var first: Array = FONTS_JA if lang == "ja" else (FONTS_KO if lang == "ko" else [])
	return PackedStringArray(first + FONTS_TC + ["sans-serif"])


## SVG 字串 → 貼圖。COLOR / FILL / SIZE 佔位字換掉後快取。
## DPITexture（2026-11-21）：大小照 SVG 寫的（16 px 就是 16），視窗放大（UiScale：Windows 150%／200%）時自己用放大後的解析度重畫，
## 不會像先轉成 16 px 的圖再拉大那樣糊掉。
static func icon(svg: String, color := INK, fill := "none", size := 16) -> Texture2D:
	var src := svg.replace("COLOR", "#" + color.to_html(false)).replace("FILL", fill).replace("SIZE", str(size))
	if not _icons.has(src):
		var tex := DPITexture.create_from_string(src)
		if tex == null or tex.get_width() <= 0:
			return null
		_icons[src] = tex
	return _icons[src]


static func icon_rect(tex: Texture2D) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## 圓角色塊；shadow > 0 時底邊加厚成硬陰影（設計稿的 box-shadow: 0 Npx 0 ink）。
static func style(fill: Color, border: Color, radius: int, border_w := 2, shadow := 0) -> StyleBoxFlat:
	var sb := PrizeArt.make_style(fill, border, radius, border_w)
	sb.border_width_bottom = border_w + shadow
	sb.anti_aliasing = true
	return sb


static func padded(sb: StyleBoxFlat, h: float, v: float) -> StyleBoxFlat:
	sb.content_margin_left = h
	sb.content_margin_right = h
	sb.content_margin_top = v
	sb.content_margin_bottom = v
	return sb


static func label(text: String, size: int, color := INK, weight := 400) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 單行標籤放不下就先把字縮小（一次 1 px，最小 min_size），還放不下才交給 clip_label 截斷加「…」。
## 英文物品名比中文長（Propeller Cap、Galaxy Brain），收藏格寬度固定；標籤每次改大小都重算。
static func shrink_to_fit(l: Label, size: int, min_size := 8) -> void:
	l.resized.connect(func() -> void:
		var w := l.size.x
		if w <= 0.0:
			return
		var f := l.get_theme_font("font")
		var s := size
		while s > min_size and f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > w:
			s -= 1
		if l.get_theme_font_size("font_size") != s:
			l.add_theme_font_size_override("font_size", s))


## 名稱用的單行標籤：放不下就截斷加「…」。
static func clip_label(text: String, size: int, color := INK, weight := 400) -> Label:
	var l := label(text, size, color, weight)
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return l


## 扁平按鈕：四態同一個樣式（hover / pressed 只微調底色），文字色固定；disabled 用自己的樣式。
static func button(text: String, size: int, weight: int, sb: StyleBoxFlat, fg := INK) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", font(weight))
	b.add_theme_font_size_override("font_size", size)
	restyle(b, sb, fg)
	b.pressed.connect(func() -> void: Sfx.play("click"))   # 面板上每顆按鈕輕輕「喀」一聲
	return b


static func restyle(b: Button, sb: StyleBoxFlat, fg := INK) -> void:
	var hover := sb.duplicate() as StyleBoxFlat
	hover.bg_color = sb.bg_color.darkened(0.04) if sb.bg_color.a > 0.0 else Color(0, 0, 0, 0.04)
	var pressed := sb.duplicate() as StyleBoxFlat
	pressed.bg_color = sb.bg_color.darkened(0.1) if sb.bg_color.a > 0.0 else Color(0, 0, 0, 0.08)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", sb)
	b.add_theme_stylebox_override("focus", _no_focus)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, fg)


## 主按鈕（金黃 + 硬陰影）與它停用時的灰版。
static func primary_style(enabled: bool, radius: int, shadow: int) -> StyleBoxFlat:
	if enabled:
		return style(GOLD, INK, radius, 2, shadow)
	return style(OFF_BG, DASH, radius, 2, 0)


## 主按鈕切換可按／停用（狀態沒變就不重做樣式）。
static func set_primary(b: Button, enabled: bool, radius: int, shadow: int) -> void:
	if b.disabled == enabled:
		b.disabled = not enabled
		restyle(b, primary_style(enabled, radius, shadow), INK if enabled else OFF_FG)


## 把「圖示 + 文字」置中塞進按鈕（Button 自己的 icon 會貼左邊，不會跟文字一起置中）。
static func button_content(b: Button, tex: Texture2D, text: String, size: int, weight: int, fg := INK) -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tex:
		row.add_child(icon_rect(tex))
	if text != "":
		row.add_child(label(text, size, fg, weight))
	center.add_child(row)
	b.add_child(center)


## 物品色塊（圓角、淡描邊），可疊一個類型圖示。
static func swatch(color: Color, side: float, radius: int, tex: Texture2D = null) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(side, side)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", style(color, Color(0, 0, 0, 0.15), radius, 1))
	if tex:
		var t := icon_rect(tex)
		t.modulate.a = 0.55   # 類型圖示半透明疊在色塊上
		p.add_child(t)
	return p


## 物品格的稀有度框：白底、稀有度色、RARITY_BORDER 那麼粗。
static func rarity_style(color: Color, rarity: String, radius: int) -> StyleBoxFlat:
	return style(Color.WHITE, color, radius, int(RARITY_BORDER.get(rarity, 4)))


## 傳說、神話的框上效果（見 RARITY_FX_SHADER）：蓋滿父節點、不擋滑鼠，加在格子內容之後、角落小標籤之前。其他稀有度回 null。
## ring = false：只要光暈、反光、星星，不畫框（框是裝備中、試穿中的顏色）。phase：每格錯開，不要全部同時閃。
static func rarity_fx(rarity: String, color: Color, radius: int, ring := true, phase := 0.0) -> Control:
	if rarity != "legendary" and rarity != "mythic":
		return null
	if _rarity_shader == null:
		_rarity_shader = Shader.new()
		_rarity_shader.code = RARITY_FX_SHADER
	var m := ShaderMaterial.new()
	m.shader = _rarity_shader
	m.set_shader_parameter("radius", float(radius))
	m.set_shader_parameter("border", float(RARITY_BORDER[rarity]))
	m.set_shader_parameter("base_color", color)
	m.set_shader_parameter("mythic", 1.0 if rarity == "mythic" else 0.0)
	m.set_shader_parameter("ring", 1.0 if ring else 0.0)
	m.set_shader_parameter("phase", phase)
	var fx := ColorRect.new()
	fx.material = m
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx.resized.connect(func() -> void: m.set_shader_parameter("size", fx.size))
	return fx


## 物品畫好的圖（prizes.json item.image 在 acc_dir 找得到的話）；沒有回 ""（程式畫的 placeholder，收藏頁不列）。
## 有 item.icon（收藏格專用的小圖，2026-11-17：雷射眼的眼盤、皮夾克的後片單獨放看不出是什麼）就先用它；
## icon 只換格子裡的圖，「有沒有畫好的圖」照舊看 image（image 沒有的物品照樣不列）。
static func item_image(item: Dictionary, acc_dir: String) -> String:
	var file := String(item.get("image", ""))
	if file == "" or not ResourceLoader.exists(acc_dir + file):
		return ""
	var icon := String(item.get("icon", ""))
	if icon != "" and ResourceLoader.exists(acc_dir + icon):
		return acc_dir + icon
	return acc_dir + file


## 物品圖：等比縮進 h px 高、置中（收藏格、合成格同一個樣子）。
static func item_pic(path: String, h: float) -> TextureRect:
	return tex_pic(load(path) if path != "" else null, h)


## 同 item_pic，直接給貼圖（寵物頁的預設母雞：rig_portrait 拼出來的）。
static func tex_pic(tex: Texture2D, h: float) -> TextureRect:
	var pic := TextureRect.new()
	pic.texture = tex
	pic.custom_minimum_size = Vector2(0, h)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pic


## 圖的深色剪影（寵物頁還沒解鎖的那幾隻）：item_pic 一樣的排法，顏色照 SILHOUETTE_SHADER 換成 fill、只留輪廓。
static func silhouette_pic(path: String, h: float, fill: Color) -> TextureRect:
	var pic := item_pic(path, h)
	if _silhouette_shader == null:
		_silhouette_shader = Shader.new()
		_silhouette_shader.code = SILHOUETTE_SHADER
	var m := ShaderMaterial.new()
	m.shader = _silhouette_shader
	m.set_shader_parameter("fill", fill)
	pic.material = m
	return pic


## 切件骨架某一級的縮圖：rig/body_<n>.png 疊上 rig/head_<n>.png、裁到有畫的地方（跟角色包的 char_*.png 同一個拼法：
## sticker_rig.py／fan_pack.py 的 --portrait）。寵物頁的「預設母雞」用，不另外放圖。缺圖回 null。
static func rig_portrait(dir: String, level := 1) -> Texture2D:
	var key := "%s|%d" % [dir, level]
	if _portraits.has(key):
		return _portraits[key]
	var out: Image = null
	for part in ["body", "head"]:
		var p := dir.path_join("rig/%s_%d.png" % [part, level])
		if not ResourceLoader.exists(p):
			return null
		var img := (load(p) as Texture2D).get_image()
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		if out == null:
			out = img
		else:
			out.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i.ZERO)
	var used := out.get_used_rect()
	var tex := ImageTexture.create_from_image(out.get_region(used) if used.has_area() else out)
	_portraits[key] = tex
	return tex


## TextureRect（STRETCH_KEEP_ASPECT_CENTERED）裡圖實際畫在哪（螢幕 px）：合成的材料從這裡起飛，跟格子裡的圖疊得剛剛好。
## 視窗整窗放大（content_scale_factor，UiScale）時，格子裡的座標要乘上倍率才是螢幕 px。
static func pic_screen_rect(pic: TextureRect) -> Rect2:
	var win := pic.get_window()
	var r := pic.get_global_rect()
	if win != null:
		r = win.get_final_transform() * r   # 視窗放大（最大化）時畫面是等比放大的：換回真的像素
		r.position += Vector2(win.position)
	var tex := pic.texture
	if tex == null or tex.get_width() <= 0 or tex.get_height() <= 0:
		return r
	var k := minf(r.size.x / tex.get_width(), r.size.y / tex.get_height())
	var s := Vector2(tex.get_width(), tex.get_height()) * k
	return Rect2(r.position + (r.size - s) / 2.0, s)


## 物品類型的小圖示（疊在色塊上）。
static func type_icon(type: String) -> Texture2D:
	match type:
		"eat_anim":
			return icon(ICON_COIN)
		"nest_deco":
			return icon(ICON_NEST)
		"skin":
			return icon(ICON_STAR, INK, "none", 20)
		"hat":
			return icon(ICON_HAT)
		"face":
			return icon(ICON_GLASSES)
		"neck":
			return icon(ICON_BOW)
	return null


## 視窗共用骨架：固定大小、不透明、置頂（主視窗是置頂的，不置頂會被雞蓋住）、先藏著；米色底 + 16 px 邊距 + 直向排列。回傳內容欄。
## 最大化（2026-11-21 David：字要跟著變大）：整個畫面等比放大（content_scale，canvas_items 字不糊），
## 多出來的寬度兩邊補米色、內容欄置中維持 size.x 寬；比例更高的話內容往下長。
static func window_root(win: Window, title: String, size: Vector2i) -> VBoxContainer:
	win.title = title
	win.size = size
	win.min_size = size
	win.unresizable = true
	win.transparent = false
	win.always_on_top = true
	win.transient = false
	win.exclusive = false
	win.visible = false
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	win.content_scale_size = size
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	win.add_child(bg)
	var margin := MarginContainer.new()
	margin.anchor_left = 0.5
	margin.anchor_right = 0.5
	margin.anchor_top = 0.0
	margin.anchor_bottom = 1.0
	margin.offset_left = -size.x / 2.0
	margin.offset_right = size.x / 2.0
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, PAD)
	win.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", GAP)
	margin.add_child(col)
	return col


## 標題列左邊那顆金黃方塊圖示。
static func badge(side: float, radius: int, tex: Texture2D) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(side, side)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_theme_stylebox_override("panel", style(GOLD, INK, radius, 2))
	p.add_child(icon_rect(tex))
	return p


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()
