class_name FxShape
extends Node2D
## JuiceFx 畫出來的特效（juice pass 1b 的大演出）：光環、光芒、衝擊波、匯聚、代幣、爆開、緞帶、頭暈星、灰圈、光柱、閃光、驚訝線，
## 2026-10-17 變身的另外三種：煙霧（cloud）、魔法陣＋光柱（magic_circle、pillar）、布幕＋聚光燈（curtain、spotlight）；
## 2026-10-18 合成傳說以上的閃電（lightning）；2026-10-19 合成的元氣彈（gather 光球、core 肚子裡的光）、神話的天雷（strike）。
## 一個節點一個效果：每格 t 往前、queue_redraw，壽命到了自己 queue_free。座標都是 World px（JuiceFx 掛在 World 底下），
## 跟著縮放，不用乘倍率。碰到視窗邊緣之前自己淡掉（JuiceFx.edge_dist）：透明視窗上被邊緣切一刀會很醜。
## src（可省）：每格回傳中心點的 Callable（跟著雞走）。

var kind := ""
var p := {}            # 參數（JuiceFx 建的時候塞）
var t := 0.0
var life := 1.0
var src: Callable
var tex: Texture2D     # 星星類用的貼圖
var fade_from := -1.0  # stop()：從這一刻起在 fade_sec 內淡掉
var fade_sec := 0.25
const CLOUD_FILL := Color(1.0, 0.973, 0.925)    # 煙霧：奶油白
const CLOUD_SHADE := Color(0.84, 0.8, 0.76)
const CLOUD_LINE := Color(0.17, 0.11, 0.09)      # 同 PrizeArt.OUTLINE_COLOR
const VELVET := Color("#B3233A")                 # 布幕：絨布紅（亮面）
const VELVET_DARK := Color("#6E1022")
const TRIM := Color("#F0BE3C")                   # 布幕：金邊、綁帶

var _idx := PackedInt32Array()
var _pts := PackedVector2Array()
var _cols := PackedColorArray()
var _cloud: Array = []   # 煙霧的版型：[單位橢圓上的位置, 半徑比例, 第幾圈]


func _process(delta: float) -> void:
	t += delta
	if src.is_valid():
		position = src.call()
	if kind == "think":
		if not src.is_valid():   # 雞不在了（換場景、測試收掉）：泡泡跟著收
			queue_free()
			return
		_think_step(delta)
	if t >= life or (fade_from >= 0.0 and t >= fade_from + fade_sec):
		queue_free()
		return
	queue_redraw()


## 提早收：sec 秒內淡掉（演出被中斷時）。
func stop(sec := 0.25) -> void:
	if fade_from < 0.0:
		fade_from = t
		fade_sec = maxf(sec, 0.01)


## 淡入 in → 停 → 淡出 out 的亮度 0–1（life = in + hold + out）。
func _env() -> float:
	var a_in := float(p.get("in", 0.0))
	var a_out := float(p.get("out", 0.0))
	var e := 1.0
	if a_in > 0.0 and t < a_in:
		e = t / a_in
	elif a_out > 0.0 and t > life - a_out:
		e = (life - t) / a_out
	if fade_from >= 0.0:
		e *= clampf(1.0 - (t - fade_from) / fade_sec, 0.0, 1.0)
	return clampf(e, 0.0, 1.0)


func _draw() -> void:
	match kind:
		"aura":
			_draw_aura()
		"rays":
			_draw_rays()
		"ring":
			_draw_ring()
		"converge":
			_draw_converge()
		"tokens":
			_draw_tokens()
		"burst":
			_draw_burst()
		"ribbons":
			_draw_ribbons()
		"dizzy":
			_draw_dizzy()
		"dust_ring":
			_draw_dust_ring()
		"beam":
			_draw_beam()
		"glint":
			_draw_glint()
		"surprise":
			_draw_surprise()
		"cloud":
			_draw_cloud()
		"magic_circle":
			_draw_magic_circle()
		"pillar":
			_draw_pillar()
		"curtain":
			_draw_curtain()
		"spotlight":
			_draw_spotlight()
		"shards":
			_draw_shards()
		"lightning":
			_draw_lightning()
		"gather":
			_draw_gather()
		"core":
			_draw_core()
		"strike":
			_draw_strike()
		"think":
			_draw_think()


## 這一點（本節點座標）到視窗邊緣的距離（World）。
func _edge(local_pt: Vector2) -> float:
	var g := position + local_pt
	var w: Rect2 = JuiceFx.WINDOW
	return minf(minf(g.x - w.position.x, w.end.x - g.x), minf(g.y - w.position.y, w.end.y - g.y))


func _dir_len(dir: Vector2, want: float, margin: float) -> float:
	return clampf(JuiceFx.edge_dist(position, dir) - margin, 0.0, want)


func _tris() -> void:
	if _idx.size() >= 3:
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _idx, _pts, _cols)


## 光環：中心 c_in、中圈、外緣 α 0 的三角扇；外緣半徑每個方向夾在視窗邊緣內 10 px。
func _draw_aura() -> void:
	var e := _env() * float(p.get("alpha", 0.6))
	if e <= 0.001:
		return
	var grow: float = lerpf(float(p.get("r_from", 0.4)), 1.0, clampf(t / maxf(float(p.get("in", 0.3)), 0.01), 0.0, 1.0))
	var c_in: Color = p.get("c_in", Color(1, 0.84, 0.35))
	var c_out: Color = p.get("c_out", Color(0.96, 0.75, 0.24))
	var n := 48
	_idx.clear(); _pts.clear(); _cols.clear()
	_pts.append(Vector2.ZERO)
	_cols.append(Color(c_in, e))
	for i in n:
		var d := Vector2.RIGHT.rotated(TAU * i / n)
		var r := _dir_len(d, float(p.get("r", 140.0)) * grow * float(p.get("squash_y", 1.0) if absf(d.y) > 0.5 else 1.0), 10.0)
		_pts.append(d * r * 0.5)
		_cols.append(Color(c_in.lerp(c_out, 0.5), e * 0.55))
		_pts.append(d * r)
		_cols.append(Color(c_out, 0.0))
	for i in n:
		var a := 1 + i * 2
		var b := 1 + ((i + 1) % n) * 2
		_idx.append_array([0, a, b, a, a + 1, b + 1, a, b + 1, b])
	_tris()


## 光芒：n 條細三角從中心往外，頂點 α 0；每條的長度夾在它那個方向的視窗邊緣內 14 px（右邊短、左上長）。
func _draw_rays() -> void:
	var e := _env() * float(p.get("alpha", 0.8))
	if e <= 0.001:
		return
	var n := int(p.get("n", 12))
	var cols: Array = p.get("colors", [Color.WHITE])
	var half := deg_to_rad(float(p.get("width_deg", 7.0))) / 2.0
	var spin := deg_to_rad(float(p.get("spin_dps", 15.0))) * t + float(p.get("phase", 0.0))
	var grow := clampf(t / maxf(float(p.get("in", 0.15)), 0.01), 0.0, 1.0)
	_idx.clear(); _pts.clear(); _cols.clear()
	for i in n:
		var ang := TAU * i / n + spin
		var d := Vector2.RIGHT.rotated(ang)
		var L := _dir_len(d, float(p.get("len", 150.0)) * (0.55 + 0.45 * grow) * (0.85 if i % 2 else 1.0), 14.0)
		if L < 8.0:
			continue
		var c: Color = cols[i % cols.size()]
		var k := _pts.size()
		_pts.append_array([d * 6.0, Vector2.RIGHT.rotated(ang - half) * L, Vector2.RIGHT.rotated(ang + half) * L])
		_cols.append_array([Color(c, e), Color(c, 0.0), Color(c, 0.0)])
		_idx.append_array([k, k + 1, k + 2])
	_tris()


## 衝擊波：圓圈往外擴、變細、變淡；每一點靠近視窗邊緣 24 px 內就淡掉。
func _draw_ring() -> void:
	var delay := float(p.get("delay", 0.0))
	var u := clampf((t - delay) / maxf(float(p.get("sec", 0.6)), 0.01), 0.0, 1.0)
	if t < delay or u >= 1.0:
		return
	var eo := 1.0 - pow(1.0 - u, 3.0)
	var r: float = lerpf(float(p.get("r_from", 20.0)), float(p.get("r_to", 180.0)), eo)
	var w: float = lerpf(float(p.get("width", 6.0)), 1.0, u)
	var c: Color = p.get("color", Color.WHITE)
	var a := (1.0 - u) * float(p.get("alpha", 0.9)) * _env()
	var n := 72
	_pts.clear(); _cols.clear()
	for i in n + 1:
		var pt := Vector2.RIGHT.rotated(TAU * i / n) * r
		_pts.append(pt)
		_cols.append(Color(c, a * clampf((_edge(pt) - 4.0) / 24.0, 0.0, 1.0)))
	draw_polyline_colors(_pts, _cols, w, true)


## 匯聚：n 顆星從外圈螺旋轉進中心（半徑 (1-u)^1.6），每一顆的半徑夾在它現在方向的視窗邊緣內。
func _draw_converge() -> void:
	if tex == null:
		return
	var n := int(p.get("n", 20))
	var sec := maxf(float(p.get("sec", 1.2)), 0.01)
	var px := float(p.get("px", 16.0))
	for i in n:
		var delay := sec * 0.35 * float(i) / n
		var u := clampf((t - delay) / (sec - sec * 0.35), 0.0, 1.0)
		if t < delay or u >= 1.0:
			continue
		var ang := TAU * i / n + TAU * float(p.get("turns", 1.25)) * u
		var d := Vector2.RIGHT.rotated(ang)
		var r := minf(float(p.get("r", 150.0)) * pow(1.0 - u, 1.6), JuiceFx.edge_dist(position, d) - 10.0)
		var s := px * (0.45 + 0.55 * sin(PI * minf(u * 1.4, 1.0)))
		var a := clampf(u * 5.0, 0.0, 1.0) * clampf((1.0 - u) * 6.0, 0.0, 1.0)
		draw_texture_rect(tex, Rect2(d * maxf(r, 0.0) - Vector2(s, s) / 2.0, Vector2(s, s)), false, Color(p.get("tint", Color.WHITE), a))


## 代幣（進化集氣；2026-10-17 David：吃代幣的雞，集氣的星星改成代幣）：n 枚硬幣一枚接一枚從身體噴出去（先快後慢），
## 再螺旋轉回來、越轉越快、被吸回身體；邊飛邊翻（硬幣圖 frames 格輪播）。每一枚的半徑夾在它那個方向的視窗邊緣內。
func _draw_tokens() -> void:
	if tex == null:
		return
	var n := int(p.get("n", 16))
	var sec := maxf(float(p.get("sec", 1.2)), 0.01)
	var out := clampf(float(p.get("out_frac", 0.35)), 0.05, 0.9)
	var px := float(p.get("px", 16.0))
	var frames := maxi(int(p.get("frames", 1)), 1)
	var fw := tex.get_width() / float(frames)
	var fh := float(tex.get_height())
	var env := _env()
	for i in n:
		var h := fposmod(sin(float(i) * 12.9898 + 4.1) * 43758.5453, 1.0)   # 每枚固定的亂數：方向、距離微微錯開
		var delay := sec * 0.12 * float(i) / n
		var life := sec - delay
		var tt := t - delay
		if tt < 0.0 or tt >= life:
			continue
		var u := tt / life
		var ang := TAU * float(i) / n + h * 0.6
		var R := float(p.get("r", 120.0)) * (0.7 + 0.3 * h)
		var rad := 0.0
		var s := px
		var a := env
		if u < out:
			var k := u / out
			rad = R * (1.0 - pow(1.0 - k, 3.0))
			s = px * lerpf(0.45, 1.0, k)
		else:
			var k := (u - out) / (1.0 - out)
			ang += TAU * float(p.get("turns", 1.25)) * k * k
			rad = R * pow(1.0 - k, 1.6)
			s = px * lerpf(1.0, 0.55, k)
			a *= clampf((1.0 - k) * 8.0, 0.0, 1.0)
		var d := Vector2.RIGHT.rotated(ang)
		rad = minf(rad, maxf(JuiceFx.edge_dist(position, d) - px, 0.0))
		var frame := (int(t * 12.0) + i) % frames
		var w := s * fw / fh
		draw_texture_rect_region(tex, Rect2(d * rad - Vector2(w, s) / 2.0, Vector2(w, s)), Rect2(frame * fw, 0.0, fw, fh), Color(1, 1, 1, a))


## 爆開：n 顆星往四面飛出去（先快後慢），飛的距離夾在那個方向的視窗邊緣內 16 px，後 35% 淡掉。
func _draw_burst() -> void:
	if tex == null:
		return
	var n := int(p.get("n", 20))
	var sec := maxf(float(p.get("sec", 0.5)), 0.01)
	var u := clampf(t / sec, 0.0, 1.0)
	var eo := 1.0 - pow(1.0 - u, 3.0)
	var px := float(p.get("px", 16.0))
	var a := clampf((1.0 - u) / 0.35, 0.0, 1.0)
	for i in n:
		var d := Vector2.RIGHT.rotated(TAU * (i + 0.5 * (i % 2)) / n)
		var L := clampf(JuiceFx.edge_dist(position, d) - 16.0, 0.0, float(p.get("travel", 130.0)) * (0.7 + 0.3 * float(i % 3) / 2.0))
		var s := px * (1.0 - 0.5 * u)
		draw_texture_rect(tex, Rect2(d * L * eo - Vector2(s, s) / 2.0, Vector2(s, s)), false, Color(1, 1, 1, a))


## 緞帶：兩條螺旋繞著雞往上（深度 sin < 0 的段在後面那層畫、半透明；> 0 在前面那層）。side = 1 前、-1 後。
func _draw_ribbons() -> void:
	var e := _env()
	if e <= 0.001:
		return
	var cols: Array = p.get("colors", [Color("#FF7EB6"), Color("#7EC8FF")])
	var R := float(p.get("r", 60.0))
	var h := float(p.get("h", 160.0))
	var turns := float(p.get("turns", 2.5))
	var scroll := TAU * float(p.get("scroll", 1.2)) * t
	var width := float(p.get("width", 6.0))
	var side := float(p.get("side", 1.0))
	var grow := clampf(t / 0.6, 0.0, 1.0)   # 從下面長上去
	var segs := 64
	for k in cols.size():
		var phase := PI * k
		var prev := Vector2.ZERO
		var prev_ok := false
		for i in segs + 1:
			var s := float(i) / segs
			if s > grow:
				break
			var ang := TAU * turns * s + phase + scroll
			var pt := Vector2(R * cos(ang), -h * s)
			var depth := sin(ang)
			var ok := depth * side > 0.0
			if ok and prev_ok:
				var a := e * (1.0 if side > 0.0 else 0.5) * clampf((_edge(pt) - 2.0) / 14.0, 0.0, 1.0) * clampf((1.0 - s) * 6.0, 0.0, 1.0)
				draw_line(prev, pt, Color(cols[k], a), width * (0.6 + 0.4 * absf(depth)), true)
			prev = pt
			prev_ok = ok


## 頭暈星：n 顆星繞著頭轉橢圓；fling 之後往外甩出去、淡掉。
func _draw_dizzy() -> void:
	if tex == null:
		return
	var n := int(p.get("n", 3))
	var fling := float(p.get("fling_at", life))
	var px := float(p.get("px", 14.0))
	for i in n:
		var ang := TAU * (float(p.get("hz", 1.2)) * t + float(i) / n)
		var off := Vector2(float(p.get("rx", 26.0)) * cos(ang), float(p.get("ry", 8.0)) * sin(ang))
		var a := clampf(t / 0.2, 0.0, 1.0)
		if t > fling:
			var u := clampf((t - fling) / maxf(life - fling, 0.01), 0.0, 1.0)
			off *= 1.0 + 3.0 * u
			a *= 1.0 - u
		var s := px * (0.75 + 0.25 * sin(ang))
		draw_texture_rect(tex, Rect2(off - Vector2(s, s) / 2.0, Vector2(s, s)), false, Color(1, 0.92, 0.45, a))


## 落地的灰圈：扁橢圓往外擴、淡掉。
func _draw_dust_ring() -> void:
	var u := clampf(t / maxf(life, 0.01), 0.0, 1.0)
	var eo := 1.0 - pow(1.0 - u, 2.5)
	var rx: float = lerpf(float(p.get("rx_from", 20.0)), float(p.get("rx_to", 90.0)), eo)
	var n := 48
	_pts.clear(); _cols.clear()
	var c: Color = p.get("color", Color(0.86, 0.8, 0.7))
	for i in n + 1:
		var pt := Vector2(rx * cos(TAU * i / n), rx * 0.2 * sin(TAU * i / n))
		_pts.append(pt)
		_cols.append(Color(c, (1.0 - u) * 0.85 * clampf((_edge(pt) - 2.0) / 16.0, 0.0, 1.0)))
	draw_polyline_colors(_pts, _cols, lerpf(10.0, 2.0, u), true)


## 光柱：從底往上的一道光（頂端 α 0，夾在視窗上緣 8 px 內），稀有度高的兩側再多兩道斜的。
func _draw_beam() -> void:
	var e := _env() * float(p.get("alpha", 0.85))
	if e <= 0.001:
		return
	var c: Color = p.get("color", Color.WHITE)
	var w := float(p.get("w", 30.0))
	var h := minf(float(p.get("h", 300.0)), position.y - 8.0)
	var beams := [[0.0, 1.0]]
	if p.get("side_beams", false):
		beams += [[-0.21, 0.55], [0.21, 0.55]]
	_idx.clear(); _pts.clear(); _cols.clear()
	for b in beams:
		var ang: float = b[0]
		var ww: float = w * float(b[1])
		var up := Vector2(0, -h).rotated(ang)
		var side := Vector2(ww / 2.0, 0).rotated(ang)
		var k := _pts.size()
		_pts.append_array([-side, side, up + side * 0.6, up - side * 0.6])
		_cols.append_array([Color(c, e * float(b[1])), Color(c, e * float(b[1])), Color(c, 0.0), Color(c, 0.0)])
		_idx.append_array([k, k + 1, k + 2, k, k + 2, k + 3])
	if p.get("core", false):   # 神話：中間一條白芯
		var k := _pts.size()
		var cw := w * 0.25
		_pts.append_array([Vector2(-cw / 2.0, 0), Vector2(cw / 2.0, 0), Vector2(cw / 4.0, -h), Vector2(-cw / 4.0, -h)])
		_cols.append_array([Color(1, 1, 1, e), Color(1, 1, 1, e), Color(1, 1, 1, 0), Color(1, 1, 1, 0)])
		_idx.append_array([k, k + 1, k + 2, k, k + 2, k + 3])
	_tris()


## 閃光：一顆四角星轉 90°，先長大再縮掉（「叮」）。
func _draw_glint() -> void:
	if tex == null:
		return
	var u := clampf(t / maxf(life, 0.01), 0.0, 1.0)
	var s := float(p.get("px", 26.0)) * sin(PI * u)
	draw_set_transform(Vector2.ZERO, PI / 2.0 * u, Vector2.ONE)
	draw_texture_rect(tex, Rect2(-Vector2(s, s) / 2.0, Vector2(s, s)), false)
	draw_set_transform(Vector2.ZERO)


## 閃電（合成傳說以上，2026-10-18 David：像超級賽亞人 2）：橢圓（rx、ry）上隨機冒出 n 道鋸齒狀的電，大多順著身體的輪廓
## 往外斜劈，有的分岔；每 reroll 秒整批換新（同一批這幾格畫一樣的），每道每批有四分之一的機會不亮（閃爍）。
## 外層顏色寬線 → 中層亮一點 → 白芯；兩端靠近視窗邊緣 16 px 內就淡掉。
func _draw_lightning() -> void:
	var e := _env()
	if e <= 0.001:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(t / maxf(float(p.get("reroll", 0.07)), 0.01)) * 7919 + int(p.get("seed", 0))
	var rx := float(p.get("rx", 60.0))
	var ry := float(p.get("ry", 80.0))
	var glow: Color = p.get("color", Color("#9EDCFF"))
	for i in int(p.get("n", 3)):
		if rng.randf() < 0.25:
			continue
		var ang := rng.randf() * TAU
		var start := Vector2(cos(ang) * rx, sin(ang) * ry) * rng.randf_range(0.8, 1.05)
		var normal := Vector2(cos(ang) / maxf(rx, 1.0), sin(ang) / maxf(ry, 1.0)).normalized()
		var tangent := Vector2(-normal.y, normal.x) * (1.0 if rng.randf() < 0.5 else -1.0)
		var dir := (normal * rng.randf_range(0.3, 0.9) + tangent * rng.randf_range(0.3, 1.0)).normalized()
		var L := rng.randf_range(float(p.get("len_min", 24.0)), float(p.get("len_max", 54.0)))
		var across := Vector2(-dir.y, dir.x)
		var pts := PackedVector2Array()
		var segs := 6
		for k in segs + 1:
			var jitter := 0.0 if k == 0 or k == segs else rng.randf_range(-1.0, 1.0) * L * 0.17
			pts.append(start + dir * L * float(k) / segs + across * jitter)
		var a := e * clampf((_edge(pts[0]) - 4.0) / 16.0, 0.0, 1.0) * clampf((_edge(pts[segs]) - 4.0) / 16.0, 0.0, 1.0)
		if a <= 0.01:
			continue
		draw_polyline(pts, Color(glow, 0.35 * a), 7.0, true)
		draw_polyline(pts, Color(glow.lightened(0.35), 0.85 * a), 3.0, true)
		draw_polyline(pts, Color(1, 1, 1, a), 1.4, true)
		if rng.randf() < 0.45:   # 分岔
			var b0 := pts[rng.randi_range(2, segs - 2)]
			var bdir := dir.rotated(rng.randf_range(0.5, 1.1) * (1.0 if rng.randf() < 0.5 else -1.0))
			var bl := L * rng.randf_range(0.3, 0.5)
			var mid := b0 + bdir * bl * 0.5 + Vector2(-bdir.y, bdir.x) * rng.randf_range(-1.0, 1.0) * bl * 0.22
			var branch := PackedVector2Array([b0, mid, b0 + bdir * bl])
			draw_polyline(branch, Color(glow, 0.3 * a), 5.0, true)
			draw_polyline(branch, Color(1, 1, 1, 0.8 * a), 1.0, true)


## 元氣彈：每顆光球照種子決定什麼時候冒出來（越後面越密）、從哪裡（視窗裡離中心至少 min_dist）、飛多久，每格算得一樣；
## 越飛越快被吸進中心（本節點原點 = 肚子，跟著雞走），中段往旁邊微微拱一點（不繞圈），拖三個殘影，快到時縮小、最後淡掉。
func _draw_gather() -> void:
	if tex == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p.get("seed", 0))
	var n := int(p.get("n", 30))
	var sec := float(p.get("sec", 2.0))
	var area: Rect2 = p.get("area", JuiceFx.BOUNDS)
	var min_d := float(p.get("min_dist", 140.0))
	var px_r: Array = p.get("orb_px", [7.0, 15.0])
	var sec_r: Array = p.get("orb_sec", [0.55, 0.9])
	var cols: Array = p.get("colors", [Color.WHITE])
	var origin: Vector2 = p.get("origin", position)   # 開始那一刻的肚子：離它多遠才能冒（用現在的位置的話，雞一動光球就跳位）
	var fade := _fade()
	for i in n:
		# 每顆用掉的亂數個數固定（看不看得到都一樣抽），每格才算得出同一顆
		var ts := sec * 0.85 * sqrt(rng.randf())
		var travel := rng.randf_range(float(sec_r[0]), float(sec_r[1]))
		var px := rng.randf_range(float(px_r[0]), float(px_r[1]))
		var bow := rng.randf_range(-0.14, 0.14)
		var spawn := Vector2.ZERO
		for k in 6:
			spawn = Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
			if spawn.distance_to(origin) >= min_d:
				break
		var u := (t - ts) / travel
		if u < 0.0 or u >= 1.0:
			continue
		var col: Color = cols[i % cols.size()]
		var from := spawn - position
		for gi in 4:
			var g := 3 - gi   # 殘影先畫（最舊的在最底下），光球本體最後
			var ug := u - 0.035 * g
			if ug <= 0.0:
				continue
			var e := pow(ug, 2.2)
			var side := Vector2(-from.y, from.x) * bow
			var pt := from.lerp(Vector2.ZERO, e) + side * sin(PI * e)
			var s := px * minf(ug / 0.12, 1.0) * lerpf(1.0, 0.35, e) * (1.0 - 0.15 * g)
			var a := fade * minf(ug / 0.1, 1.0) * clampf((1.0 - ug) / 0.08, 0.0, 1.0) * (1.0 if g == 0 else 0.35 / g)
			draw_texture_rect(tex, Rect2(pt - Vector2(s, s) * 1.8, Vector2(s, s) * 3.6), false, Color(col, 0.75 * a))
			if g == 0:
				draw_texture_rect(tex, Rect2(pt - Vector2(s, s) * 0.75, Vector2(s, s) * 1.5), false, Color(1, 1, 1, 0.95 * a))


## 肚子裡的光：一團越長越大的光（grow 秒內 r_from → r_to，緩起緩停），一明一暗、微微抖；外圈稀有度色、中間白。
func _draw_core() -> void:
	if tex == null:
		return
	var e := _env()
	if e <= 0.001:
		return
	var u := clampf(t / maxf(float(p.get("grow", 1.0)), 0.01), 0.0, 1.0)
	var r := lerpf(float(p.get("r_from", 6.0)), float(p.get("r_to", 30.0)), u * u * (3.0 - 2.0 * u))
	r *= 1.0 + 0.08 * sin(t * 17.0) + 0.04 * sin(t * 29.0)
	var c: Color = p.get("color", Color.WHITE)
	draw_texture_rect(tex, Rect2(-Vector2(r, r) * 2.2, Vector2(r, r) * 4.4), false, Color(c, 0.5 * e))
	draw_texture_rect(tex, Rect2(-Vector2(r, r) * 1.2, Vector2(r, r) * 2.4), false, Color(c.lightened(0.6), 0.85 * e))
	draw_texture_rect(tex, Rect2(-Vector2(r, r) * 0.7, Vector2(r, r) * 1.4), false, Color(1, 1, 1, e))


## 天雷：從 sky 劈到本節點（打到的地方），鋸齒 12 段、兩三條分岔；一出來最亮、life 內淡掉，中間閃一下滅一下。
func _draw_strike() -> void:
	var u := clampf(t / maxf(life, 0.01), 0.0, 1.0)
	var a := (1.0 - u * u) * (0.55 if int(t * 40.0) % 3 == 1 else 1.0) * _fade()
	if a <= 0.01:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p.get("seed", 0))
	var sky: Vector2 = Vector2(p.get("sky", Vector2.ZERO)) - position
	var w := float(p.get("width", 1.0))
	var glow: Color = p.get("color", Color("#9EDCFF"))
	var L := sky.length()
	var dir := -sky.normalized()
	var across := Vector2(-dir.y, dir.x)
	var segs := 12
	var pts := PackedVector2Array()
	for k in segs + 1:
		var jitter := 0.0 if k == 0 or k == segs else rng.randf_range(-1.0, 1.0) * L * 0.07
		pts.append(sky + dir * L * float(k) / segs + across * jitter)
	draw_polyline(pts, Color(glow, 0.3 * a), 16.0 * w, true)
	draw_polyline(pts, Color(glow.lightened(0.4), 0.85 * a), 6.0 * w, true)
	draw_polyline(pts, Color(1, 1, 1, a), 2.5 * w, true)
	for b in rng.randi_range(2, 3):
		var k0 := rng.randi_range(2, segs - 3)
		var b0 := pts[k0]
		var bdir := dir.rotated(rng.randf_range(0.35, 0.8) * (1.0 if rng.randf() < 0.5 else -1.0))
		var bl := L * rng.randf_range(0.12, 0.25)
		var branch := PackedVector2Array([b0, b0 + bdir * bl * 0.5 + Vector2(-bdir.y, bdir.x) * rng.randf_range(-1.0, 1.0) * bl * 0.25, b0 + bdir * bl])
		draw_polyline(branch, Color(glow, 0.3 * a), 8.0 * w, true)
		draw_polyline(branch, Color(1, 1, 1, 0.85 * a), 1.5 * w, true)


## 驚訝線：頭上冒出三條短線（不用字）。
func _draw_surprise() -> void:
	var u := clampf(t / maxf(life, 0.01), 0.0, 1.0)
	var pop := minf(u / 0.25, 1.0)
	var a := 1.0 - clampf((u - 0.6) / 0.4, 0.0, 1.0)
	for ang in [-0.55, 0.0, 0.55]:
		var d := Vector2(0, -1).rotated(ang)
		var a0: Vector2 = d * 8.0
		var a1: Vector2 = d * (8.0 + 14.0 * pop)
		draw_line(a0, a1, Color(PrizeArt.OUTLINE_COLOR, a), 5.0, true)
		draw_line(a0, a1, Color(1, 1, 1, a), 2.5, true)


## stop() 之後的淡出係數（不吃 in / out 的效果自己乘）。
func _fade() -> float:
	if fade_from < 0.0:
		return 1.0
	return clampf(1.0 - (t - fade_from) / fade_sec, 0.0, 1.0)


# ---------------------------------------------------------------- 變身 E：煙霧

## 一團卡通雲把雞整個蓋住：好幾個圓疊成一朵——先畫一圈大一點的深色（外框只剩最外圈）、再畫奶油色，外圈每一團右下疊陰影、
## 左上一點亮面。in 秒內「碰」地長出來（彈過頭一點）、一直抖（rumble_px）、bumps 那幾秒某一團鼓起來；
## 最後 out 秒散成一團一團（每團自己有外框）往外飛、縮小不見（不用半透明：疊在一起會變灰）。
## rx / ry = 要蓋住的範圍（半寬、半高）。每一團都夾在視窗內。
func _draw_cloud() -> void:
	if _cloud.is_empty():
		_cloud = _cloud_layout()
	var rx := float(p.get("rx", 120.0))
	var ry := float(p.get("ry", 110.0))
	var m := minf(rx, ry)
	var t_in := maxf(float(p.get("in", 0.18)), 0.01)
	var t_out := maxf(float(p.get("out", 0.35)), 0.01)
	var g := clampf(t / t_in, 0.0, 1.0)
	var grow := sin(g * PI / 2.0) * (1.0 + 0.14 * sin(g * PI))
	var clear := clampf((t - (life - t_out)) / t_out, 0.0, 1.0)
	var a := _fade()
	if a <= 0.001 or grow <= 0.001 or clear >= 1.0:
		return
	var shake := Vector2(sin(t * 47.0), cos(t * 39.0)) * float(p.get("rumble_px", 3.0)) * (1.0 - clear) * (1.0 if t > t_in else 0.0)
	var bumps: Array = p.get("bumps", [])
	var n := _cloud.size()
	var circles: Array = []
	for i in n:
		var off: Vector2 = _cloud[i][0]
		var swell := 0.0
		for j in bumps.size():
			var dt := t - float(bumps[j])
			if dt >= 0.0 and dt < 0.26 and i == (3 + j * 5) % n:
				swell = sin(PI * dt / 0.26)
		var c := position + Vector2(off.x * rx, off.y * ry) * (1.0 + 0.9 * clear) + shake
		if off != Vector2.ZERO:
			c += off.normalized() * 12.0 * swell
		var r: float = m * float(_cloud[i][1]) * grow * (1.0 + 0.35 * swell) * (1.0 - clear * clear)
		c.x = clampf(c.x, r + 5.0, JuiceFx.WINDOW.end.x - r - 5.0)
		c.y = clampf(c.y, r + 5.0, JuiceFx.WINDOW.end.y - r - 5.0)
		circles.append([c - position, r, int(_cloud[i][2])])
	if clear > 0.0:   # 散開：一團一團各自畫（外框＋奶油色）
		for e in circles:
			draw_circle(e[0], e[1] + 2.5, Color(CLOUD_LINE, a), true, -1.0, true)
			draw_circle(e[0], e[1], Color(CLOUD_FILL, a), true, -1.0, true)
			draw_circle(e[0] - Vector2(e[1] * 0.28, e[1] * 0.32), e[1] * 0.3, Color(1, 1, 1, a * 0.85), true, -1.0, true)
		return
	for e in circles:
		draw_circle(e[0], e[1] + 3.0, Color(CLOUD_LINE, a), true, -1.0, true)
	for e in circles:
		draw_circle(e[0], e[1], Color(CLOUD_FILL, a), true, -1.0, true)
	for e in circles:
		if e[2] == 2:
			draw_circle(e[0] + Vector2(e[1] * 0.16, e[1] * 0.22), e[1] * 0.68, Color(CLOUD_SHADE, a * 0.5), true, -1.0, true)
	for e in circles:
		if e[2] != 1:
			draw_circle(e[0] - Vector2(e[1] * 0.28, e[1] * 0.32), e[1] * 0.3, Color(1, 1, 1, a * 0.85), true, -1.0, true)


static func _cloud_layout() -> Array:
	var out: Array = [[Vector2.ZERO, 0.62, 0]]
	for k in 6:
		out.append([Vector2.from_angle(TAU * k / 6.0 + 0.3) * 0.46, 0.44, 1])
	var n := 11
	for k in n:
		var h := fposmod(sin(float(k) * 7.31) * 4375.85, 1.0)
		out.append([Vector2.from_angle(TAU * k / n) * (0.8 + 0.06 * h), 0.3 + 0.06 * h, 2])
	return out


# ---------------------------------------------------------------- 變身 F：魔法陣 + 光柱

## 地上的橢圓魔法陣：外圈兩條線、內圈、六芒星、一圈刻度，畫的時候沿著線長出來（draw 秒）、慢慢轉；每條線畫兩次（粗淡的光暈＋細亮的芯）。
## side = 1 畫前半（下半圈，在雞前面）、-1 後半（上半圈，雞後面）。shatter 秒後外圈碎成一段一段往外飛、其他淡掉。靠近視窗邊的點淡掉。
func _draw_magic_circle() -> void:
	var rx := float(p.get("rx", 110.0))
	var ry := float(p.get("ry", 34.0))
	var side := float(p.get("side", 1.0))
	var col: Color = p.get("color", Color("#8FE8FF"))
	var e := _env()
	if e <= 0.001:
		return
	var grow := clampf(t / maxf(float(p.get("draw", 0.6)), 0.01), 0.0, 1.0)
	var spin := deg_to_rad(float(p.get("spin_dps", 20.0))) * t
	var sh := float(p.get("shatter", life))
	var su := clampf((t - sh) / maxf(life - sh, 0.01), 0.0, 1.0)
	_circle_ring(rx, ry, 1.0, spin, grow, side, col, e, su)
	_circle_ring(rx, ry, 0.9, -spin, grow, side, col, e, su)
	var inner := e * (1.0 - su)
	if inner <= 0.001:
		return
	_circle_ring(rx, ry, 0.58, spin * 1.6, grow, side, col, inner, 0.0)
	for k in 6:   # 六芒星：外圈 0.9 上六點，每隔一點連一條
		var a0 := spin + TAU * k / 6.0
		var a1 := spin + TAU * (k + 2) / 6.0
		_circle_line(_ell(rx, ry, 0.9, a0), _ell(rx, ry, 0.9, a0).lerp(_ell(rx, ry, 0.9, a1), clampf(grow * 1.4 - 0.4, 0.0, 1.0)), side, col, inner)
	for k in 24:   # 刻度
		var ak := -spin + TAU * k / 24.0
		if float(k) / 24.0 <= grow:
			_circle_line(_ell(rx, ry, 0.9, ak), _ell(rx, ry, 1.0, ak), side, col, inner * 0.8)


func _ell(rx: float, ry: float, rr: float, ang: float) -> Vector2:
	return Vector2(cos(ang) * rx * rr, sin(ang) * ry * rr)


## 一圈（rr = 半徑比例）：畫到 grow 那麼長；su > 0 碎成 12 段往外飛、淡掉。
func _circle_ring(rx: float, ry: float, rr: float, spin: float, grow: float, side: float, col: Color, a: float, su: float) -> void:
	var segs := 72
	var upto := int(segs * grow)
	for i in upto:
		var ang0 := spin + TAU * i / segs
		var ang1 := spin + TAU * (i + 1) / segs
		var pa := _ell(rx, ry, rr, ang0)
		var pb := _ell(rx, ry, rr, ang1)
		if su > 0.0:
			var piece := int(i / 6)
			var mid := spin + TAU * (piece * 6 + 3) / segs
			var push := Vector2(cos(mid) * rx, sin(mid) * ry).normalized() * su * (60.0 + 15.0 * (piece % 3))
			pa += push
			pb += push
		_circle_line(pa, pb, side, col, a * (1.0 - su))


## 一小段線：只畫 side 那半（y 正 = 前半），兩次（光暈＋芯），靠近視窗邊淡掉。
func _circle_line(a: Vector2, b: Vector2, side: float, col: Color, alpha: float) -> void:
	if alpha <= 0.001:
		return
	var mid := (a + b) / 2.0
	if mid.y * side < 0.0:
		return
	var k := alpha * clampf((_edge(mid) - 4.0) / 20.0, 0.0, 1.0)
	if k <= 0.001:
		return
	draw_line(a, b, Color(col, 0.28 * k), 5.0, true)
	draw_line(a, b, Color(col.lightened(0.6), k), 1.6, true)


## 光柱：從腳底往上長到視窗頂的一道光，中間亮、兩邊 α 0（三欄頂點色），往上越淡，亮度一節一節往上流；
## side = 1 是前層（比較淡，雞在光裡看得到；帶一顆顆往上飄的光點），-1 後層。w = 寬；in 秒長上去，out 秒變窄淡掉。
func _draw_pillar() -> void:
	var e := _env()
	if e <= 0.001:
		return
	var col: Color = p.get("color", Color("#9FEAFF"))
	var front := float(p.get("side", -1.0)) > 0.0
	var t_out := maxf(float(p.get("out", 0.3)), 0.01)
	var narrow := clampf((life - t) / t_out, 0.0, 1.0)
	var half := float(p.get("w", 120.0)) * 0.5 * (0.1 + 0.9 * narrow)
	var full := position.y - 6.0
	var h := full * clampf(t / maxf(float(p.get("in", 0.3)), 0.01), 0.0, 1.0)
	if h <= 1.0:
		return
	var amax := (0.42 if front else 0.95) * e
	var segs := 12
	_idx.clear(); _pts.clear(); _cols.clear()
	for i in segs + 1:
		var s := float(i) / segs
		var y := -h * s
		var a := amax * (1.0 - s) * (0.75 + 0.25 * sin(s * 16.0 - t * 7.0))
		_pts.append_array([Vector2(-half, y), Vector2(-half * 0.35, y), Vector2(0.0, y), Vector2(half * 0.35, y), Vector2(half, y)])
		_cols.append_array([Color(col, 0.0), Color(col, a * 0.75), Color(col.lightened(0.75), a), Color(col, a * 0.75), Color(col, 0.0)])
		if i > 0:
			var k := (i - 1) * 5
			for j in 4:
				_idx.append_array([k + j, k + j + 1, k + j + 6, k + j, k + j + 6, k + j + 5])
	_tris()
	if not front:
		return
	for j in 16:   # 往上飄的光點
		var hh := fposmod(sin(float(j) * 3.7 + 1.3) * 9137.3, 1.0)
		var span := h * 0.85
		var y := -fposmod(t * (55.0 + 50.0 * hh) + hh * span, span)
		var x := (fposmod(hh * 7.0, 1.0) * 2.0 - 1.0) * half * 0.7
		var ma := e * clampf(1.0 + y / span, 0.0, 1.0)
		draw_circle(Vector2(x, y), 1.6 + 1.2 * hh, Color(1, 1, 1, ma), true, -1.0, true)


# ---------------------------------------------------------------- 變身 G：布幕 + 聚光燈

## 舞台布幕：上面一條帷幔（深紅＋扇形垂邊＋金邊），兩片絨布從兩邊拉上（close 0 = 收在兩側、1 = 合起來蓋住雞）。
## 演出（Hen）每格改 p：drop（0–1 從上面降下來）、close、lift（0–1 整組往上收走、淡掉）、bumps [[x, y, k]]（布後面有東西在動：
## 那一帶往外鼓、亮一點）。座標：position = 帷幔底邊中間，w = 寬、h = 帷幔底邊到布幕下緣。
func _draw_curtain() -> void:
	var w := float(p.get("w", 220.0))
	var h := float(p.get("h", 240.0))
	var drop := float(p.get("drop", 1.0))
	var lift := float(p.get("lift", 0.0))
	var close := float(p.get("close", 0.0))
	var a := _fade() * (1.0 - lift) * clampf(drop * 1.5, 0.0, 1.0)
	if a <= 0.001:
		return
	var dy := -50.0 * (1.0 - drop) - 40.0 * lift   # 從上面一點點降下來、淡入；收走時往上一點點、淡出（不會頂到視窗上緣）
	draw_set_transform(Vector2(0.0, dy))
	var pw := lerpf(14.0, w / 2.0 + 3.0, close)   # 每一片多寬
	var bumps: Array = p.get("bumps", [])
	_velvet(-w / 2.0, -w / 2.0 + pw, h, bumps, a)
	_velvet(w / 2.0 - pw, w / 2.0, h, bumps, a)
	if close < 0.25:   # 收在兩側時的金色綁帶
		var ta := a * (1.0 - close / 0.25)
		for x in [-w / 2.0 + 7.0, w / 2.0 - 7.0]:
			draw_circle(Vector2(x, h * 0.55), 6.0, Color(TRIM, ta), true, -1.0, true)
			draw_circle(Vector2(x, h * 0.55), 6.0, Color(CLOUD_LINE, ta), false, 1.5, true)
	# 帷幔：一條深紅帶子，下緣一排扇形垂邊、金邊
	var band := Rect2(-w / 2.0, -24.0, w, 24.0)
	var n := maxi(int(band.size.x / 20.0), 3)
	var sw := band.size.x / n
	for i in n:
		var c := Vector2(band.position.x + sw * (i + 0.5), 0.0)
		draw_circle(c, sw * 0.5 + 1.5, Color(CLOUD_LINE, a), true, -1.0, true)
		draw_circle(c, sw * 0.5, Color(VELVET_DARK, a), true, -1.0, true)
		draw_arc(c, sw * 0.5 - 3.0, 0.15, PI - 0.15, 10, Color(TRIM, a), 2.0, true)
	draw_rect(band.grow(1.5), Color(CLOUD_LINE, a))
	draw_rect(band, Color(VELVET_DARK, a))
	draw_line(Vector2(band.position.x, -3.0), Vector2(band.end.x, -3.0), Color(TRIM, a), 3.0, true)
	draw_set_transform(Vector2.ZERO)


## 一片絨布（x0–x1，從帷幔底邊 0 垂到 h）：一條一條直的褶子（每條左亮右暗），下緣微微波浪、金邊；bumps 那一帶往外鼓、亮一點。
func _velvet(x0: float, x1: float, h: float, bumps: Array, a: float) -> void:
	var folds := maxi(int((x1 - x0) / 16.0), 1)
	var rows := 8
	var w := float(p.get("w", 220.0))
	var fw := (x1 - x0) / folds
	_idx.clear(); _pts.clear(); _cols.clear()
	for f in folds:
		for col_i in 3:   # 每條褶子三欄：亮、中、暗
			var x := x0 + fw * (f + col_i * 0.5)
			var shade: Color = VELVET.lerp(Color(1, 0.86, 0.86), 0.12) if col_i == 0 else (VELVET if col_i == 1 else VELVET_DARK)
			for r in rows + 1:
				var y := h * r / rows
				var bx := 0.0
				var lit := 0.0
				for b in bumps:
					var d := Vector2((x - float(b[0])) / 26.0, (y - float(b[1])) / 44.0)
					var k := float(b[2]) * exp(-d.length_squared())
					bx += k * 10.0 * signf(x - float(b[0]))
					lit += k * 0.2
				var yy := y + (3.0 * sin(x * 0.3) if r == rows else 0.0)
				var xx := clampf(x + bx, -w / 2.0, w / 2.0)   # 鼓起來也不超出布幕兩邊（右邊貼著視窗）
				_pts.append(Vector2(xx, yy))
				_cols.append(Color(shade.lightened(lit), a))
	var per := (rows + 1)
	for f in folds:
		for col_i in 2:
			var c0 := (f * 3 + col_i) * per
			var c1 := c0 + per
			for r in rows:
				_idx.append_array([c0 + r, c1 + r, c1 + r + 1, c0 + r, c1 + r + 1, c0 + r + 1])
	_tris()
	draw_line(Vector2(x0, h + 1.0), Vector2(x1, h + 1.0), Color(TRIM, a), 3.0, true)
	draw_line(Vector2(x0, 0.0), Vector2(x0, h), Color(CLOUD_LINE, a * 0.8), 1.5, true)
	draw_line(Vector2(x1, 0.0), Vector2(x1, h), Color(CLOUD_LINE, a * 0.8), 1.5, true)


## 聚光燈：從視窗頂打下來的一道暖光（上窄下寬、越往下越亮、兩邊 α 0）＋腳下一圈亮的橢圓。position = 腳底中心。
func _draw_spotlight() -> void:
	var e := _env() * float(p.get("alpha", 0.35))
	if e <= 0.001:
		return
	var col: Color = p.get("color", Color(1.0, 0.95, 0.75))
	var wt := float(p.get("w_top", 30.0)) / 2.0
	var wb := float(p.get("w_bot", 220.0)) / 2.0
	var h := position.y - 4.0
	_idx.clear(); _pts.clear(); _cols.clear()
	_pts.append_array([Vector2(-wt, -h), Vector2(0.0, -h), Vector2(wt, -h), Vector2(-wb, 0.0), Vector2(0.0, 0.0), Vector2(wb, 0.0)])
	_cols.append_array([Color(col, 0.0), Color(col, e * 0.35), Color(col, 0.0), Color(col, 0.0), Color(col, e), Color(col, 0.0)])
	_idx.append_array([0, 1, 4, 0, 4, 3, 1, 2, 5, 1, 5, 4])
	_tris()
	_idx.clear(); _pts.clear(); _cols.clear()
	_pts.append(Vector2.ZERO)
	_cols.append(Color(col, e * 1.4))
	var n := 32
	for i in n:
		_pts.append(Vector2(cos(TAU * i / n) * wb, sin(TAU * i / n) * 16.0))
		_cols.append(Color(col, 0.0))
	for i in n:
		_idx.append_array([0, 1 + i, 1 + (i + 1) % n])
	_tris()


# ---------------------------------------------------------------- 金蛋破殼

## 蛋殼碎片：n 片不規則的金色碎片（深色外框、一條亮邊）從這點往上往外噴、被重力拉下來、一直轉，最後 30% 淡掉，靠近視窗邊淡掉。
func _draw_shards() -> void:
	var n := int(p.get("n", 12))
	var g := float(p.get("gravity", 900.0))
	var col: Color = p.get("color", Color("#E9B43A"))
	var size := float(p.get("size", 1.0))
	var a_life := clampf((life - t) / (life * 0.3), 0.0, 1.0) * _fade()
	if a_life <= 0.001:
		return
	for i in n:
		var h1 := fposmod(sin(float(i) * 12.9898 + 1.0) * 43758.5453, 1.0)
		var h2 := fposmod(sin(float(i) * 78.233 + 2.0) * 43758.5453, 1.0)
		var h3 := fposmod(sin(float(i) * 37.719 + 3.0) * 43758.5453, 1.0)
		var ang := -PI / 2.0 + (float(i) / maxf(float(n - 1), 1.0) - 0.5) * PI * 1.25 + (h1 - 0.5) * 0.3
		var v := Vector2.from_angle(ang) * lerpf(160.0, 300.0, h2)
		var at := v * t + Vector2(0.0, 0.5 * g * t * t)
		var rot := (h3 - 0.5) * 22.0 * t
		var s := lerpf(6.0, 13.0, h3) * size
		var pts := PackedVector2Array([Vector2(-1.0, -0.7), Vector2(0.9, -1.0), Vector2(1.0, 0.6), Vector2(-0.5, 1.0)])
		for j in pts.size():
			pts[j] = (pts[j] * s * Vector2(1.0, 0.7 + 0.5 * h1)).rotated(rot) + at
		var a := a_life * clampf((_edge(at) - s * 1.3 - 4.0) / 14.0, 0.0, 1.0)   # 看碎片的角，不是中心
		if a <= 0.001:
			continue
		draw_colored_polygon(pts, Color(col, a))
		var ring := pts.duplicate()
		ring.append(pts[0])
		draw_polyline(ring, Color(CLOUD_LINE, a), 1.5, true)
		draw_line(pts[0], pts[1], Color(col.lightened(0.55), a), 1.5, true)


# ---------------------------------------------------------------- 想事情的泡泡（2026-10-18 David；2026-10-19 定案；JuiceFx.think_bubble）

const THINK_LOBES := [   # 泡泡的版型：[中心（× 半寬、半高）, 半徑（× 半高）]：幾個圓疊成一朵雲
	[Vector2(0.0, 0.0), 0.9], [Vector2(-0.55, 0.05), 0.75], [Vector2(0.55, 0.05), 0.75],
	[Vector2(-0.8, 0.14), 0.5], [Vector2(0.8, 0.14), 0.5],
	[Vector2(-0.28, -0.42), 0.62], [Vector2(0.3, -0.38), 0.6], [Vector2(0.02, 0.42), 0.6]]
const BULB_BASE := Color("#A7AFB8")       # 燈泡：燈座（灰）
const BULB_RIDGE := Color("#6E7781")      # 燈座的螺紋、尾端、燈絲的支架
const BULB_FILAMENT := Color("#E0782A")   # 燈絲
const BULB_RAY := Color("#F5B820")        # 亮起來的光芒
var _th_vis := 0.0        # 看得到多少（0–1）：出來時直接彈出來，藏起來時 0.15 秒縮掉
var _th_pop := 0.0        # 這次彈出來過了幾秒（藏起來再出來會重算）
var _th_dots := 0.0       # 泡泡裡三種東西的大小（0–1，0.15 秒一個縮、一個長；不用半透明）：點點
var _th_ask := 0.0        # 「?」
var _th_bulb := 0.0       # 燈泡
var _th_feed := 0.0       # 硬幣＋「!」（餓了：HungerNudge）
var _th_dots_from := 0.0  # 點點從哪一刻開始長（t）
var _th_bulb_t := 0.0     # 燈泡亮了幾秒


func _think_step(delta: float) -> void:
	var cb: Callable = p.get("vis", Callable())
	var want := clampf(float(cb.call()), 0.0, 1.0) if cb.is_valid() else 1.0
	if want > 0.05 and _th_vis <= 0.05:
		_th_pop = 0.0   # 剛出來（或藏起來之後又出來）：重新彈出來，彈的那下就是進場
		_th_vis = want
	else:
		_th_vis = move_toward(_th_vis, want, delta / 0.15)
	_th_pop += delta
	var m := String(p.get("mode", "dots"))
	var dots_on := m == "dots" or m == "land"
	if dots_on and _th_dots <= 0.001:
		_th_dots_from = t
	_th_dots = move_toward(_th_dots, 1.0 if dots_on else 0.0, delta / 0.15)
	_th_ask = move_toward(_th_ask, 1.0 if m == "ask" else 0.0, delta / 0.15)
	_th_bulb = move_toward(_th_bulb, 1.0 if m == "bulb" else 0.0, delta / 0.15)
	_th_bulb_t = _th_bulb_t + delta if m == "bulb" else 0.0
	_th_feed = move_toward(_th_feed, 1.0 if m == "feed" else 0.0, delta / 0.15)


## 想事情的泡泡：跟煙霧同一種畫法（深色外框的圓全部先畫、再疊奶油色、左上亮面），往頭那邊拖兩個小圓圈；
## 裡面是點點（"..." 一顆一顆長到 "......"：Claude 在想）、燈泡（想通了）或紅色「?」（Claude 停下來問你）。
## 彈出來：小圓圈先冒、泡泡彈過頭一點再定住；平常上下浮一點點（bob）；燈泡亮的那下整顆鼓一下。
## 進場、退場、藏起來、「噗」一律用縮放，不用半透明（跟煙霧一樣：外框會透出來，整團變灰）。
## done_at（JuiceFx.think_done）：「噗」——很快鼓一下，然後散成一團一團小雲（各自有外框）往外、往上飄、縮到不見；不冒星星。
func _draw_think() -> void:
	var out := _fade()
	var k := _th_vis * out * out * (3.0 - 2.0 * out)   # stop()：縮掉
	if k <= 0.001:
		return
	var half: Vector2 = p.get("size", Vector2(34.0, 21.0))
	var pop_sec := maxf(float(p.get("pop_sec", 0.3)), 0.01)
	var tail_u := clampf(_th_pop / (pop_sec * 0.6), 0.0, 1.0)              # 小圓圈先冒
	var grow := _back_out(clampf((_th_pop - pop_sec * 0.25) / pop_sec, 0.0, 1.0))   # 泡泡跟著彈出來
	var bob := sin(TAU * t / maxf(float(p.get("bob_sec", 2.4)), 0.1)) * float(p.get("bob_px", 2.0))
	var c := Vector2(0.0, bob)
	var burst := 0.0
	var swell := 1.0 + 0.07 * sin(PI * clampf(_th_bulb_t / 0.25, 0.0, 1.0))   # 燈泡亮的那下鼓一下
	if p.has("done_at"):
		var du := clampf((t - float(p["done_at"])) / maxf(float(p.get("done_sec", 0.6)), 0.01), 0.0, 1.0)
		swell *= lerpf(1.0, float(p.get("done_swell", 1.12)), sin(minf(du / 0.2, 1.0) * PI / 2.0))
		burst = clampf((du - 0.2) / 0.8, 0.0, 1.0)
	var fly := 1.0 - (1.0 - burst) * (1.0 - burst)   # 噗：小雲往外飄（先快後慢）
	var gone := pow(1.0 - burst, 1.5)                # 小雲縮到不見
	# 小尾巴：從泡泡邊緣往頭那一點拖兩個小圓圈（一大一小）
	var head := c + Vector2(half.x * 1.4, half.y * 2.0)
	var cb: Callable = p.get("tail", Callable())
	if cb.is_valid():
		var hw: Vector2 = cb.call()
		head = hw - position
	var d := head - c
	if String(p.get("shape", "")) == "speak":
		_draw_speak(c, half, head, tail_u * k, grow * swell * k)
		return
	if d.length() > 1.0:
		var dir := d.normalized()
		var edge := c + dir * _ellipse_r(half, dir) * k
		for q in [[0.3, 0.3], [0.62, 0.18]]:
			var r: float = half.y * float(q[1]) * tail_u * k * gone
			var at: Vector2 = edge + (head - edge) * float(q[0]) + Vector2(0.0, -8.0 * fly)
			if r > 0.4:
				draw_circle(at, r + 2.0 * clampf(r / 4.0, 0.0, 1.0), CLOUD_LINE, true, -1.0, true)   # 外框跟著縮：縮到最小不會剩一顆黑點
				draw_circle(at, r, CLOUD_FILL, true, -1.0, true)
	var s := grow * swell * k
	if s <= 0.001 or gone <= 0.001:
		return
	var circles: Array = []
	for l in THINK_LOBES:
		var off: Vector2 = l[0] * half
		var r: float = float(l[1]) * half.y
		if burst > 0.0:
			off = off * (1.0 + 1.6 * fly) + off.normalized() * 8.0 * fly + Vector2(0.0, -10.0 * fly)
			r *= 0.85 * gone
		circles.append([c + off * s, r * s])
	if burst > 0.0:   # 噗：一團一團小雲各自畫外框；外框跟著縮，縮到最小不會剩一顆黑點
		for e in circles:
			var er: float = e[1]
			if er > 0.4:
				draw_circle(e[0], er + 2.0 * clampf(er / 4.0, 0.0, 1.0), CLOUD_LINE, true, -1.0, true)
				draw_circle(e[0], er, CLOUD_FILL, true, -1.0, true)
		return
	for e in circles:
		draw_circle(e[0], e[1] + 2.5, CLOUD_LINE, true, -1.0, true)
	for e in circles:
		draw_circle(e[0], e[1], CLOUD_FILL, true, -1.0, true)
	draw_circle(c + Vector2(-half.x * 0.45, -half.y * 0.45) * s, half.y * 0.2 * s, Color(1, 1, 1, 0.85), true, -1.0, true)
	_think_dots(c, s * _th_dots)
	_think_ask(c, s * _th_ask)
	_think_bulb(c, s * _th_bulb)
	_think_feed(c, s * _th_feed)


## 漫畫對話框（餓了，醒著的時候；2026-12-08 David）：一顆橢圓＋朝頭那邊的尖尾巴，外框、奶油色、亮面跟想事情的雲同一套。
## tail_k = 尾巴長出來多少、s = 整顆的縮放（彈出來、縮掉都用縮放）。
func _draw_speak(c: Vector2, half: Vector2, head: Vector2, tail_k: float, s: float) -> void:
	if s <= 0.001:
		return
	var body := PackedVector2Array()
	var rim := PackedVector2Array()
	for i in 40:
		var u := Vector2.from_angle(TAU * i / 40.0)
		body.append(c + u * half * s)
		rim.append(c + u * (half * s + Vector2(2.5, 2.5)))
	var d := head - c
	var tail := PackedVector2Array()
	if d.length() > 1.0 and tail_k > 0.01:
		var dir := d.normalized()
		var side := dir.orthogonal()
		var er := _ellipse_r(half, dir) * s
		var tip := c + dir * (er + minf(d.length() - er, half.y * 0.9) * tail_k * 0.8)
		var root := c + dir * er * 0.8
		var w := half.y * 0.34 * s
		tail = PackedVector2Array([root + side * w, tip + side * w * 0.5, root - side * w])   # 尖端偏一邊：漫畫那種歪歪的小尾巴
		if minf(d.length() - er, half.y * 0.9) > 2.0:
			var ring := tail.duplicate()
			ring.append(tail[0])
			draw_polyline(ring, CLOUD_LINE, 5.0, true)
			draw_circle(tail[1], 2.5, CLOUD_LINE, true, -1.0, true)
		else:
			tail = PackedVector2Array()
	draw_colored_polygon(rim, CLOUD_LINE)
	if tail.size() == 3:
		draw_colored_polygon(tail, CLOUD_FILL)
	draw_colored_polygon(body, CLOUD_FILL)
	draw_circle(c + Vector2(-half.x * 0.5, -half.y * 0.5) * s, half.y * 0.16 * s, Color(1, 1, 1, 0.85), true, -1.0, true)
	_think_feed(c, s * _th_feed)


## 餓了：一枚硬幣（雞吃的那種，正面那格）＋紅色「!」一跳一跳。s = 縮放（0 = 不畫）。
func _think_feed(c: Vector2, s: float) -> void:
	if s <= 0.01:
		return
	if tex != null:
		var frames := 4 if tex.get_width() >= tex.get_height() * 3 else 1
		var fw := tex.get_width() / float(frames)
		var px := float(p.get("coin_px", 26.0)) * s
		var at := c + Vector2(float(p.get("coin_x", -9.0)), 0.0) * s
		draw_texture_rect_region(tex, Rect2(at - Vector2(px, px) / 2.0, Vector2(px, px)), Rect2(0.0, 0.0, fw, float(tex.get_height())))
	var hop_sec := maxf(float(p.get("ask_hop_sec", 1.6)), 0.1)
	var ph := fposmod(t, hop_sec) / hop_sec
	var hop := sin(PI * ph / 0.2) * float(p.get("ask_hop_px", 4.0)) if ph < 0.2 else 0.0
	var col: Color = p.get("ask_color", Color("#E5483B"))
	var o := c + Vector2(float(p.get("bang_x", 13.0)), -hop) * s
	var top := o + Vector2(0.0, -9.5) * s
	var bot := o + Vector2(0.0, 2.0) * s
	var dot := o + Vector2(0.0, 9.0) * s
	for layer in [[CLOUD_LINE, 3.0], [col, 0.0]]:
		var lc: Color = layer[0]
		var w: float = 4.6 * s + float(layer[1])
		draw_line(top, bot, lc, w, true)
		draw_circle(top, w / 2.0, lc, true, -1.0, true)
		draw_circle(bot, w * 0.36, lc, true, -1.0, true)
		draw_circle(dot, 3.0 * s + float(layer[1]) / 2.0, lc, true, -1.0, true)


## 現在有幾個點（3–6；測試、審片看）。
func think_dot_count() -> int:
	var cyc := fposmod((t - _th_dots_from) / maxf(float(p.get("dot_step_sec", 0.45)), 0.05), 5.0)
	return mini(3 + int(cyc), 6)


## 點點：一顆一顆長出來 "..." → "...." → "....." → "......"（每 dot_step_sec 一顆，滿了停一下、多的縮回去，再從三顆開始）；
## 一排放得下 6 顆、從左邊開始排，已經在的點不會跟著挪。s = 縮放（0 = 不畫）。
func _think_dots(c: Vector2, s: float) -> void:
	if s <= 0.01:
		return
	var step := maxf(float(p.get("dot_step_sec", 0.45)), 0.05)
	var gap := float(p.get("dot_gap", 9.0)) * s
	var px := float(p.get("dot_px", 3.0)) * s
	var cyc := fposmod((t - _th_dots_from) / step, 5.0)   # 0–1 三顆、1–2 四顆、2–3 五顆、3–5 六顆
	var x0 := c.x - gap * 2.5
	for i in 6:
		var a := 1.0
		if i >= 3:
			a = _back_out(clampf((cyc - float(i - 2)) / 0.35, 0.0, 1.0))   # 第 4、5、6 顆在第 1、2、3 步彈出來
			if cyc > 4.6:
				a *= clampf((5.0 - cyc) / 0.4, 0.0, 1.0)   # 一輪結束：多出來的縮回去
		if a > 0.01:
			draw_circle(Vector2(x0 + gap * i, c.y), px * a, CLOUD_LINE, true, -1.0, true)


## 紅色「?」一跳一跳（Claude 停下來問你）：深色外框、彎鉤＋直槓＋一個點。s = 縮放（0 = 不畫）。
func _think_ask(c: Vector2, s: float) -> void:
	if s <= 0.01:
		return
	var hop_sec := maxf(float(p.get("ask_hop_sec", 1.6)), 0.1)
	var ph := fposmod(t, hop_sec) / hop_sec
	var hop := sin(PI * ph / 0.2) * float(p.get("ask_hop_px", 4.0)) if ph < 0.2 else 0.0
	var col: Color = p.get("ask_color", Color("#E5483B"))
	var o := c + Vector2(0.0, -hop) * s
	var hc := o + Vector2(0.0, -6.0) * s          # 彎鉤的圓心
	var hr := 5.2 * s
	var a0 := deg_to_rad(160.0)
	var a1 := deg_to_rad(450.0)                    # 從左下繞過頭頂、右邊，彎到正下方
	var hook_end := hc + Vector2.from_angle(a1) * hr
	var stem_bot := o + Vector2(0.0, 3.2) * s
	var dot := o + Vector2(0.0, 9.5) * s
	for layer in [[CLOUD_LINE, 3.0], [col, 0.0]]:
		var lc: Color = layer[0]
		var w: float = 4.2 * s + float(layer[1])
		draw_arc(hc, hr, a0, a1, 24, lc, w, true)
		draw_line(hook_end, stem_bot, lc, w, true)
		draw_circle(hc + Vector2.from_angle(a0) * hr, w / 2.0, lc, true, -1.0, true)
		draw_circle(stem_bot, w / 2.0, lc, true, -1.0, true)
		draw_circle(dot, 3.0 * s + float(layer[1]) / 2.0, lc, true, -1.0, true)


## 燈泡（想通了）：黃色玻璃球＋亮面、橘色燈絲、收窄的頸、灰色燈座兩道螺紋、深色尾端；亮的那下彈出來、五道光芒往外閃。
## 跟遊戲裡的東西一樣是深色外框（外框全部先畫、再填色）。s = 縮放（0 = 不畫）。
func _think_bulb(c: Vector2, s: float) -> void:
	if s <= 0.01:
		return
	var k := s * _back_out(clampf(_th_bulb_t / 0.22, 0.0, 1.0))
	if k <= 0.01:
		return
	var col: Color = p.get("bulb_color", Color("#FFD84D"))
	var g := c + Vector2(0.0, -4.0) * k   # 玻璃球中心
	var r := 7.5 * k
	var flash := sin(PI * clampf(_th_bulb_t / 0.4, 0.0, 1.0))
	for i in 5:
		var dir := Vector2.from_angle(deg_to_rad(-150.0 + 30.0 * i))
		var r0 := g + dir * (r + 2.5 * k)
		var r1 := r0 + dir * (3.0 + 2.5 * flash) * k
		draw_line(r0, r1, CLOUD_LINE, 3.4 * k, true)
		draw_line(r0, r1, BULB_RAY, 1.6 * k, true)
	var neck := PackedVector2Array([c + Vector2(-4.6, 0.5) * k, c + Vector2(4.6, 0.5) * k, c + Vector2(3.3, 6.5) * k, c + Vector2(-3.3, 6.5) * k])
	var base := PackedVector2Array([c + Vector2(-3.6, 6.0) * k, c + Vector2(3.6, 6.0) * k, c + Vector2(3.6, 11.0) * k, c + Vector2(-3.6, 11.0) * k])
	var tip := c + Vector2(0.0, 11.6) * k
	draw_circle(g, r + 1.6 * k, CLOUD_LINE, true, -1.0, true)
	for poly: PackedVector2Array in [neck, base]:
		var ring := poly.duplicate()
		ring.append(poly[0])
		draw_polyline(ring, CLOUD_LINE, 3.2 * k, true)
	draw_circle(tip, 3.6 * k, CLOUD_LINE, true, -1.0, true)
	draw_circle(tip, 2.0 * k, BULB_RIDGE, true, -1.0, true)
	draw_colored_polygon(base, BULB_BASE)
	draw_colored_polygon(neck, col)
	draw_circle(g, r, col, true, -1.0, true)
	for y in [7.7, 9.4]:
		draw_line(c + Vector2(-3.6, y) * k, c + Vector2(3.6, y) * k, BULB_RIDGE, 1.2 * k, true)
	draw_line(c + Vector2(-1.6, 5.6) * k, c + Vector2(-2.0, 2.0) * k, BULB_RIDGE, 1.0 * k, true)
	draw_line(c + Vector2(1.6, 5.6) * k, c + Vector2(2.0, 2.0) * k, BULB_RIDGE, 1.0 * k, true)
	var fil := PackedVector2Array()
	for q in [Vector2(-2.0, 2.0), Vector2(-1.2, -1.2), Vector2(0.0, 0.8), Vector2(1.2, -1.2), Vector2(2.0, 2.0)]:
		fil.append(c + q * k)
	draw_polyline(fil, BULB_FILAMENT, 1.3 * k, true)
	draw_circle(g + Vector2(-3.0, -3.0) * k, 1.9 * k, Color(1, 1, 1, 0.9), true, -1.0, true)
	draw_circle(g + Vector2(-4.6, 0.3) * k, 0.9 * k, Color(1, 1, 1, 0.9), true, -1.0, true)


## 橢圓（半寬、半高 half）中心往 dir 方向到邊緣多遠。
static func _ellipse_r(half: Vector2, dir: Vector2) -> float:
	var q := Vector2(dir.x / maxf(half.x, 0.01), dir.y / maxf(half.y, 0.01))
	return 1.0 / maxf(q.length(), 0.0001)


## 緩出、彈過頭一點再回來（0 → 1）。
static func _back_out(u: float) -> float:
	if u <= 0.0:
		return 0.0
	var v := u - 1.0
	return 1.0 + 2.70158 * v * v * v + 1.70158 * v * v

