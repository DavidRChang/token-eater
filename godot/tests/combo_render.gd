extends "res://tests/turkey_render.gd"
## 一路連吃、一路長大的錄影（2026-11-29 David：「2345x combo evolving from level 1 to 4」給 Daniel 看，小馬粉絲角色）。
## turkey_render.gd 照樣錄（含音效記錄 sfx.jsonl），多三件事，全部只在這次錄影的記憶體裡：
##   1. 連吃計數器撐過進化：遊戲裡她要等佇列吃空才長大、長大的演出會把計數器收掉（ComboCounter：佇列 hold → _end）；
##      錄影時進化那幾秒把計數器的 _process 停住（×N 停在畫面上），演完接著數，位置照長大後的雞重算、滑過去。
##      遊戲本身不改（真的遊戲每長大一次就重新數）。
##   2. 動作 {"do": "wait_shown", "level": L}：等她畫面上長到 L、演完（state 不是 level_up）才放行；後面的動作用 "after" 接。
##   3. 劇本 "puff": "#e9c98a"：吃東西、長大飛出來的白羽毛換色（馬沒有羽毛 → 燕麥屑）。
##   godot --path godot --fixed-fps 90 -s res://tests/combo_render.gd -- --events=<空的 jsonl> --from-start
##       --no-session --heartbeat=99999 --character=pony --trailer-timeline=<json> --trailer-out=<目錄>

var _combo_paused := false
var _keep := 1              # 劇本 "keep_every": 3 = 只存第 0、3、6… 格的 PNG（影片只用這些；meta 每格照記）
const MAX_PENDING := 12     # 背景壓縮最多積幾格：90 fps 的大圖壓不完會一直堆在記憶體（11-29 堆到 17 GB）→ 滿了就等


func _capture() -> void:
	if not _ready_to_run or _skip or _frames >= _total:
		return
	if _frames % _keep == 0 or _frames == _total - 1:   # 最後一格一定走 super：收尾（關 meta、quit）寫在那裡面
		super._capture()
	else:   # 不存 PNG 的格：跟 super 一樣記 meta、往下數（只記剪輯用得到的欄位）
		_meta.store_line(JSON.stringify({"i": _frames, "t": _frames / _fps, "lv": _main.hen.level,
			"shown": _main.hen.shown_level(), "state": _main.hen.state, "bites": _bites,
			"body": _main.hen._rig.level if _main.hen._use_rig else 0}))
		_frames += 1
	while _tasks.size() > MAX_PENDING:
		WorkerThreadPool.wait_for_task_completion(_tasks.pop_front())


func _setup() -> void:
	super._setup()
	_keep = maxi(1, int(_tl.get("keep_every", 1)))
	if _tl.has("puff") and not _tl.has("turkey"):
		_puff = Color.html(String(_tl["puff"]))
		_main._fx.child_entered_tree.connect(_tint_puff)
	process_frame.connect(_hold_combo)


func _run(a: Dictionary) -> bool:
	if String(a["do"]) == "wait_shown":
		var hen: Hen = _main.hen
		return hen._shown_level >= int(a["level"]) and hen.state != "level_up" and not hen.queue.held()
	return super._run(a)


func _hold_combo() -> void:
	var c: ComboCounter = _main._combo
	if c == null or not _ready_to_run:
		return
	var hen: Hen = _main.hen
	var growing: bool = hen.state == "level_up" or hen.queue.held()
	if growing and c.count > 0 and not _combo_paused:
		c.set_process(false)
		_combo_paused = true
	elif not growing and _combo_paused:
		_combo_paused = false
		c._idle_t = 0.0
		c._since_bite = 0.0
		c.set_process(true)
		if c.showing():
			var from: Vector2 = c._block.position
			c._place()
			var to: Vector2 = c._anchor
			c._block.position = from
			c.create_tween().tween_property(c._block, "position", to, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
