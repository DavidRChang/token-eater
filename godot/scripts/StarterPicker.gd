class_name StarterPicker
extends Window
## First launch, step 2 (2026-12-13 David): "Choose a pet for eating Claude tokens" - right after the AgentPicker ("Which
## AI agents do you use?"). The player picks ONE pet for EACH AI agent they ticked, one after another in this same window:
## the title names the agent, the gold button says "Next (1/2)" until the last agent, then "Start with this one".
## One card per pet: picture + localized name ONLY. No personality, no hearts, no rarity, no tooltip:
## players find out each pet's personality by playing with it (PetBond). Do not add any of that here
## (tests/test_starter_pet.gd checks every text in this window).
## The Hen is the first card and is selected at the start of every agent's turn, so clicking the gold button is enough. The other cards are
## the built-in pets this build can hatch (eligible(): same rule as the Pets tab and the egg roll - thumbnail + rig pack
## there, and no "demo": false pets in the Demo). Custom pet packs are not listed (they are always unlocked anyway).
## The gold button on the last agent emits picked with every agent's pet; closing the window early = the card selected
## now for the agent on screen, the Hen for the agents not reached. Main unlocks each pet as a free starter
## (Inventory.grant_starter) and puts it on that agent's hens only.
## Look: same as the AgentPicker / Collection (DashUI.window_root: warm paper, ink text, gold main button).

signal picked(picks: Dictionary)   # agent (Accounts.SERVICES id) -> pet id: "" = Hen, else a prizes.json character id (char_*)

const HEN := ""                # the Hen's id in this window (same as Inventory equipped.character = "")
const FALLBACK_AGENTS := ["claude"]
const MIN_W := 440
const MAX_COLS := 5
const CARD := Vector2(112, 126)
const CARD_GAP := 10
const PIC := 76.0
const PIC_LOCKED := 68.0       # balanced with PIC (76) while leaving room for the 2-line golden-egg hint inside CARD
const PET_LOCKED := Color("#3c3a44")   # same silhouette fill as Dashboard.PET_LOCKED
const HEAD_H := 164            # title, subtitle, button and margins (everything but the cards)

var _cards := {}               # pet id -> Button
var _ticks := {}               # pet id -> PanelContainer (gold tick, top left)
var _locked := {}              # pet id -> true (non-common pets: silhouetted, unpickable, hatched from golden eggs)
var _sel := HEN
var _size := Vector2i(MIN_W, 0)
var _done := false
var _go: Button
var _title: Label
var _agents: Array = FALLBACK_AGENTS   # the agents to pick a pet for, in order
var _step := 0                 # which agent is on screen
var _pet_only := false         # Pet-Only Mode: the title names no agent
var _picks := {}               # agent -> pet id (every agent is in here from the start, as the Hen)


## The built-in pets a new player may start with, in catalog order (the Default Hen is not in this list: it is always
## offered). Same rule as the Pets tab / the egg roll: type = character, its thumbnail is there, its rig pack is there,
## and in the Demo only pets that can drop in the Demo (PrizeTable.in_demo).
static func eligible(prizes: PrizeTable, acc_dir := PrizeTable.ACCESSORY_DIR) -> Array:
	var out: Array = []
	if prizes == null or not prizes.valid:
		return out
	for item: Dictionary in prizes.items:
		if not PrizeTable.is_pet(item) or PrizeTable.is_custom(item) or not PrizeTable.in_demo(item):
			continue
		if DashUI.item_image(item, acc_dir) == "" or not PrizeTable.character_ready(PrizeTable.character_dir(item)):
			continue
		out.append(item)
	return out


## Non-common pets (e.g. Legendary Axolotl) are shown silhouetted and cannot be picked as a free starter.
static func is_locked(item: Dictionary) -> bool:
	return String(item.get("rarity", "common")) != "common"


## Cards per row for n cards: at most MAX_COLS, rows as even as they can be (12 -> 4 x 3, 5 -> 5 x 1, 6 -> 3 x 2).
static func columns(n: int) -> int:
	var rows := ceili(maxi(n, 1) / float(MAX_COLS))
	return ceili(maxi(n, 1) / float(rows))


## pets: eligible(); hen_dir: the Hen's rig folder (AppConfig.hen_dir; its Lv1 portrait is the first card);
## agents: the AI agents that get a pet, in order (Accounts.SERVICES ids; none = just Claude); pet_only: Pet-Only Mode.
func setup(pets: Array, hen_dir: String, acc_dir := PrizeTable.ACCESSORY_DIR, agents: Array = [], pet_only := false) -> void:
	_pet_only = pet_only
	_agents = FALLBACK_AGENTS.duplicate() if agents.is_empty() else agents.duplicate()
	for a in _agents:
		_picks[String(a)] = HEN
	var n := pets.size() + 1
	var cols := columns(n)
	var rows := ceili(n / float(cols))
	_size = Vector2i(maxi(MIN_W, cols * int(CARD.x) + (cols - 1) * CARD_GAP + 2 * DashUI.PAD),
		HEAD_H + rows * int(CARD.y) + (rows - 1) * CARD_GAP)
	var col := DashUI.window_root(self, "Token Eater", _size)
	close_requested.connect(_finish)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.add_child(DashUI.badge(44, 12, DashUI.icon(DashUI.ICON_EGG, DashUI.INK, "none", 22)))
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 2)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title = DashUI.label("", 21, DashUI.INK, 900)
	_title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # formatted with the agent's name (_show_step)
	_title.clip_text = true
	DashUI.shrink_to_fit(_title, 21, 14)
	titles.add_child(_title)
	var sub := DashUI.label("其他夥伴之後也能從金蛋孵出來", 13, DashUI.MUTED, 500)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titles.add_child(sub)
	head.add_child(titles)
	col.add_child(head)

	var grid := VBoxContainer.new()
	grid.add_theme_constant_override("separation", CARD_GAP)
	var cards: Array = [_card(HEN, Lang.hen_name(), DashUI.rig_portrait(hen_dir, 1), "", false)]
	for item: Dictionary in pets:
		var path := DashUI.item_image(item, acc_dir)
		var locked := is_locked(item)
		cards.append(_card(String(item.id), String(item.name), load(path) if path != "" and not locked else null, path, locked))
	var row: HBoxContainer = null
	for i in cards.size():   # one centred HBox per row: a short last row sits in the middle
		if i % cols == 0:
			row = HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_theme_constant_override("separation", CARD_GAP)
			grid.add_child(row)
		row.add_child(cards[i])
	col.add_child(grid)

	col.add_child(DashUI.spacer())
	_go = DashUI.button("", 18, 900, DashUI.primary_style(true, 14, 4))
	_go.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # "Next (1/2)" is formatted (_show_step)
	_go.custom_minimum_size = Vector2(0, 50)
	_go.pressed.connect(_next)
	col.add_child(_go)
	_show_step()


## This agent's turn: the title names it, the Hen is selected again, the button says how many agents are left.
func _show_step() -> void:
	_sel = HEN
	_title.text = Lang.t("挑一隻夥伴") if _pet_only else Lang.t("挑一隻吃 %s token 的夥伴") % Accounts.long_name(agent())
	_title.resized.emit()   # DashUI.shrink_to_fit only re-fits on a resize: a longer agent name needs smaller letters
	_go.text = Lang.t("就選這隻") if _step >= _agents.size() - 1 else Lang.t("下一步（%d/%d）") % [_step + 1, _agents.size()]
	for id in _cards:
		_show(id)


## One pet card = one button: picture, name, and a gold tick in the corner when it is the selected one.
## Locked (non-common) pets show a dark silhouette with a golden-egg hint and cannot be picked as a free starter.
func _card(id: String, pet_name: String, tex: Texture2D, img_path := "", locked := false) -> Button:
	var b := DashUI.button("", 13, 700, _card_style(false, locked))
	b.custom_minimum_size = CARD
	if locked:
		b.disabled = true
		b.mouse_default_cursor_shape = Control.CURSOR_ARROW
		_locked[id] = true
	else:
		b.pressed.connect(select.bind(id))
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 8
	col.offset_right = -8
	col.offset_top = 10 if locked else 12
	col.offset_bottom = -8 if locked else -10
	col.add_theme_constant_override("separation", 4 if locked else 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if locked:
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_child(DashUI.silhouette_pic(img_path, PIC_LOCKED, PET_LOCKED))
		var hint := DashUI.label("試著從金蛋孵出來吧！", 10, DashUI.MUTED, 700)
		hint.name = "LockedHint"
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.add_theme_constant_override("line_spacing", -2)
		col.add_child(hint)
	else:
		col.add_child(DashUI.tex_pic(tex, PIC))
		var name_l := DashUI.label(pet_name if id == HEN else Lang.t(pet_name), 13, DashUI.INK, 700)
		name_l.name = "PetName"
		name_l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # already translated (pet names are prizes.json keys)
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_l.clip_text = true
		name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		DashUI.shrink_to_fit(name_l, 13, 9)   # long English names (Inkbox Octopus, Terminal Bot)
		col.add_child(name_l)
	b.add_child(col)
	var tick := PanelContainer.new()
	tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tick.custom_minimum_size = Vector2(20, 20)
	tick.add_theme_stylebox_override("panel", DashUI.style(DashUI.GOLD, DashUI.INK, 10))
	tick.add_child(DashUI.icon_rect(DashUI.icon(DashUI.ICON_CHECK, DashUI.INK)))
	tick.position = Vector2(8, 8)   # top left, like the Pets tab tick (pets face right: that corner is clear)
	b.add_child(tick)
	_cards[id] = b
	_ticks[id] = tick
	return b


## Click a card: that pet is the selected one (exactly one is always selected). Locked pets cannot be picked.
func select(id: String) -> void:
	if _done or not _cards.has(id) or _locked.has(id):
		return
	_sel = id
	for k in _cards:
		_show(k)


## Selected: gold frame, pale gold fill, gold tick. Not selected: white, light frame. Locked: muted paper, no tick.
func _show(id: String) -> void:
	var locked := _locked.has(id)
	var on := not locked and id == _sel
	DashUI.restyle(_cards[id], _card_style(on, locked))
	(_ticks[id] as Control).visible = on


static func _card_style(on: bool, locked := false) -> StyleBoxFlat:
	if locked:
		return DashUI.style(Color("#F2EFE9"), DashUI.LINE, 16, 2)
	if on:
		return DashUI.style(Color("#FFF6DA"), DashUI.GOLD, 16, 3)
	return DashUI.style(Color.WHITE, DashUI.LINE, 16, 2)


## Open in the middle of that screen, scaled like the AgentPicker (shrinks to fit a small screen).
func open_on(screen: int, ui := 1.0) -> void:
	var usable := DisplayServer.screen_get_usable_rect(maxi(screen, 0))
	var s := UiScale.fit(_size, ui, usable)
	UiScale.apply_to_window(self, _size, s)
	position = usable.position + (usable.size - size) / 2
	show()
	grab_focus()


func selected() -> String:
	return _sel


## Ids on the cards, in the order shown ("" = Hen first).
func ids() -> Array:
	return _cards.keys()


## The agent whose pet is being picked now.
func agent() -> String:
	return String(_agents[mini(_step, _agents.size() - 1)])


func agents() -> Array:
	return _agents.duplicate()


## The gold button: the selected card is this agent's pet; on to the next agent, or done after the last one.
func _next() -> void:
	if _done:
		return
	_picks[agent()] = _sel
	if _step >= _agents.size() - 1:
		_finish()
		return
	_step += 1
	_show_step()


## Done (the gold button on the last agent, or closing the window early): the selected card goes to the agent on screen,
## the agents not reached keep the Hen.
func _finish() -> void:
	if _done:
		return
	_done = true
	_picks[agent()] = _sel
	picked.emit(_picks.duplicate())


## Open-source edition (v0.3.1): the last pick is in and Main makes the hens next. Every button goes off and the gold
## one says so, so the window never looks frozen while the other agents' hens spawn (Main._on_starter_picked).
func show_waking() -> void:
	for id in _cards:
		(_cards[id] as Button).disabled = true
	_go.disabled = true
	_go.text = Lang.t("正在叫醒你的夥伴…")


## Tests: press the button through every agent. choice: one pet id for all of them, or {agent: pet id} (others = Hen).
func pick_for_test(choice = HEN) -> void:
	while not _done:
		select(String(choice.get(agent(), HEN)) if choice is Dictionary else String(choice))
		_next()
