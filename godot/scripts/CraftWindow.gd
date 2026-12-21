class_name CraftWindow
extends Window
## 合成視窗（DESIGN §08「Dashboard」，2026-09-18）：獨立原生 OS 視窗 380×600，由 Dashboard 收藏頁的「合成」開在它旁邊。
## 純顯示：合成格裡放了什麼由 Dashboard 保管（pot），這裡只畫 craft_cost 格、規則列、計數與按鈕，點擊用訊號交回去。
## 點合成格 = 取回那件；「全部取回」清空；關視窗（× 或標題列 X）= 全部取回並關閉，由 Dashboard 處理。

signal take_requested(index: int)
signal clear_requested
signal craft_requested

const SIZE := Vector2i(380, 600)
const CELL_H := 56.0
const EN_EXTRA_H := 28   # 英文規則列換成四行，視窗高一點才放得下最下面的「合成」鈕（中文維持 600）
const TALL_LANGS := ["en", "ja"]   # 規則列會變四行的介面語言（2026-11-27 日文也是四行；韓文三行，600 放得下）

var _rule: Label
var _from: PanelContainer
var _to: PanelContainer
var _count: Label
var _clear: Button
var _cells: GridContainer
var _craft: Button
var _pics: Array = []   # 合成格裡每件的圖（TextureRect，依放入順序）：slot_icons 拿來算起飛點
var _ui := 1.0          # 顯示比例（Dashboard 給，跟它同一個）：整窗放大這麼多


func _init() -> void:
	_build()


## 整窗放大 s 倍（UiScale）：內容照 100% 的大小排版。Dashboard 開的時候給。
func set_ui_scale(s: float) -> void:
	_ui = s
	UiScale.apply_to_window(self, _base_size(), s)


## 100% 時的大小：英文的規則列換成四行，高一點（中文維持 600）。
func _base_size() -> Vector2i:
	return Vector2i(SIZE.x, SIZE.y + (EN_EXTRA_H if Lang.current() in TALL_LANGS else 0))


func _build() -> void:
	var col := DashUI.window_root(self, "合成", SIZE)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	header.add_child(DashUI.badge(36.0, 10, DashUI.icon(DashUI.ICON_STAR, DashUI.INK, "#FFF6DC", 18)))
	var title_l := DashUI.label("合成", 18, DashUI.INK, 700)
	title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_l)
	var close := DashUI.button("", 14, 400, DashUI.style(Color.WHITE, DashUI.LINE, 10))
	close.custom_minimum_size = Vector2(40, 40)
	close.tooltip_text = "關閉合成視窗"
	DashUI.button_content(close, DashUI.icon(DashUI.ICON_CLOSE), "", 1, 400)
	close.pressed.connect(close_requested.emit)
	header.add_child(close)
	col.add_child(header)

	# 規則列：說明 + 稀有度 → 下一級
	var rule := PanelContainer.new()
	rule.add_theme_stylebox_override("panel", DashUI.padded(DashUI.style(Color.WHITE, DashUI.LINE, 16), 14, 12))
	var rule_row := HBoxContainer.new()
	rule_row.add_theme_constant_override("separation", 10)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 2)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rule = DashUI.label("", 13, DashUI.INK, 700)
	var sub := DashUI.label("合成後隨機進階一級", 12, DashUI.MUTED)
	for l in [_rule, sub]:   # 英文比中文長：換行，不然整排把視窗撐寬、右邊的稀有度與「全部取回」被擠出去
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(l)
	rule_row.add_child(text)
	_from = _make_pill()
	rule_row.add_child(_from)
	var arrow := DashUI.icon_rect(DashUI.icon(DashUI.ICON_ARROW))
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rule_row.add_child(arrow)
	_to = _make_pill()
	rule_row.add_child(_to)
	rule.add_child(rule_row)
	col.add_child(rule)

	# n / cost + 全部取回
	var count_row := HBoxContainer.new()
	count_row.add_theme_constant_override("separation", 8)
	_count = DashUI.label("", 18, DashUI.INK, 700)
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count_row.add_child(_count)
	_clear = DashUI.button("全部取回", 12, 700, DashUI.padded(DashUI.style(Color.WHITE, DashUI.INK, 10), 12, 0))
	_clear.custom_minimum_size = Vector2(0, 32)
	_clear.pressed.connect(clear_requested.emit)
	count_row.add_child(_clear)
	col.add_child(count_row)

	_cells = GridContainer.new()
	_cells.columns = 2
	_cells.add_theme_constant_override("h_separation", 8)
	_cells.add_theme_constant_override("v_separation", 8)
	col.add_child(_cells)

	col.add_child(DashUI.spacer())

	_craft = DashUI.button("合成", 16, 900, DashUI.primary_style(true, 14, 4))
	_craft.custom_minimum_size = Vector2(0, 52)
	_craft.pressed.connect(craft_requested.emit)
	col.add_child(_craft)


func _make_pill() -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_child(DashUI.label("—", 12, DashUI.MUTED, 700))
	return p


func _set_pill(pill: PanelContainer, prizes: PrizeTable, rarity: String) -> void:
	var l: Label = pill.get_child(0)
	var bg := DashUI.UNOWNED
	var fg := DashUI.MUTED
	if rarity != "":
		var c := prizes.rarity_color(rarity)
		bg = c.lerp(Color.WHITE, 0.8)
		fg = c.darkened(0.4)
	l.text = prizes.rarity_name(rarity) if rarity != "" else "—"
	l.add_theme_color_override("font_color", fg)
	pill.add_theme_stylebox_override("panel", DashUI.padded(DashUI.style(bg, Color.TRANSPARENT, 8, 0), 10, 4))


## pot = 合成格裡的物品 id（依放入順序，≤ cost）；acc_dir = 配件圖資料夾（格子裡放跟收藏頁同一張圖）；
## locked = 收藏頁鎖著的字（合成中、變身中；空 = 沒鎖）：按鈕寫那句、不能按。
func refresh(pot: Array, prizes: PrizeTable, acc_dir := "", locked := "") -> void:
	if min_size != Vector2i((Vector2(_base_size()) * _ui).round()):   # 換語言後下一次刷新就調好
		UiScale.apply_to_window(self, _base_size(), _ui)
	var cost := prizes.craft_cost
	var rarity := prizes.rarity_of(pot[0]) if not pot.is_empty() else ""
	_rule.text = Lang.t("放入 %d 件同稀有度的物品") % cost
	_set_pill(_from, prizes, rarity)
	_set_pill(_to, prizes, prizes.next_rarity(rarity))
	_count.text = "%d / %d" % [pot.size(), cost]
	_clear.disabled = pot.is_empty()
	DashUI.restyle(_clear, DashUI.padded(DashUI.style(Color.WHITE, DashUI.LINE if pot.is_empty() else DashUI.INK, 10), 12, 0),
		DashUI.FAINT if pot.is_empty() else DashUI.INK)

	DashUI.clear(_cells)
	_pics.clear()
	for k in cost:
		_cells.add_child(_make_cell(k, prizes.by_id.get(pot[k], {}) if k < pot.size() else {}, prizes, acc_dir))

	var full := pot.size() >= cost
	_craft.text = locked if locked != "" else ("合成" if full else Lang.t("合成（還差 %d 件）") % (cost - pot.size()))
	DashUI.set_primary(_craft, full and locked == "", 14, 4)


## 一格：放了東西 = 白底稀有度框（跟收藏頁一樣粗，傳說、神話一樣會發光）+ 那張配件圖 + 名稱（點擊取回）；空的 = 淡底 + 格號。
## 2026-10-18 David：原本放的是物品色塊，螺旋槳小帽（普通、灰框）配一塊藍色，看起來像稀有度不對——改放跟收藏頁同一張圖。
func _make_cell(index: int, item: Dictionary, prizes: PrizeTable, acc_dir: String) -> Button:
	var filled := not item.is_empty()
	var rarity := String(item.get("rarity", ""))
	var rc := prizes.rarity_color(rarity)
	var sb := DashUI.rarity_style(rc, rarity, 12) if filled else DashUI.style(DashUI.EMPTY, DashUI.DASH, 12)
	var b := DashUI.button("" if filled else str(index + 1), 13, 400, sb, DashUI.INK if filled else DashUI.FAINT)
	b.custom_minimum_size = Vector2(0, CELL_H)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.disabled = not filled
	if not filled:
		return b
	b.tooltip_text = Lang.t("%s，點擊取回") % Lang.t(item.name)
	b.pressed.connect(take_requested.emit.bind(index))
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10
	row.offset_right = -10
	row.offset_top = 6
	row.offset_bottom = -6
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var path := DashUI.item_image(item, acc_dir)
	if path != "":
		var pic := DashUI.item_pic(path, 40)
		pic.custom_minimum_size = Vector2(44, 40)
		pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(pic)
		_pics.append(pic)
	else:
		row.add_child(DashUI.swatch(PrizeTable.item_color(item), 32.0, 8))   # 沒圖的（收藏頁不列，照理放不進來）
		_pics.append(null)
	var name_l := DashUI.clip_label(Lang.t(String(item.name)), 12, DashUI.INK, 500)
	DashUI.shrink_to_fit(name_l, 12)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(name_l)
	b.add_child(row)
	var shine := DashUI.rarity_fx(rarity, rc, 12, true, index * 0.37)
	if shine:
		b.add_child(shine)
	return b


## 合成格裡每件的圖現在畫在螢幕哪裡（依放入順序）：[{rect: Rect2（螢幕 px）, tex: Texture2D}]。
## 按「合成」那刻 Dashboard 先問一次，十件材料從這裡起飛（CraftFlight）。沒圖的那件 tex = null。
func slot_icons() -> Array:
	var out: Array = []
	for pic in _pics:
		if pic == null or not is_instance_valid(pic):
			out.append({"rect": Rect2(Vector2(position) + Vector2(size) / 2.0, Vector2(40, 40) * _ui), "tex": null})
			continue
		out.append({"rect": DashUI.pic_screen_rect(pic), "tex": pic.texture})
	return out
