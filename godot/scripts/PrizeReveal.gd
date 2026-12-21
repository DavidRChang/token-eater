class_name PrizeReveal
extends Node2D
## 新獎品的演出（Juice.PRIZE；2026-10-16 David：拿到新獎品要有自己的演出）：管一張 PrizeCard 從出現到飛走的整段時間軸。
## Main 建在 World 底下；特效走 JuiceFx（owner "prize"：跟雞的演出分開收）。座標都是 World。
##   off：改版前那張卡——正面朝上從蛋升起、光暈一閃一閃，hold_sec 秒後（或點一下）飛走。
##   D「揭曉」：背面朝上噴到舞台（雞的正上方）→ 光柱 → 抖、光暈閃（越稀有越久）→ 翻面 → 依稀有度慶祝 → 蓋章 → 停 → 飛走。數字見 Juice.PRIZE。
## 點卡 → dismiss()：還沒翻面就馬上翻（翻完只停 skip_hold 秒），翻了就馬上飛走。dismiss(true)：下一件來了，直接飛走。
## 飛去哪由 Main 給（target：每格回傳 World 座標；收藏頁看得到的飛進 ≡，看不到的照舊飛進雞）。卡飛到了本節點跟著自毀。

signal revealed   # 正面露出來（D 翻到側面那刻；off 一出來就是）
signal landed     # 卡飛到了、消失

const NEW_COLOR := Color("#E5483B")   # 「NEW」章（跟 ≡ 上的紅點同色）
const DUP_COLOR := Color("#D9A21B")   # 「×3」章

var card: PrizeCard
var fx: JuiceFx
var hen: Hen
var target: Callable          # () -> Vector2（World）
var p := {}                   # Juice.preset(cfg, "prize")
var r := {}                   # D：這張卡稀有度那一組
var _tw: Tween                # 時間軸：每一拍各自 set_delay 到絕對時間（平行）
var _phase := ""              # "intro"（還沒翻）／"shown"（翻了、停著）／"fly"
var _stage := Vector2.ZERO
var _rc := Color.WHITE        # 稀有度色
var _stamp := ""
var _revealed := false
var _skipped := false
var _big := false             # 傳說、神話：揭曉用大的那段音效


## item：獎品；from：蛋的位置（World，蛋底中心；合成的用不到）；via："egg" / "craft"；stamp："NEW"、"×3"（空 = 不蓋）；
## preset：Juice.preset(cfg, "prize")；back_tex：背面那顆蛋。
func start(item: Dictionary, prizes: PrizeTable, from: Vector2, via: String, stamp: String, preset: Dictionary, back_tex: Texture2D = null) -> void:
	p = preset
	var rarity := String(item.get("rarity", ""))
	_rc = prizes.rarity_color(rarity)
	_stamp = stamp
	_big = rarity in ["legendary", "mythic"]
	card = PrizeCard.new()
	add_child(card)
	card.landed.connect(_on_card_landed)
	card.flipped.connect(_on_flipped)
	_tw = create_tween().set_parallel(true)
	if String(p.get("style", "")) != "reveal":
		card.show_at(item, prizes, from)
		_phase = "shown"
		_reveal()
		Sfx.play("reveal_big" if _big else "reveal")
		_at(float(p.get("hold_sec", 3.0)), _fly)
		print("[prize] %s（off）" % item.get("id", "?"))
		return
	var sub: Variant = p.get(rarity)
	r = sub if sub is Dictionary else p.get("common", {})
	var cs := float(r.get("card_scale", 1.0))
	_stage = _stage_point(cs)
	card.build(item, prizes, false, back_tex, 0.55)
	_phase = "intro"
	var burst := float(p.get("burst_sec", 0.45))
	var land := burst
	if via == "craft":
		# 合成：材料那個稀有度色的光點從四面匯聚到舞台，卡片在那裡蹦出來
		var orb := float(p.get("craft_sec", 0.6))
		card.visible = false
		card.settle_at(_stage, 0.2)
		if fx:
			fx.converge(_stage, int(p.get("craft_orbs", 10)), 130.0, 0.6, orb, 22.0, "prize", Callable(), _input_color(prizes, rarity))
		_at(orb, _craft_pop.bind(cs))
		land = orb + 0.2
	else:
		card.burst_to(from, _stage, burst, float(p.get("arc_px", 70.0)), cs)
		if fx:
			fx.sparkles(Rect2(from - Vector2(24.0, 30.0), Vector2(48.0, 30.0)), 6, 14.0, 0.5)
	var shift := land - burst   # 合成多了匯聚那段：後面每一拍往後挪
	var flip_at := float(r.get("flip_at", 0.5)) + shift
	# 蓄力嗡嗡聲（2026-11-11 David：像 hum、把氣氛推到獎品）：從中間開始播，最高點剛好在翻面那刻
	Sfx.play("card_flip", 1.0, 0.0, flip_at)
	_at(land - 0.12, _beam)
	_at(land, _land.bind(flip_at - land))
	_at(flip_at, _flip)
	_at(flip_at + float(r.get("flip_sec", 0.3)) + float(r.get("hold_sec", 2.5)), _fly)
	print("[prize] %s（%s %s，%s）：%.1f 秒翻面" % [item.get("id", "?"), p.get("name", "D"), rarity, via, flip_at])


## 點卡（或預告片的 dismiss_card）：還沒翻就馬上翻；翻了就飛走。fast：下一件來了，整段跳過直接飛走。
func dismiss(fast := false) -> void:
	if _phase == "fly" or not is_instance_valid(card):
		return
	if fast or _phase == "shown" or _skipped:
		_fly()
		return
	_skipped = true
	if _tw:
		_tw.kill()
	_tw = create_tween().set_parallel(true)
	card.settle_at(_stage, float(r.get("card_scale", 1.0)))
	card.visible = true
	card.flip(0.2)
	Sfx.stop("card_flip")   # 點卡跳過：蓄力聲不等了，直接揭曉
	_at(0.2 + float(p.get("skip_hold", 1.2)), _fly)


func phase() -> String:
	return _phase


## 舞台：雞的正上方（2026-10-17 David）——卡片中心在她坐好時的頭頂（含帽子）上方 stage_rise px，每個稀有度一樣高
## （2026-10-17 第三輪：都跟合成那張一樣高；破殼時她正在跳、從蛋上掉下來，所以用坐好的位置算）；
## 上面不夠就盡量高（貼著視窗上緣）、左右夾在視窗內。雞藏著（待機畫面）或沒有雞就用 stage。
func _stage_point(cs: float) -> Vector2:
	var fallback: Vector2 = p.get("stage", Vector2(288.0, 200.0))
	if hen == null or not is_instance_valid(hen) or not hen.is_visible_in_tree():
		return fallback
	var y := hen.rest_top_world() - float(p.get("stage_rise", 72.0))
	var x := hen.visual_box_world().get_center().x
	# 夾在視窗內要算進：落定彈大 1.1、翻面彈大 1.12、抖 ±4 px、左上角砸下來的章（往上 18、往左 36 px）
	var reach := PrizeCard.CARD * cs / 2.0 * 1.12 + Vector2.ONE * (PrizeCard.GLOW_PAD + 4.0)
	return Vector2(clampf(x, reach.x + 36.0, JuiceFx.WINDOW.end.x - reach.x - 8.0), maxf(y, reach.y + 18.0))


func _at(t: float, cb: Callable) -> void:
	_tw.tween_callback(cb).set_delay(maxf(t, 0.0))


## 光柱：從卡底往上打（後層，雞與窩後面）。
func _beam() -> void:
	if fx == null:
		return
	var cs := float(r.get("card_scale", 1.0))
	var base := _stage + Vector2(0.0, PrizeCard.CARD.y * cs / 2.0 + 6.0)
	fx.beam(base, _rc.lightened(0.15), float(r.get("beam_w", 30.0)), 500.0, 0.12, float(r.get("beam_sec", 0.4)), 0.35,
		bool(r.get("side_beams", false)), bool(r.get("core", false)))


## 卡停到舞台：冒幾顆星；離翻面還有 wait 秒：抖、光暈閃、星星匯聚（照稀有度）。
func _land(wait: float) -> void:
	if fx:
		fx.sparkles(Rect2(_stage - Vector2(50.0, 30.0), Vector2(100.0, 60.0)), 4, 14.0, 0.5)
	var shake := float(r.get("shake_px", 0.0))
	var hz: Array = r.get("strobe_hz", [0.0, 0.0])
	if wait > 0.05 and (shake > 0.0 or float(hz[1]) > 0.0):
		card.anticipate(wait, shake, float(hz[0]), float(hz[1]))
	if int(r.get("gather", 0)) > 0 and fx and wait > 0.2:
		fx.converge(_stage, int(r.gather), 120.0, 1.0, wait, 14.0, "prize", Callable(), _rc.lightened(0.35))


func _flip() -> void:
	if _phase == "intro":
		card.flip(float(r.get("flip_sec", 0.3)), bool(r.get("slowmo", false)))


func _craft_pop(cs: float) -> void:
	card.pop_in(_stage, cs)
	if fx:
		fx.bloom(_stage, _rc, 90.0, 0.4, "prize")


## 正面露出來（翻面到側面那刻、或飛走時直接翻開）：D 照稀有度慶祝、蓋章。
func _on_flipped() -> void:
	_reveal()
	if _phase != "intro":
		return
	_phase = "shown"
	_celebrate()


func _reveal() -> void:
	if not _revealed:
		_revealed = true
		revealed.emit()


func _celebrate() -> void:
	var cs := float(r.get("card_scale", 1.0))
	var box := Rect2(_stage - PrizeCard.CARD * cs / 2.0, PrizeCard.CARD * cs)
	var hold := float(r.get("hold_sec", 2.5))
	card.flash(0.35)
	Sfx.play("reveal_big" if _big else "reveal")
	if fx:
		if bool(r.get("ring", false)):
			fx.ring(_stage, Color.WHITE, 170.0, 8.0, 0.6, 0.0, "prize")
			fx.bloom(_stage, _rc, 150.0, 0.6, "prize")
		var n := int(r.get("rays", 0))
		if n > 0:
			if int(r.get("ray_layers", 1)) >= 2:   # 神話：兩層反方向轉
				fx.rays(_stage, [_rc, Color("#FFF1B0")], n, 175.0, 0.2, hold - 0.4, 0.5, 18.0, "prize")
				fx.rays(_stage, [Color.WHITE, _rc], n, 120.0, 0.2, hold - 0.4, 0.5, -28.0, "prize", Callable(), PI / n, 5.0)
			else:
				fx.rays(_stage, [_rc, Color.WHITE], n, 150.0, 0.2, hold - 0.4, 0.5, 14.0, "prize")
		fx.sparkles(box.grow(10.0), int(r.get("sparkles", 0)), 16.0, 0.8)
		if int(r.get("glitter", 0)) > 0:   # 金粉飄下來會左右晃：離視窗左右邊各留 24 px
			var gx0 := maxf(_stage.x - 100.0, 24.0)
			var gx1 := minf(_stage.x + 100.0, JuiceFx.WINDOW.end.x - 24.0)
			fx.glitter(Rect2(gx0, _stage.y - 120.0, gx1 - gx0, 50.0), int(r.glitter), 12.0, 2.2, "prize")
		if int(r.get("confetti", 0)) > 0:
			fx.confetti(_stage + Vector2(0.0, -10.0), int(r.confetti), Vector2(0.5, -1.0), 60.0, 2.0, "prize")   # 舞台靠左：往右上噴
		if int(r.get("burst", 0)) > 0:
			fx.burst(_stage, int(r.burst), 150.0, 0.7, 18.0, "prize")
	if bool(r.get("shine", false)):
		card.shine(0.55, 0.15)
	if float(r.get("hen_hop", 0.0)) > 0.0 and hen != null and is_instance_valid(hen):
		hen.cheer(float(r.hen_hop))
	if _stamp != "":
		create_tween().tween_callback(_put_stamp).set_delay(float(p.get("stamp_delay", 0.3)))


func _put_stamp() -> void:
	if is_instance_valid(card):
		card.stamp(_stamp, NEW_COLOR if _stamp == "NEW" else DUP_COLOR)


func _fly() -> void:
	if _phase == "fly" or not is_instance_valid(card):
		return
	_phase = "fly"
	Sfx.stop("card_flip")   # 還沒翻就被下一件擠走（dismiss(true)）：蓄力聲一起收掉
	Sfx.play("card_fly")
	if _tw:
		_tw.kill()
	if fx:
		fx.stop_live("prize", 0.4)
	card.visible = true
	var to: Callable = target if target.is_valid() else func() -> Vector2: return Vector2(200.0, 520.0)
	card.fly_to(to, float(p.get("fly_sec", 0.55)))


func _on_card_landed() -> void:
	landed.emit()
	queue_free()


## 合成材料的稀有度色（比成品低一級；最低級就用自己的）。
static func _input_color(prizes: PrizeTable, rarity: String) -> Color:
	var keys: Array = prizes.rarities.keys()
	var i := keys.find(rarity)
	return prizes.rarity_color(String(keys[i - 1])) if i > 0 else prizes.rarity_color(rarity)
