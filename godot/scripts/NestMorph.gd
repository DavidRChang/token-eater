class_name NestMorph
extends RefCounted
## 換位置走到一半，窩「噗」一下變成走過來那隻的家（2026-12-11 David 選 #1 Mid-Walk "Poof" Morph）。
## 以前窩不動、雞走過去，坐下那一刻（_apply_rank）窩才突然換圖：小綿羊走向草窩，一坐下草窩跳成雛菊草地。
## 現在雞一站起來（HenWalkSwap.STAND_SEC），新主人的家跟現在不一樣的那個窩就：
##   壓扁進地板（SQUASH_SEC）→ 一團煙＋幾顆星、換圖 → 彈回來過頭一點（RISE_SEC）。
## 一共 TOTAL 秒，新主人開始坐下（STAND_SEC + WALK_SEC）之前早就站穩了。兩隻的家一樣（兩隻母雞）就完全不動。
## Main 跟 CoopHen 各有一個（morph_nest_to / end_nest_morph）；窩的 position = 窩底中心，所以只改 scale 就是往地板壓。
## 演的時候窩畫的是「別人的家」：stop() 之後窩的主人一定要自己再 _apply_nest_textures() 一次（end_nest_morph 會做）——
## 走完之後視窗可能換人跟（主視窗）、也可能整個視窗搬走（旁邊兩隻互換），窩要回到它那隻真正的家。

const SQUASH_SEC := 0.12
const RISE_SEC := 0.20
const TOTAL := SQUASH_SEC + RISE_SEC
const FLAT := Vector2(1.18, 0.02)   # 壓到最扁：x 乘多少、y 直接變多少
const PUFF_UP := 14.0                # 煙從窩底往上幾 px 冒出來（World px）
const SPARK_BOX := Vector2(150.0, 44.0)   # 星星閃的範圍（窩 192×96 的上半）

var _nest: Sprite2D
var _front: Sprite2D
var _front_y: int
var _base := Vector2.ONE   # 開始演之前窩的 scale
var _flat := Vector2.ONE   # 壓到最扁的 scale
var _home := {}            # 要變成的家（home_of）
var _fx: JuiceFx
var _t := 0.0              # 演到第幾秒（走路的時鐘：Main 每幀 step()）
var _live := false         # 還沒演完
var _dirty := false        # 演過、還沒 stop()：scale 或圖可能不是窩自己的
var _swapped := false


func _init(nest: Sprite2D, front: Sprite2D, front_y: int) -> void:
	_nest = nest
	_front = front
	_front_y = front_y


## 這隻的家：{"nest": nest.png, "front": nest_front.png（沒有 = null）}——照牠現在的角色包（Hen.texture_for：角色包 → 雞）。
static func home_of(h: Hen) -> Dictionary:
	return {"nest": h.texture_for("nest.png"), "front": h.texture_for("nest_front.png", false)}


## 兩個家是不是同一個（同一張 nest.png、同一張 nest_front.png；load() 同路徑回同一個 Texture2D）。
static func same(a: Dictionary, b: Dictionary) -> bool:
	return a.get("nest") == b.get("nest") and a.get("front") == b.get("front")


## 把 home 畫到窩跟窩前緣（Main / CoopHen 的 _apply_nest_textures 共用）。位置、縮放不動。
## 沒有前緣圖：從第 front_y 列往下整塊再畫一次。
static func apply(nest: Sprite2D, front: Sprite2D, home: Dictionary, front_y: int) -> void:
	nest.texture = home.get("nest")
	var front_tex: Texture2D = home.get("front")
	if front_tex:
		front.texture = front_tex
		front.region_enabled = false
		front.offset = nest.offset
	else:
		front.texture = nest.texture
		front.region_enabled = true
		front.region_rect = Rect2(0, front_y * Hen.K, 128 * Hen.K, (64 - front_y) * Hen.K)
		front.offset = nest.offset + Vector2(0, front_y * Hen.K)


## 開始演：壓扁 → 噗、換成 home → 彈回來。fx = 那個視窗的 JuiceFx（null = 不放煙）。
## 不自己跑：Main 每幀照走路的時鐘叫 step()（HenWalkSwap 卡頓那幀只算 0.05 秒，窩跟雞才不會對不上；審圖停格時窩也跟著停）。
## 曲線用 Tween 的（Tween.interpolate_value）：壓扁 TRANS_QUAD / EASE_IN，彈回來 TRANS_BACK / EASE_OUT。
func start(home: Dictionary, fx: JuiceFx) -> void:
	stop()
	_base = _nest.scale
	_flat = Vector2(_base.x * FLAT.x, FLAT.y)
	_home = home
	_fx = fx
	_t = 0.0
	_dirty = true
	_swapped = false
	_live = true


## 往前演 delta 秒（沒在演就什麼都不做）。
func step(delta: float) -> void:
	if not _live:
		return
	_t += maxf(delta, 0.0)
	if _t >= SQUASH_SEC and not _swapped:
		_swap()
	if _t < SQUASH_SEC:
		_set_scale(Tween.interpolate_value(_base, _flat - _base, _t, SQUASH_SEC, Tween.TRANS_QUAD, Tween.EASE_IN))
	elif _t < TOTAL:
		_set_scale(Tween.interpolate_value(_flat, _base - _flat, _t - SQUASH_SEC, RISE_SEC, Tween.TRANS_BACK, Tween.EASE_OUT))
	else:
		_set_scale(_base)
		_live = false


## 還在動（壓扁或彈回來）。
func running() -> bool:
	return _live


## 演過、還沒收（stop()）。
func dirty() -> bool:
	return _dirty


## 已經換成新的家了。
func swapped() -> bool:
	return _swapped


## 收掉：scale 馬上回原樣。回 true = 剛剛演過，窩的主人要自己把圖換回真正的家。
func stop() -> bool:
	_live = false
	_home = {}
	_fx = null
	if not _dirty:
		return false
	_dirty = false
	_swapped = false
	_set_scale(_base)
	return true


func _set_scale(s: Vector2) -> void:
	_nest.scale = s
	_front.scale = s
	_front.position = _nest.position


func _swap() -> void:
	apply(_nest, _front, _home, _front_y)
	_swapped = true
	if is_instance_valid(_fx):
		_fx.poof(_nest.position + Vector2(0.0, -PUFF_UP), 6, 24.0, 0.45)   # 同雞落地那團煙的大小
		_fx.sparkles(Rect2(_nest.position + Vector2(-SPARK_BOX.x / 2.0, -PUFF_UP - SPARK_BOX.y), SPARK_BOX), 4, 12.0, 0.5)
