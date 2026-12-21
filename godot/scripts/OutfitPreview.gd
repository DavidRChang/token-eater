class_name OutfitPreview
extends Control
## 收藏頁的試穿預覽（2026-10-17 David：雞身上的試穿鬼影讓變身不夠戲劇化，改成收藏頁裡一個小小的預覽）：
## 一隻小雞（跟主視窗同一套切件骨架、同一級、同一個角色）穿著試穿的那套，輕輕呼吸。主視窗的雞照舊穿著原本的，按「穿上」才變身。
## Main 給 look：{dir, level, acc: {slot: {tex, placement}}, tint}（dir 空 = 畫不出切件骨架，整塊藏起來）。
## 先用兩倍大小畫進 SubViewport 再縮一半顯示：rig 的圖沒有 mipmap，直接縮到四成邊緣會鋸齒。

const SIZE := Vector2(104.0, 104.0)
const SS := 2.0               # SubViewport 畫幾倍大
const FILL := 0.86            # 雞（含帽子）佔框的幾成
const BREATH := 1.025         # 呼吸：高度最多脹幾成
const BREATH_SEC := 1.6

var _vp: SubViewport
var _holder: Node2D           # 腳底中心；縮放、呼吸都動它
var _rig: HenRig
var _dir := ""
var _base := Vector2.ONE
var _breath: Tween


func _init() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.size = Vector2i(SIZE * SS)
	_vp.transparent_bg = true
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_holder = Node2D.new()
	_vp.add_child(_holder)
	var view := TextureRect.new()
	view.texture = _vp.get_texture()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	view.size = SIZE
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view)


## 換一套：同一個角色只換等級、配件、染色（rig 不重建）；換了角色才重建。
func show_look(look: Dictionary) -> void:
	var dir := String(look.get("dir", ""))
	if dir == "":
		_hide_rig()
		return
	if _rig == null or dir != _dir:
		if _rig:
			_rig.queue_free()
		_rig = HenRig.new()
		_holder.add_child(_rig)
		if not _rig.setup(null, dir, Hen.CELL):
			_rig.queue_free()
			_rig = null
			_hide_rig()
			return
		_dir = dir
	visible = true
	var lv := int(look.get("level", 1))
	_rig.set_level(lv)
	var acc: Dictionary = look.get("acc", {})
	for slot in HenRig.SLOTS:
		var a: Dictionary = acc.get(slot, {})
		if a.is_empty():
			_rig.set_accessory(slot, null)
		else:
			_rig.set_accessory(slot, a.tex, a.get("placement", {}))
	_rig.modulate = look.get("tint", Color.WHITE)
	_rig.set_feather(look.get("feather", Color(0, 0, 0, 0)))   # 選擇畫面那幾隻：每家自己的羽毛色（Accounts.feather）；收藏頁的不給 = 原色
	_fit(lv)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_breathe()


func _hide_rig() -> void:
	visible = false
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _breath:
		_breath.kill()


## 把雞（身體＋頭＋帽子）縮放置中到框裡。
func _fit(lv: int) -> void:
	var box := _rig.content_box(lv)
	var room := SIZE * SS * FILL
	var k := minf(room.x / maxf(box.size.x, 1.0), room.y / maxf(box.size.y, 1.0))
	_base = Vector2.ONE * k
	_holder.scale = _base
	_holder.position = SIZE * SS / 2.0 - box.get_center() * k


## 呼吸：以腳底為準微微變高（跟主視窗的雞一樣不會整隻上下飄）。
func _breathe() -> void:
	if _breath:
		_breath.kill()
	_breath = create_tween().set_loops()
	_breath.tween_property(_holder, "scale", Vector2(_base.x, _base.y * BREATH), BREATH_SEC / 2.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_breath.tween_property(_holder, "scale", _base, BREATH_SEC / 2.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
