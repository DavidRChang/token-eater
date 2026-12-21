class_name Sfx
extends Node
## 音效（2026-11-09 David：遊戲裡也要像預告片那樣有音效；來源都要能商用）。
## 檔案：res://assets/sfx/<cue>.ogg，由 tools/sfx_build.py 照 tools/sfx_manifest.json 從 tools/sfx_src/ 產生
## （來源與授權見 tools/sfx_src/CREDITS.md：Kenney、OpenGameArt 的 CC0，母雞叫聲是 CC-BY 3.0 要署名）。
## 任何地方呼叫 Sfx.play("gulp") 就好：只有 Main 當主場景時才有 Sfx 節點，測試、預告片錄製（腳本自己生 Main）都不出聲。
## 設定頁「音效」那排：開關＋音量（AppConfig.sound / volume，存 window.json）；--mute 這次不出聲。
## 換音效：改 tools/sfx_manifest.json 那個 cue 的來源 → python tools/sfx_build.py --only <cue> → godot --import。

const DIR := "res://assets/sfx/"
const POOL := 12   # 同時最多幾個聲音（滿了就搶最早開始的那個）

## cue → db：相對音量（檔案都先調到差不多響，這裡做混音）；pitch：每次隨機音高 [低, 高]（一直重複的聲音才不會像機器）；
## gap：同一個音至少隔幾秒，太密的就跳過（150 枚硬幣的硬幣雨不會吵成一片）。
const CUES := {
	# 2026-11-10 第二輪（David 在 Hen Sound Picker 頁的留言）：gulp 換卡通「啵嚕」吃幣聲、charge 像寶可夢進化、level_up 胖肚子「啵嚶」、
	# full 空襲警報、splat 落進窩裡（枯葉樹枝沙沙）、egg_lay 只留「啵」；多了 evolve_tick
	"gulp": {"db": -10.0, "pitch": [0.92, 1.1], "gap": 0.12},        # 吞下一枚硬幣（Hen._coin_arrived）：一把真硬幣叮叮噹噹（2026-11-11 David：ASMR、一大堆硬幣）；合成吞材料大聲一點
	"level_up": {"db": -1.0},                                         # 變胖一級（進化的高潮、A–C 換圖那刻）：彈簧「啵嚶」（David 選的錄音尖峰多、聽起來小 7 dB，所以這裡拉高）
	"charge": {"db": -9.0},                                           # 進化集氣、合成元氣彈：閃亮的音一個比一個高、越來越快（自己合成的）
	"evolve_tick": {"db": -11.0, "gap": 0.02},                        # 進化：新舊體型每換一次叮一下（新的高、舊的低，越換越快、越來越高）
	"full": {"db": -8.0, "gap": 2.0},                                 # 血條滿 100%（UsageBar 填到紅色閃）：空襲警報
	"inflate": {"db": -8.0},                                          # 放掉的氣球：越吹越鼓
	"balloon": {"db": -6.0},                                          # 噗——噴著氣亂飛
	"splat": {"db": -5.0},                                            # 摔扁在窩上：悶一聲＋枯葉、細樹枝沙沙
	"egg_squawk": {"db": -7.0},                                       # 生蛋前用力時母雞「咯咯——咯！」，叫完蛋才「啵」（2026-11-11 David：先叫再啵）
	"egg_lay": {"db": -6.0},                                          # 生蛋「啵」
	"egg_knock": {"db": -5.0, "gap": 0.05},                           # 點蛋：敲三下，蛋殼裂開的聲音（一下比一下高）
	"egg_burst": {"db": -5.0},                                        # 殼炸開
	"card_flip": {"db": -9.0},                                        # 獎品卡翻面前的蓄力嗡嗡聲（PrizeReveal 用 ends_in 對準翻面那刻；點卡跳過就停）
	"reveal": {"db": -6.0},                                           # 揭曉：普通、稀有
	"reveal_big": {"db": -4.0},                                       # 揭曉：傳說、神話
	"card_fly": {"db": -9.0, "gap": 0.2},                             # 卡片飛進 ≡
	"equip": {"db": -6.0},                                            # 換裝（變身開演）：3.4 秒的召喚魔法，對著光柱的節奏
	"laser": {"db": -11.0, "pitch": [0.95, 1.05], "gap": 0.6},        # 點雞：雷射眼之類會閃的配件（1 秒的「咻——」）
	"bulb": {"db": -10.0},                                            # 想到了：燈泡（三角鐵「叮」）
	"puff": {"db": -13.0, "pitch": [0.9, 1.1], "gap": 0.15},          # 泡泡「噗」散掉、消風的一口氣
	"ask": {"db": -7.0, "gap": 1.0},                                  # Claude 在問你（「?」）
	"done": {"db": -7.0, "gap": 20.0},                                # Claude 做完了（忙了 Main.DONE_MIN_BUSY_SEC 以上才閒下來；2026-11-27，最多 20 秒響一次）
	"cluck": {"db": -8.0, "pitch": [0.92, 1.1], "gap": 0.35},         # 點雞：咯
	"click": {"db": -14.0, "gap": 0.04},                              # 收藏／設定面板的按鈕
	"zap": {"db": -10.0, "pitch": [0.85, 1.15], "gap": 0.5},          # 合成：天雷（劈啪＋雷聲；神話 3 秒內劈 12 下，最多半秒響一下，聽起來是一陣雷雨）
	"combo_ding": {"db": -8.0, "gap": 0.05},                          # 連吃 B 的里程碑（×10、×25、×50，之後每 100 口）：收銀機「cha-ching」（2026-11-16 David 挑第六輪 B：跟硬幣比較搭；原本是合成的「叮」）。照 do re mi fa so la 一個比一個高一階（ding_steps），不加隨機音高
	"alarm": {"db": -6.0},                                            # 額度重置：窩邊的鬧鐘響（Main._on_limit_nap，RING_SEC 之後雞醒來咯一聲）
	"yawn": {"db": -9.0},                                             # 額度用完：100% 警報之後雞打個呵欠、睡著
}

const ALERT_CUES := ["ask", "done"]   # 設定頁「Claude 做完、問你時叫一聲」關掉就不響的（cfg.alert_sound）

static var _inst: Sfx = null
static var hush := false   # 會議模式（雞藏起來）：什麼都不響（Main 設）

var cfg: AppConfig
var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _started := {}   # AudioStreamPlayer -> 開始播的 msec（池滿時搶最早的）
var _last := {}      # cue -> 上次播的秒數（gap 用）
var _log := AppConfig.allow_dev_flag() and AppConfig.has_flag("--sfx-log")   # 測試：每播一個音效印一行 [sfx] <cue>（dev runs only）


## 播一個音效：pitch 乘在隨機音高上（敲蛋一下比一下高），db 加在那個 cue 的音量上。沒有 Sfx 節點、關了音效、檔案不在就不出聲。
## ends_in > 0：從中間開始播，讓它剛好在 ends_in 秒後播完（獎品卡翻面前的蓄力嗡嗡聲：稀有度不同等的秒數不同，高潮都對準翻面那刻）。
static func play(cue: String, pitch := 1.0, db := 0.0, ends_in := -1.0) -> void:
	if _inst != null and is_instance_valid(_inst):
		_inst._play(cue, pitch, db, ends_in)


## 停掉這個 cue 正在播的聲音（演出被打斷：集氣到一半取消、氣球還沒飛完就摔下來）。
static func stop(cue: String) -> void:
	if _inst != null and is_instance_valid(_inst):
		for p in _inst._pool:
			if p.playing and String(p.get_meta("cue", "")) == cue:
				p.stop()


## 這個 cue 的音效檔有幾秒（點雞時雷射眼的光束亮這麼久）；沒有 Sfx 節點或沒有檔 = -1。
static func length(cue: String) -> float:
	if _inst != null and is_instance_valid(_inst) and _inst._streams.has(cue):
		return (_inst._streams[cue] as AudioStream).get_length()
	return -1.0


## 全部停掉（設定頁關音效：正在響的空襲警報、氣球噗噗聲也馬上停，不等它播完）。
static func stop_all() -> void:
	if _inst != null and is_instance_valid(_inst):
		for p in _inst._pool:
			p.stop()


func _enter_tree() -> void:
	_inst = self


func _exit_tree() -> void:
	if _inst == self:
		_inst = null


func _ready() -> void:
	for i in POOL:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	for cue in CUES:
		var path: String = DIR + cue + ".ogg"
		if ResourceLoader.exists(path):
			_streams[cue] = load(path)
		else:
			push_warning("沒有音效檔 %s" % path)


func _play(cue: String, pitch: float, db: float, ends_in := -1.0) -> void:
	if cfg == null or not cfg.sound or cfg.volume <= 0.001:
		return
	if hush or (cue in ALERT_CUES and not cfg.alert_sound):
		return
	var s: AudioStream = _streams.get(cue)
	if s == null:
		return
	var c: Dictionary = CUES[cue]
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last.get(cue, -99.0)) < float(c.get("gap", 0.03)):
		return
	_last[cue] = now
	if _log:
		print("[sfx] %s" % cue if is_equal_approx(pitch, 1.0) else "[sfx] %s pitch %.3f" % [cue, pitch])
	if cfg.mute_once:
		return   # --mute（--sfx-log 照樣印：測試時看哪些音效有觸發、又不吵）
	var p := _free_player()
	p.stream = s
	p.volume_db = linear_to_db(cfg.volume) + float(c.get("db", 0.0)) + db
	var pr: Array = c.get("pitch", [1.0, 1.0])
	p.pitch_scale = pitch * randf_range(float(pr[0]), float(pr[1]))
	p.set_meta("cue", cue)
	_started[p] = Time.get_ticks_msec()
	var from := 0.0
	if ends_in > 0.0:
		from = maxf(s.get_length() - ends_in * p.pitch_scale, 0.0)   # 檔案時間：音高快 k 倍，同樣秒數吃掉 k 倍的檔
	p.play(from)


func _free_player() -> AudioStreamPlayer:
	var oldest: AudioStreamPlayer = _pool[0]
	for p in _pool:
		if not p.playing:
			return p
		if int(_started.get(p, 0)) < int(_started.get(oldest, 0)):
			oldest = p
	oldest.stop()
	return oldest
