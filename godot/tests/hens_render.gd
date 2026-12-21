extends SceneTree
## 一個帳號一隻雞（--demo-accounts）的離屏錄影（2026-11-25 socialmediaagent-ea：每隻雞是自己的視窗，--write-movie 只錄得到主視窗，
## 桌面錄影又會錄到後面的東西）：所有視窗照螢幕上的排法（上緣對齊、一隻接一隻往左）畫在同一張透明畫布上，逐格存 PNG；
## 每個 Sfx.play 記在 sfx.jsonl（同 SocialMediaAgent 的 jensen_render：聲音事後用 godot/assets/sfx/<cue>.ogg 混），已照遊戲的 gap 規則濾過。
##   godot --path godot --fixed-fps 30 -s res://tests/hens_render.gd -- --demo-accounts --events=<空的 jsonl> --from-start --no-session
##       --heartbeat=99999 --mute --lang=en --hens-render-out=<目錄> [--sec=45] [--main-pct=30]
## 視窗都挪到螢幕外畫（不在桌面上跳出來；沒最小化就照樣畫）。主視窗那隻（Claude A）不讀真的資料：% 照 --main-pct、不吃幣（tail 模式＋空的事件檔）。
## 跟真實時間同步（同 trailer_render：吃幣節奏看真實時間）；跟不上的話最後印最大落後（存 PNG 丟給 WorkerThreadPool；機器忙時 45 秒落後 1–3 秒，
## 只是吃幣快幾 %，看不出來）。
## 輸出：f_00000.png…、sfx.jsonl（{cue, pitch, db, ends_in, frame, t}）、layout.json（畫布大小、每隻在畫布上的位置跟名字）。

class LogSfx extends Sfx:
	var rec: Object
	func _ready() -> void:
		pass   # 不出聲：只記
	func _play(cue: String, pitch: float, db: float, ends_in := -1.0) -> void:
		rec._log_sfx(cue, pitch, db, ends_in)

var _main: Node
var _out := ""
var _fps := 30.0
var _total := 0
var _main_pct := 30.0
var _frames := 0
var _t := 0.0
var _rec := false
var _real0 := -1
var _stepped := 0
var _max_lag := 0
var _sfx: FileAccess
var _sfx_last := {}
var _layout := []     # [{win, pos（畫布上）, label}]
var _canvas_size := Vector2i.ZERO
var _pending: Array = []   # 還在存的格（WorkerThreadPool 的 task id）
const MAX_PENDING := 24


func _init() -> void:
	var sec := 45.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hens-render-out="):
			_out = a.trim_prefix("--hens-render-out=")
		elif a.begins_with("--sec="):
			sec = float(a.trim_prefix("--sec="))
		elif a.begins_with("--main-pct="):
			_main_pct = float(a.trim_prefix("--main-pct="))
	if _out == "":
		push_error("需要 --hens-render-out=<目錄>")
		quit(1)
		return
	_total = int(round(sec * _fps))
	DirAccess.make_dir_recursive_absolute(_out)
	_main = load("res://scenes/Main.tscn").instantiate()
	_main.auto_order = false   # 順序固定（不照用量換位置）
	get_root().add_child(_main)
	_setup.call_deferred()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _setup() -> void:
	current_scene = _main   # Main 只在自己是 current_scene 時開其他的雞
	_main._sync_coops()
	_sfx = FileAccess.open(_out.path_join("sfx.jsonl"), FileAccess.WRITE)
	var s := LogSfx.new()
	s.rec = self
	s.cfg = _main.cfg
	get_root().add_child(s)
	_main._on_session_usage(_main_pct, Time.get_unix_time_from_system() + 3.2 * 3600.0)   # 主視窗那隻：固定的 %，醒著
	await _wait(1.3)   # 主視窗畫好兩幀才搬到右下角（_unpark），雞的視窗也要畫好兩幀
	_park_offscreen()
	await _wait(0.3)
	RenderingServer.frame_post_draw.connect(_capture)
	process_frame.connect(_step)
	_rec = true
	print("[hens_render] %d 隻、畫布 %s、%d 格（%.0f 秒）→ %s" % [_layout.size(), _canvas_size, _total, _total / _fps, _out])


## 主視窗挪到所有螢幕的右邊外面，其他的雞照螢幕上的排法接在它左邊（上緣對齊，不夾回螢幕裡），記下畫布上的位置。
func _park_offscreen() -> void:
	var right := 0
	for i in DisplayServer.get_screen_count():
		right = maxi(right, DisplayServer.screen_get_position(i).x + DisplayServer.screen_get_size(i).x)
	var wins: Array = [get_root()]
	var width := DisplayServer.window_get_size().x
	for c in _main._coops:
		wins.append(c)
		width += c.size.x
	var main_x := right + 200 + width - DisplayServer.window_get_size().x
	DisplayServer.window_set_position(Vector2i(main_x, 0))
	var x := main_x
	var h := DisplayServer.window_get_size().y
	_layout = [{"win": get_root(), "x": main_x, "label": String(_main._usage_bar.title)}]
	for c: CoopHen in _main._coops:
		x -= c.size.x
		c.position = Vector2i(x, 0)
		h = maxi(h, c.size.y)
		_layout.append({"win": c, "x": x, "label": String(c.account.label)})
	_canvas_size = Vector2i(width, h)
	var meta := {"fps": _fps, "frames": _total, "size": [width, h], "windows": []}
	for l in _layout:
		l.pos = Vector2i(int(l.x) - x, 0)
		meta.windows.append({"label": l.label, "pos": [l.pos.x, l.pos.y]})
	var f := FileAccess.open(_out.path_join("layout.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(meta, "  "))
	f.close()


func _step() -> void:
	if not _rec:
		return
	_pace()
	_t += 1.0 / _fps


## 讓真實時間跟上遊戲時間：每格補睡到 _real0 + 格數 / fps（同 trailer_render）。
func _pace() -> void:
	var now := Time.get_ticks_usec()
	if _real0 < 0:
		_real0 = now
	var target := _real0 + int(_stepped * 1000000.0 / _fps)
	if now < target:
		OS.delay_usec(target - now)
	else:
		_max_lag = maxi(_max_lag, now - target)
	_stepped += 1


## 每格：主執行緒只讀每個視窗的圖（約 7 ms）；合成、存 PNG（一張 40–60 ms）丟給 WorkerThreadPool，錄影才跟得上 30 fps。
## 排隊的格數超過 MAX_PENDING 才等最舊那張（記憶體有上限）。
func _capture() -> void:
	if not _rec:
		return
	var imgs := []
	for l in _layout:
		var vp: Viewport = l.win
		imgs.append(vp.get_texture().get_image())
	var pos := _layout.map(func(l): return l.pos)
	var path := _out.path_join("f_%05d.png" % _frames)
	var size := _canvas_size
	_pending.append(WorkerThreadPool.add_task(func() -> void: _write_frame(imgs, pos, size, path)))
	while _pending.size() > MAX_PENDING:
		WorkerThreadPool.wait_for_task_completion(_pending.pop_front())
	_frames += 1
	if _frames >= _total:
		_rec = false
		_sfx.close()
		for id in _pending:
			WorkerThreadPool.wait_for_task_completion(id)
		_pending.clear()
		print("[hens_render] 完成 %d 格，最大落後 %.0f ms" % [_frames, _max_lag / 1000.0])
		quit(0)


static func _write_frame(imgs: Array, pos: Array, size: Vector2i, path: String) -> void:
	var canvas := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for i in imgs.size():
		var img: Image = imgs[i]
		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
		canvas.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), pos[i])
	canvas.save_png(path)


## Sfx.play → 一行（gap 規則同 Sfx._play，用錄影時間算）。錄影開始前的不記。
func _log_sfx(cue: String, pitch: float, db: float, ends_in: float) -> void:
	if not _rec or _sfx == null or not Sfx.CUES.has(cue):
		return
	var gap := float(Sfx.CUES[cue].get("gap", 0.03))
	if _t - float(_sfx_last.get(cue, -99.0)) < gap:
		return
	_sfx_last[cue] = _t
	_sfx.store_line(JSON.stringify({"cue": cue, "pitch": pitch, "db": db, "ends_in": ends_in, "frame": _frames, "t": snappedf(_t, 0.001), "skip": false}))
	_sfx.flush()
