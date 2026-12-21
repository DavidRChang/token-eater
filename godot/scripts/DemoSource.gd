class_name DemoSource
extends Node
## --demo-accounts（錄影用，2026-11-25）：假帳號的資料，訊號同 CodexUsage（CoopHen 照樣吃）。不打端點、不讀資料夾、不寫 window.json。
## 故事（「一個用完換下一個」）：Claude B 正在用、快滿了，一路吃硬幣 → 100% 睡著（鬧鐘，DEMO_RESET_SEC 秒後重置、鬧鐘響、醒來）；
## 它一滿就換 Claude C 接著用、從低的漲上去；兩隻 Codex 輪流忙一陣、閒一陣。主視窗那隻（Claude A）照舊是真的資料。
## 每隻的羽毛照字母上色（Accounts.FEATHERS）：三種橘、兩種藍紫、一隻炭黑的 Grok（2026-11-26；Grok 只有一種額度，發成 long，同 GrokUsage）。

signal tokens(n: int)
signal reply
signal state_changed(s: String)
signal limits_changed(short: Dictionary, long: Dictionary, reached: bool)

const STEP_SEC := 1.5
const DEMO_RESET_SEC := 20.0   # 滿了之後幾秒「重置」（真的要好幾小時；錄影等不了）
const SHORT_MIN := 300
const LONG_MIN := 10080

static var baton := ""         # 現在「在用」的那個假 Claude 帳號（滿了交給 next）

var spec := {}
var state := "idle"
var _short := {}
var _long := {}
var _t := 0.0
var _step := 0
var _reset_in := -1.0          # 滿了之後還有幾秒「重置」（遊戲時間：--fixed-fps 錄影時每格一樣）；< 0 = 沒在等
var _rng := RandomNumberGenerator.new()


## 假帳號（同 Accounts.list 的格式，多一個 demo）。叫一次就重新開始故事。
static func accounts() -> Array:
	baton = "demo|claude|B"
	return [
		{"id": "demo|claude|B", "service": "claude", "dir": "", "letter": "B", "order": 1, "label": "Claude B", "main": false,
			"demo": {"short": 93.0, "short_in": 0.8 * 3600.0, "long": 61.0, "long_in": 3.4 * 86400.0, "next": "demo|claude|C"}},
		{"id": "demo|claude|C", "service": "claude", "dir": "", "letter": "C", "order": 2, "label": "Claude C", "main": false,
			"demo": {"short": 12.0, "short_in": 4.6 * 3600.0, "long": 18.0, "long_in": 5.1 * 86400.0, "next": ""}},
		{"id": "demo|codex|A", "service": "codex", "dir": "", "letter": "A", "order": 0, "label": "Codex A", "main": false,
			"demo": {"short": 46.0, "short_in": 2.0 * 3600.0, "long": 30.0, "long_in": 4.0 * 86400.0, "cycle": 0}},
		{"id": "demo|codex|B", "service": "codex", "dir": "", "letter": "B", "order": 1, "label": "Codex B", "main": false,
			"demo": {"short": 71.0, "short_in": 3.1 * 3600.0, "long": 52.0, "long_in": 2.6 * 86400.0, "cycle": 7}},
		{"id": "demo|grok|A", "service": "grok", "dir": "", "letter": "A", "order": 0, "label": "Grok Build", "main": false,
			"demo": {"short": 38.0, "short_in": 2.7 * 86400.0, "long": 0.0, "long_in": 0.0, "cycle": 3}}]


func start(acct: Dictionary) -> void:
	spec = acct
	_rng.seed = hash(String(acct.id))
	var d: Dictionary = acct.demo
	var now := Time.get_unix_time_from_system()
	_short = {"pct": float(d.short), "resets_at": now + float(d.short_in), "minutes": LONG_MIN if _grok() else SHORT_MIN}
	_long = {"pct": float(d.long), "resets_at": now + float(d.long_in), "minutes": LONG_MIN}
	_emit.call_deferred()


func _process(delta: float) -> void:
	if spec.is_empty():
		return
	_t += delta
	if _t < STEP_SEC:
		return
	_t = 0.0
	_step += 1
	var now := Time.get_unix_time_from_system()
	if _reset_in >= 0.0:
		_reset_in -= STEP_SEC
		if _reset_in <= 0.0:
			_reset_in = -1.0
			_short.pct = 0.0   # 「重置」：鬧鐘響、醒來
			_short.resets_at = now + 5.0 * 3600.0
	var d: Dictionary = spec.demo
	var busy := false
	if d.has("cycle"):
		busy = (_step + int(d.cycle)) % 14 < 7   # 兩隻 Codex 錯開：一隻忙、一隻閒
	else:
		busy = baton == spec.id and float(_short.pct) < 100.0
	_set_state("busy" if busy else "idle")
	if busy:
		reply.emit()
		tokens.emit(_rng.randi_range(9000, 24000))
		_short.pct = minf(float(_short.pct) + (0.5 if d.has("cycle") else 1.0), 100.0)
		_long.pct = minf(float(_long.pct) + 0.1, 100.0)
		if float(_short.pct) >= 100.0:
			_reset_in = DEMO_RESET_SEC
			_short.resets_at = now + DEMO_RESET_SEC   # 氣泡、睡覺提示上寫的時間
			_set_state("idle")
			if baton == spec.id:
				baton = String(d.get("next", ""))
	_emit()


func _set_state(s: String) -> void:
	if s != state:
		state = s
		state_changed.emit(s)


func _emit() -> void:
	if _grok():   # Grok 只有每週那個：當 long 發（雞跟著它胖、沒有 Weekly 小血條）
		limits_changed.emit({}, _short.duplicate(), float(_short.pct) >= 99.95)
		return
	limits_changed.emit(_short.duplicate(), _long.duplicate(), float(_short.pct) >= 99.95)


func _grok() -> bool:
	return String(spec.get("service", "")) == "grok"
