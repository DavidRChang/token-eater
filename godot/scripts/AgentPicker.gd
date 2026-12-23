class_name AgentPicker
extends Window
## 第一次開遊戲先問「你用哪幾個 AI？」（2026-12-04 David：「Let new players choose which AI agents they are using before entering the game」、
## 「It should be like a new player tutorial. Pick it for the first launch. Can go to settings to toggle if they change their habits later.」）。
## 一家一張卡：那家顏色的小雞（Accounts.feather）、名字、這台電腦找不找得到；點卡片勾／取消。找得到的先勾好，
## 大多數人只要按「開始」。至少要勾一家才能開始。按「開始」（或關掉視窗 = 照目前勾的）發 picked，Main 存進 cfg.agents、放雞出來。
## 外觀同收藏／設定（DashUI.window_root：米色底、墨色字、金色主按鈕）。
## Nothing found on this computer: one more card at the bottom, ticked from the start instead ("I haven't installed an AI agent yet,
## I just want a cute pet" = Pet-Only Mode). While it is ticked the agent cards are unticked and locked.

signal picked(choice: Dictionary)   # Accounts.services() 每一家 → true／false；＋ PET_ONLY → true／false when that card is shown

const PET_ONLY := "pet_only"   # the key of the Pet-Only card in choice()

const W := 440
const TILE_H := 84
const TILE_GAP := 10
const HEAD_H := 196            # 標題、說明、開始鈕、邊距加起來（卡片以外）
const PIC := 76.0              # 卡片左邊那隻雞的框
const NAMES := {"claude": "Claude Code", "codex": "Codex", "grok": "Grok Build", "antigravity": "Antigravity"}   # 卡片上寫產品名（設定頁寫 Claude／Codex／Grok Build／Antigravity，血條照舊短的）

var _on := {}                  # service -> bool
var _tiles := {}               # service -> Button
var _checks := {}              # service -> PanelContainer（右邊的勾勾框）
var _start: Button
var _size := Vector2i(W, 0)
var _done := false
var _bubble: PanelContainer   # 滑過名字旁的 ⓘ 冒的小氣泡（第一次用才做）


## services：要列哪幾家（Accounts.services()）；found：service -> 這台電腦找得到嗎；hen_dir：雞的切件骨架（Hen.rig_dir；"" = 不畫雞）。
## current：已經選過的（--agent-picker 預覽、設定改過）service -> bool；沒有的照 found。An agent ticked there also keeps the Pet-Only card unticked.
## offer_pet_only: may the Pet-Only card come out when nothing was found.
func setup(services: Array, found: Dictionary, hen_dir: String, current := {}, offer_pet_only := true) -> void:
	var pet_card := offer_pet_only and not services.any(func(s) -> bool: return bool(found.get(s, false)))
	var cards := services.size() + int(pet_card)
	_size = Vector2i(W, HEAD_H + cards * TILE_H + maxi(cards - 1, 0) * TILE_GAP)
	for s in services:
		if current.has(s):
			_on[s] = bool(current[s])
		else:
			_on[s] = bool(found.get(s, false))
	if not true in _on.values():
		_on[PET_ONLY if pet_card else services[0]] = true
	if pet_card and not _on.has(PET_ONLY):
		_on[PET_ONLY] = false
	var col := DashUI.window_root(self, "Token Eater", _size)
	close_requested.connect(_finish)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.add_child(DashUI.badge(44, 12, DashUI.icon(DashUI.ICON_EGG, DashUI.INK, "none", 22)))
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 2)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_child(DashUI.label("你用哪幾個 AI？", 21, DashUI.INK, 900))
	var sub := DashUI.label("每個 AI 一隻雞。之後可以在設定裡改。", 13, DashUI.MUTED, 500)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titles.add_child(sub)
	head.add_child(titles)
	col.add_child(head)

	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", TILE_GAP)
	for s in services:
		list.add_child(_tile(String(s), bool(found.get(s, false)), hen_dir))
	if pet_card:
		list.add_child(_tile(PET_ONLY, false, hen_dir))
	col.add_child(list)

	col.add_child(DashUI.spacer())
	_start = DashUI.button("開始", 18, 900, DashUI.primary_style(true, 14, 4))
	_start.custom_minimum_size = Vector2(0, 50)
	_start.pressed.connect(_finish)
	col.add_child(_start)
	for s in _on:
		_show(s)


## 一家一張卡：整張是一顆按鈕（點哪裡都勾／取消），裡面左邊小雞、中間名字＋找不找得到、右邊勾勾框。
func _tile(s: String, is_found: bool, hen_dir: String) -> Button:
	var b := DashUI.button("", 13, 700, _tile_style(true))
	b.custom_minimum_size = Vector2(0, TILE_H)   # 不用 toggle_mode：按下去那格會一直是深一階的 pressed 底；勾沒勾自己記在 _on
	b.pressed.connect(func() -> void: _tick(s, not _on[s]))
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10
	row.offset_right = -16
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic := Control.new()   # OutfitPreview 固定 104：縮進 PIC 的框（不歸容器排，scale 才有效）
	pic.custom_minimum_size = Vector2(PIC, PIC)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if hen_dir != "":
		var hen := OutfitPreview.new()
		hen.scale = Vector2.ONE * PIC / OutfitPreview.SIZE.x
		pic.add_child(hen)
		var look := {"dir": hen_dir, "level": 1, "acc": {}}
		if s != PET_ONLY:
			look["feather"] = Accounts.feather(s, 0)   # Pet-Only: the plain white hen
		hen.show_look(look)
	row.add_child(pic)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 2)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pet_only := s == PET_ONLY
	var name_l := DashUI.label("我還沒裝 AI agent，只想養一隻可愛的寵物" if pet_only else String(NAMES.get(s, s)), 15 if pet_only else 18, DashUI.INK, 900)
	if pet_only:
		name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		name_l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # 產品名不翻
	var tip := String(Accounts.TIPS.get(s, ""))
	if tip == "":
		text.add_child(name_l)
	else:   # 「Grok Build ⓘ」（2026-12-08 David：不是 X 上的 Grok）
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 6)
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(name_l)
		head.add_child(_info_btn(tip))
		text.add_child(head)
	if not pet_only:
		text.add_child(DashUI.label("這台電腦找到了" if is_found else "這台電腦還沒找到", 13, DashUI.GREEN if is_found else DashUI.MUTED, 600))
	row.add_child(text)
	var check := PanelContainer.new()
	check.custom_minimum_size = Vector2(30, 30)
	check.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	check.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tick := DashUI.icon_rect(DashUI.icon(DashUI.ICON_CHECK.replace('width="10" height="10"', 'width="18" height="18"'), DashUI.INK))
	tick.name = "Tick"
	check.add_child(tick)
	row.add_child(check)
	b.add_child(row)
	_tiles[s] = b
	_checks[s] = check
	return b


## 小「i」圓鈕（ⓘ，同設定頁那顆）：滑過去或按下去，上面冒墨色小氣泡。按它不會勾／取消那張卡（它自己接滑鼠）。
func _info_btn(tip: String) -> Button:
	var b := DashUI.button("i", 11, 900, DashUI.style(Color.WHITE, DashUI.MUTED, 9))
	b.custom_minimum_size = Vector2(18, 18)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	DashUI.restyle(b, DashUI.style(Color.WHITE, DashUI.MUTED, 9), DashUI.MUTED)
	b.mouse_entered.connect(_show_bubble.bind(b, tip))
	b.mouse_exited.connect(_hide_bubble)
	b.pressed.connect(_show_bubble.bind(b, tip))
	return b


## 墨色小氣泡擺在 anchor 正上方、水平置中，超出視窗就往內推（同 Dashboard._show_bubble）。
func _show_bubble(anchor: Control, tip: String) -> void:
	if _bubble == null:
		_bubble = PanelContainer.new()
		_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bubble.z_index = 10
		_bubble.add_theme_stylebox_override("panel", DashUI.padded(DashUI.style(DashUI.INK, DashUI.INK, 8, 0), 10, 6))
		var l := DashUI.label("", 12, Color.WHITE, 700)
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # 放進去的已經翻好、斷好行
		_bubble.add_child(l)
		add_child(_bubble)
	var label: Label = _bubble.get_child(0)
	var view := get_visible_rect().size
	label.text = Dashboard._wrap_text(Lang.t(tip), label.get_theme_font("font"), label.get_theme_font_size("font_size"), minf(Dashboard.BUBBLE_MAX_W, view.x - 36.0))
	_bubble.visible = true
	_bubble.reset_size()
	var r := anchor.get_global_rect()
	var y := r.position.y - _bubble.size.y - 6.0
	if y < 4.0:
		y = r.end.y + 6.0
	_bubble.position = Vector2(clampf(r.get_center().x - _bubble.size.x / 2.0, 8.0, view.x - 8.0 - _bubble.size.x), y)


func _hide_bubble() -> void:
	if _bubble != null:
		_bubble.visible = false


## Tick / untick one card. Pet-Only ticked: every agent card is unticked and locked; unticked: they can be picked again.
func _tick(s: String, on: bool) -> void:
	_on[s] = on
	if s == PET_ONLY:
		for other in _on:
			if other != PET_ONLY and on:
				_on[other] = false
			_show(other)
	else:
		_show(s)


## 勾了：金框、淡金底、金色勾勾框打勾；沒勾：白底淡框、空的勾勾框、雞淡一點。開始鈕：一家都沒勾就不能按。
func _show(s: String) -> void:
	var on: bool = _on[s]
	var b: Button = _tiles[s]
	DashUI.restyle(b, _tile_style(on))
	b.disabled = s != PET_ONLY and bool(_on.get(PET_ONLY, false))   # locked by the Pet-Only card
	b.modulate.a = 0.6 if b.disabled else 1.0
	var check: PanelContainer = _checks[s]
	check.add_theme_stylebox_override("panel", DashUI.style(DashUI.GOLD if on else Color.WHITE, DashUI.INK if on else DashUI.DASH, 8))
	check.get_node("Tick").visible = on
	for c in check.get_parent().get_children():
		if c != check:
			c.modulate.a = 1.0 if on else 0.55
	if _start != null:
		DashUI.set_primary(_start, true in _on.values(), 14, 4)


static func _tile_style(on: bool) -> StyleBoxFlat:
	if on:
		return DashUI.style(Color("#FFF6DA"), DashUI.GOLD, 16, 3)
	return DashUI.style(Color.WHITE, DashUI.LINE, 16, 2)


## 打開：在 screen 那個螢幕正中間，照電腦的顯示比例放大（同收藏頁，螢幕放不下就縮到放得下）。
func open_on(screen: int, ui := 1.0) -> void:
	var usable := DisplayServer.screen_get_usable_rect(maxi(screen, 0))
	var s := UiScale.fit(_size, ui, usable)
	UiScale.apply_to_window(self, _size, s)
	position = usable.position + (usable.size - size) / 2
	show()
	grab_focus()


func choice() -> Dictionary:
	return _on.duplicate()


## 按「開始」或關掉視窗：照目前勾的（一家都沒勾的時候開始鈕不能按；關視窗就照找得到的那幾家，setup 時先勾好的）。
func _finish() -> void:
	if _done or not true in _on.values():
		return   # 一家都沒勾：開始鈕不能按，關視窗也不收（選一家再走）
	_done = true
	picked.emit(choice())


## 測試用：照 choice 勾好、按「開始」。
func pick_for_test(choice_in: Dictionary) -> void:
	for s in choice_in:
		if _on.has(s):
			_tick(s, bool(choice_in[s]))
	_finish()
