class_name PetQuips
extends PanelContainer
## Milestone quips (2026-12-12): the pet says one short line in a small white bubble above its head on four moments:
##   combo   the combo counter reaches ×25, ×50 or ×100 (on_combo; Main / CoopHen connect ComboCounter.milestone)
##   think   the agent was busy for LONG_THINK_SEC or more and is now idle (watched here, every frame)
##   lv4     the pet grows to Lv4 on screen and its level-up show is over (watched here; a pet that is already Lv4
##           when the game starts says nothing)
##   feast   a feast starts: this pet's agent has 2+ parallel sessions (Main / CoopHen call say("feast") on that pet)
## Rules: one line at a time, shown SHOW_SEC then faded out; at least COOLDOWN_SEC between two lines; never while the
## pet is asleep / napping / hidden, and never while the agent is waiting for the player ("?"): a line that is up when
## the "?" appears or the pet falls asleep is taken down at once. Settings "Pet quips" (AppConfig.quips_enabled) turns
## all of it off. The bubble ignores the mouse.
## Personality lines (2026-12-13, PetBond): CARE holds 3 lines for each of the 11 personalities x 3 heart bands
## (low 0-3 hearts: the surface persona; mid 4-7: warming up, noticing your habits; high 8-10: the heartfelt side).
##   care      the player petted the pet (Hen.petted): a line of its personality at its current hearts, same cooldown
##   heart_up  the pet reached a new whole heart (Hen.heart_up): a line of the new band, at once (no cooldown)
## The Chinese lines are the translation keys (Lang.gd); English / Japanese / Korean are in godot/i18n/.

const LINES := {
	"combo": ["上下文視窗：塞爆了。", "RIP 我的 5 小時額度。", "這帳單誰付？"],
	"think": ["希望編譯會過！", "值得等……大概吧。", "想這麼久，一定很厲害。"],
	"lv4": ["我不後悔。", "不准再開分頁了。", "這不是胖，是上下文。"],
	"feast": ["吃到飽自助餐！", "大家一起開飯！", "今天誰都別想減肥。"],
}
const CARE := {
	"亞洲虎媽": {   # Tiger Mom
		"low": ["隔壁家的工程師早就上線了。", "才寫這幾行？媽看了都急。", "又熬夜？隔壁小孩十點就睡了。"],
		"mid": ["水喝了沒？不要只喝咖啡。", "背打直！螢幕離遠一點。", "額度省著用，媽是為你好。"],
		"high": ["其實……你做得很好。別跟別人說。", "媽以你為榮。現在去睡覺。", "隔壁的哪比得上我們家的。"],
	},
	"傲嬌": {   # Tsundere
		"low": ["別以為丟幾枚金幣我就會理你。", "這堆金幣是我的。看什麼看。", "哼，你的程式碼……普通啦。"],
		"mid": ["才、才不是在等你上線。", "喝水啦。才不是關心你。", "額度快沒了。……我只是剛好看到。"],
		"high": ["笨蛋，金幣借你靠五分鐘。", "你累了我……我會擔心啦。", "最珍貴的寶物？……才不告訴你。"],
	},
	"佛系溫泉大師": {   # Zen Master
		"low": ["嗯。水溫剛好。", "Bug 不會跑掉。泡一下。", "急什麼，湯又不會涼。"],
		"mid": ["肩膀放鬆。吸氣……吐氣。", "那個 bug 明天還在。先睡。", "額度滿了？正好，休息。"],
		"high": ["有你在，這池水比較暖。", "你已經夠好了。真的。", "留個位子給你。隨時來泡。"],
	},
	"焦慮暖心小天使": {   # Anxious Sweetheart
		"low": ["額、額度還夠嗎？我好緊張。", "截止日是哪天？不是今天吧？", "存檔了嗎？再存一次好不好？"],
		"mid": ["你坐好久了，起來動一動嘛。", "我幫你顧額度，你記得喝水。", "別怕，錯了我們一起改。"],
		"high": ["有你在，我就沒那麼怕了。", "你超棒的！我是說真的！", "就算全壞了，我也陪著你。"],
	},
	"陽光啦啦隊": {   # Hype Cheerleader
		"low": ["你打字了！太強了！", "又一行！又一行！又一行！", "今天也是最棒的一天！"],
		"mid": ["連吃好帥！喝口水再衝！", "額度用完也沒關係，你盡力了！", "伸懶腰時間！一、二、三！"],
		"high": ["你是我永遠的第一名！", "不管成不成功，我都幫你加油！", "能陪著你，我最幸運！"],
	},
	"冷面毒舌": {   # Deadpan Cynic
		"low": ["記錄：使用者凌晨三點還醒著。", "警告：這段 CSS 冒犯到我了。", "偵測到摸摸。原因不明。"],
		"mid": ["建議：喝水。你不是靠咖啡驅動的。", "睡眠不足。錯誤率上升中。", "額度剩不多。跟你的耐心一樣。"],
		"high": ["統計結果：你是我最喜歡的使用者。", "錯誤：找不到比你更好的人類。", "去睡。這是命令，也是關心。"],
	},
	"優雅潔癖貴族": {   # Posh Perfectionist
		"low": ["四十七個分頁？真不體面。", "這縮排……我不予置評。", "請先洗手再摸我。"],
		"mid": ["坐姿端正，才寫得出優雅的程式。", "茶涼了。去倒杯水，我等你。", "今天的提交訊息，尚可。"],
		"high": ["你的亂，我也看得順眼了。", "有心事就說。我嘴很緊的。", "你是我唯一認可的人類。"],
	},
	"溫柔愛睏系": {   # Gentle Softie
		"low": ["呼啊……你睡飽了嗎？", "吃飯了嗎？要吃飽喔。", "好軟……想睡……"],
		"mid": ["眼睛酸了吧？閉一下下。", "夜深了，蓋條毯子再寫。", "額度睡著了，你也休息吧。"],
		"high": ["靠著我睡一下，我幫你守著。", "你辛苦了。今天也謝謝你。", "夢裡也要記得，我最喜歡你。"],
	},
	"中二神祕怪咖": {   # Mystic Weirdo
		"low": ["吾之八足，已看穿你的 bug。", "水星說：今晚別部署。", "凡人，你的分頁充滿混沌。"],
		"mid": ["星象顯示：你該喝水了。", "滿月之夜，合併衝突特別多。", "預言：額度將於……很快見底。"],
		"high": ["宇宙千億顆星，吾只選你。", "吾之預言：你會沒事的。", "八隻手，全部用來抱你。"],
	},
	"天然呆慢半拍": {   # Derpy Optimist
		"low": ["……啊。你好。", "咦？剛剛在做什麼？", "金幣……亮亮的……"],
		"mid": ["……喔！你剛剛摸我！", "我忘了要說什麼。喝水？", "Bug？那是好吃的嗎？"],
		"high": ["什麼都忘了。只記得喜歡你。", "今天也看到你。好開心。", "慢慢來。我也很慢。"],
	},
	"熱血健身夥伴": {   # Hype Coach
		"low": ["再一個提交！不准停！", "寫程式是馬拉松！配速！", "手指暖身了沒？開始！"],
		"mid": ["起立！伸展三十秒！現在！", "補水！補水！冠軍都喝水！", "額度見底 = 休息日。照表操課！"],
		"high": ["你是我帶過最強的選手！", "休息也是訓練。去睡，冠軍。", "終點線我陪你跑到底！"],
	},
}
const BOND_KINDS := ["care", "heart_up"]
const COMBO_AT := [25, 50, 100]
const LONG_THINK_SEC := 45.0
const SHOW_SEC := 3.5
const FADE_SEC := 0.35
const COOLDOWN_SEC := 20.0
const FONT_SIZE := 14
const GAP := 4.0             # px between the bubble and the top of the pet's head (Hen.bubble_point)
const WRAP_W := 330.0        # a line wider than this wraps onto a second row (every shipped line fits on one; a safety net for long translations)


var hen: Hen
var cfg: AppConfig
var world: Node2D            # the pet's parent (World coordinates -> this window)
var win_size: Callable       # -> Vector2: the window's size in UI px (the bubble is kept inside it)
var _label: Label
var _clock := 0.0            # seconds this node has run (step)
var _last_at := -1.0e9       # _clock when the last line went up
var _left := 0.0             # seconds the current line still shows (0 = nothing up)
var _busy_sec := -1.0        # how long the agent has been busy in a row (-1 = not busy)
var _level_was := 0
var _lv4_due := false        # the target level became 4, waiting for the level-up show to end
var _lv4_show := false       # ... and that show was seen (a snapshot that starts at Lv4, e.g. at launch, says nothing)
var _rng := RandomNumberGenerator.new()
var _last_line := ""


## `style` = the host's white rounded bubble style, `label` = a label made the host's way (Main._bar_label / CoopHen._label).
func setup(h: Hen, c: AppConfig, w: Node2D, size_of: Callable, style: StyleBox, label: Label) -> void:
	hen = h
	cfg = c
	world = w
	win_size = size_of
	name = "PetQuips"
	visible = false
	z_index = 11
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", style)
	_label = label
	_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	_level_was = hen.level
	_rng.randomize()
	hen.petted.connect(func() -> void: say("care"))
	hen.heart_up.connect(func(_hearts: int) -> void: say("heart_up", true))


func _process(delta: float) -> void:
	step(delta)


## One frame (tests call it with their own delta): watch the pet for "think" and "lv4", time the bubble, keep it above the head.
func step(delta: float) -> void:
	if hen == null or not is_instance_valid(hen):
		return
	_clock += delta
	_watch(delta)
	if _left <= 0.0:
		return
	if _blocked():
		_hide()
		return
	_left -= delta
	if _left <= 0.0:
		_hide()
		return
	modulate.a = clampf(_left / FADE_SEC, 0.0, 1.0)
	_place()


## The combo counter crossed a milestone at ×n.
func on_combo(n: int) -> bool:
	return say("combo") if n in COMBO_AT else false


## The lines a pet may say for `kind`: a milestone pool (LINES), or for "care" / "heart_up" the pool of the pet's
## personality at its current hearts (PetBond).
static func pool_of(kind: String, pet_id := "") -> Array:
	if kind in BOND_KINDS:
		return care_lines(PetBond.personality(pet_id), PetBond.band(PetBond.hearts(pet_id)))
	return LINES.get(kind, [])


static func care_lines(personality: String, band: String) -> Array:
	return (CARE.get(personality, {}) as Dictionary).get(band, [])


## Say a line of `kind` now if the rules allow it. Returns true when a line went up. `force` skips the cooldown
## (a new heart); the other rules (asleep, "?", the Settings switch) still hold.
func say(kind: String, force := false) -> bool:
	if hen == null or cfg == null or not cfg.quips_enabled or _blocked():
		return false
	if not force and _clock - _last_at < COOLDOWN_SEC:
		return false
	var pool := pool_of(kind, hen.bond_pet)
	if pool.is_empty():
		return false
	var line := String(pool[_rng.randi() % pool.size()])
	if line == _last_line and pool.size() > 1:
		line = String(pool[(pool.find(line) + 1) % pool.size()])
	_last_line = line
	_last_at = _clock
	_left = SHOW_SEC
	_label.text = Lang.t(line)
	var wide := _label.get_theme_font("font").get_string_size(_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x > WRAP_W
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wide else TextServer.AUTOWRAP_OFF
	_label.custom_minimum_size.x = WRAP_W if wide else 0.0
	reset_size()
	modulate.a = 1.0
	visible = true
	_place()
	print("[quips] %s: %s" % [kind, line])
	return true


## The line on screen now ("" = none), in the current language.
func text() -> String:
	return _label.text if visible and _left > 0.0 else ""


func showing() -> bool:
	return visible and _left > 0.0


## Seconds until another line may go up (0 = now).
func cooldown_left() -> float:
	return maxf(COOLDOWN_SEC - (_clock - _last_at), 0.0)


## Not now: asleep, napping, hidden, in the "?" bubble, or the agent is waiting for the player.
func _blocked() -> bool:
	return hen.state == "sleep" or hen.napping() or not hen.is_visible_in_tree() or hen.think_mode() == "ask" or hen.claude_state() == "waiting"


func _hide() -> void:
	_left = 0.0
	visible = false


func _watch(delta: float) -> void:
	var st := hen.claude_state()
	if st == "busy":
		_busy_sec = maxf(_busy_sec, 0.0) + delta
	elif st == "idle":
		if _busy_sec >= LONG_THINK_SEC:
			say("think")
		_busy_sec = -1.0
	# "waiting": the clock keeps its value (the player answers, the agent goes on) but does not run
	if hen.level != _level_was:
		if hen.level >= 4 and _level_was < 4:
			_lv4_due = true
			_lv4_show = false
		elif hen.level < 4:
			_lv4_due = false
		_level_was = hen.level
	if _lv4_due:
		if hen.state == "level_up":
			_lv4_show = true
		elif hen.shown_level() >= 4 and not (hen.state in Hen.SHOWS):
			_lv4_due = false
			if _lv4_show:   # she grew into it on screen; a pet that is simply shown at Lv4 (launch, wake-up) stays quiet
				say("lv4")


func _place() -> void:
	if world == null:
		return
	var top := world.to_global(hen.bubble_point())
	var win: Vector2 = win_size.call() if win_size.is_valid() else Vector2(400.0, 500.0)
	position = Vector2(clampf(top.x - size.x / 2.0, 0.0, maxf(win.x - size.x, 0.0)), clampf(top.y - GAP - size.y, 0.0, maxf(win.y - size.y, 0.0)))
