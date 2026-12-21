class_name PrizeArt
extends RefCounted
## 獎品 placeholder 視覺（M2）：程式畫的圓角色塊 + 稀有度色框 + 文字。美術出圖後換成 sprite，介面不變。

const OUTLINE_COLOR := Color(0.17, 0.11, 0.09)


static func make_swatch(fill: Color, border: Color, size: Vector2, radius := 6, border_w := 2) -> Panel:
	var p := Panel.new()
	p.custom_minimum_size = size
	p.size = size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", make_style(fill, border, radius, border_w))
	return p


static func make_style(fill: Color, border: Color, radius := 6, border_w := 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	return sb


static func make_settings(size: int, color: Color, outline := 4) -> LabelSettings:
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = color
	ls.outline_color = OUTLINE_COLOR
	ls.outline_size = outline
	return ls


static func make_label(text: String, size: int, color: Color, outline := 4) -> Label:
	var l := Label.new()
	l.text = text
	l.label_settings = make_settings(size, color, outline)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 卡片底色：物品色調暗，讓上面的色塊與白字看得清。
static func item_color_dim(item: Dictionary) -> Color:
	return PrizeTable.item_color(item).darkened(0.65)


## 配件 placeholder 貼圖（美術還沒畫時用）：程式畫的剪影，跟正式圖同一套規格——64 格制、k = 每格幾 px（rig 是 4），
## 帽 = 底邊中心對帽點（派對帽：圓錐 + 頂端毛球 + 底邊一圈帶）、臉 = 中心對眼睛（一副眼鏡：雞是側面，圖中心要落在
## 「戴在眼睛上的那片鏡片」中央，另一片在後腦方向）、背 = 中心對背點（一個蝴蝶結色塊）。
## 尺寸（格）：帽 14×19、臉 28×7、背 12×10；正式圖照這個比例畫（雞面向右）、掛上去大小就對（ART_PROMPTS #24）。
static func make_accessory_texture(slot: String, fill: Color, k: float) -> ImageTexture:
	var outline := OUTLINE_COLOR
	var img: Image
	match slot:
		"hat":
			img = Image.create(int(14 * k), int(19 * k), false, Image.FORMAT_RGBA8)
			_poly(img, [Vector2(7 * k, 2.5 * k), Vector2(14 * k, 18.5 * k), Vector2(0, 18.5 * k)], fill, outline, k)   # 圓錐
			_poly(img, [Vector2(7 * k, 5 * k), Vector2(10.5 * k, 13 * k), Vector2(5 * k, 13 * k)], fill.lightened(0.45), Color.TRANSPARENT, 0.0)   # 亮面
			_rrect(img, Rect2(0.6 * k, 16 * k, 12.8 * k, 3 * k), 1.0 * k, fill.lightened(0.6), outline, k)   # 底邊一圈帶
			_rrect(img, Rect2(4.8 * k, 0, 4.4 * k, 4.4 * k), 2.2 * k, Color(0.98, 0.96, 0.9), outline, k)     # 毛球
		"face":
			img = Image.create(int(28 * k), int(7 * k), false, Image.FORMAT_RGBA8)
			_rrect(img, Rect2(7 * k, 2.5 * k, 4 * k, 1.6 * k), 0.0, outline, Color.TRANSPARENT, 0.0)   # 鼻樑
			_rrect(img, Rect2(0, 0, 8 * k, 7 * k), 3.2 * k, fill, outline, k)                 # 後腦那片
			_rrect(img, Rect2(10 * k, 0, 8 * k, 7 * k), 3.2 * k, fill, outline, k)            # 眼睛那片：中心 x=14 = 圖中心
		_:
			img = Image.create(int(12 * k), int(10 * k), false, Image.FORMAT_RGBA8)
			_rrect(img, Rect2(0, 0, 5.5 * k, 10 * k), 2.5 * k, fill, outline, k)              # 蝴蝶結左翼
			_rrect(img, Rect2(6.5 * k, 0, 5.5 * k, 10 * k), 2.5 * k, fill, outline, k)        # 右翼
			_rrect(img, Rect2(4 * k, 3 * k, 4 * k, 4 * k), 1.5 * k, fill.darkened(0.35), outline, k)   # 結
	return ImageTexture.create_from_image(img)


## 在 img 上畫實心圓角矩形：內部 fill、外圈 border_w px 用 border（border 透明 = 不畫框）。已有的像素蓋掉。
static func _rrect(img: Image, r: Rect2, radius: float, fill: Color, border: Color, border_w: float) -> void:
	var x0 := maxi(int(floor(r.position.x)), 0)
	var y0 := maxi(int(floor(r.position.y)), 0)
	var x1 := mini(int(ceil(r.end.x)), img.get_width())
	var y1 := mini(int(ceil(r.end.y)), img.get_height())
	for y in range(y0, y1):
		for x in range(x0, x1):
			var d := _rrect_dist(Vector2(x + 0.5, y + 0.5), r, radius)
			if d > 0.0:
				continue
			if border.a > 0.0 and d > -border_w:
				img.set_pixel(x, y, border)
			else:
				img.set_pixel(x, y, fill)


## 在 img 上畫實心凸多邊形（頂點順時針或逆時針皆可）：內部 fill、外圈 border_w px 用 border。
static func _poly(img: Image, pts: Array, fill: Color, border: Color, border_w: float) -> void:
	var x0 := img.get_width()
	var y0 := img.get_height()
	var x1 := 0
	var y1 := 0
	for p in pts:
		x0 = mini(x0, int(floor(p.x)))
		y0 = mini(y0, int(floor(p.y)))
		x1 = maxi(x1, int(ceil(p.x)))
		y1 = maxi(y1, int(ceil(p.y)))
	x0 = maxi(x0, 0)
	y0 = maxi(y0, 0)
	x1 = mini(x1, img.get_width())
	y1 = mini(y1, img.get_height())
	# 凸多邊形的有號距離 = 各邊半平面距離的最大值；邊的方向依整體繞向決定
	var n := pts.size()
	var area := 0.0
	for i in n:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % n]
		area += a.x * b.y - b.x * a.y
	var sgn := -1.0 if area > 0.0 else 1.0   # area > 0：內部在每條邊的左側（叉積為正）→ 取負才是「內部為負」
	for y in range(y0, y1):
		for x in range(x0, x1):
			var p := Vector2(x + 0.5, y + 0.5)
			var d := -INF
			for i in n:
				var a: Vector2 = pts[i]
				var b: Vector2 = pts[(i + 1) % n]
				var e := b - a
				d = maxf(d, sgn * (e.x * (p.y - a.y) - e.y * (p.x - a.x)) / e.length())
			if d > 0.0:
				continue
			if border.a > 0.0 and d > -border_w:
				img.set_pixel(x, y, border)
			else:
				img.set_pixel(x, y, fill)


## 點到圓角矩形邊界的有號距離（內部為負）。
static func _rrect_dist(p: Vector2, r: Rect2, radius: float) -> float:
	var half := r.size / 2.0
	var q := (p - r.position - half).abs() - half + Vector2(radius, radius)
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - radius
