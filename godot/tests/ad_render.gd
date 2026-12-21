extends "res://tests/steam_shot.gd"
## 短片廣告的遊戲層（ads/render_game.py 叫）：跟 steam_shot.gd 一樣用 content_scale 放大渲染（雞大又銳利），
## 但跟預告片一樣每一格都存成透明 PNG（f_%05d.png），給 ads/video（Remotion）剪。
## 跟 trailer_render.gd 的差別：
##   - 每格的座標（hen_box、egg、card）都乘上 content_scale，跟存下來的 PNG 像素對得上。
##   - PNG 壓縮丟給 WorkerThreadPool：放大後一格要壓幾十毫秒，主執行緒自己壓會一直落後真實時間（吃幣節奏看真實時間）。
##   - 多一個動作 {"do": "juice", "moment": "level_up", "preset": "C"}：錄到一半換演出手感（只改記憶體裡的 cfg.juice）。
##   - meta 多記 think（頭上的泡泡）跟 nap（額度用完睡著了沒）；額度用完的睡覺見 trailer_render.gd 的 "limit_nap"。
## 一樣不打 Claude 的用量端點、不寫 inventory.json / window.json / state.json。
##   godot --path godot --fixed-fps 30 -s res://tests/ad_render.gd -- --events=<空的 jsonl> --from-start
##       --no-session --heartbeat=99999 --trailer-timeline=<json> --trailer-out=<目錄>
## macOS：視窗被擋住或移到螢幕外就不畫，所以錄的時候視窗會在右下角出現（錄多久就出現多久）。

var _tasks: Array = []
var _bites := 0             # 這一格之前咬了幾口（CoinQueue.bite = 「+1」跳出來那刻）：剪輯拿來對吞嚥音效與節拍縮放
var _bursts := 0            # 金蛋炸開幾次（Egg.burst）
var _hooked_egg: Object = null


func _setup() -> void:
	super._setup()
	_main.hen.queue.bite.connect(func(_i: float, _r: int) -> void: _bites += 1)
	if not (_tl.get("juice", {}) as Dictionary).has("combo"):
		_main.cfg.juice["combo"] = "off"   # 連吃計數器 Remotion 自己畫（ads/video Overlays.tsx 的 Combo）：遊戲這邊不要再畫一份（劇本寫了 "combo" 才照劇本）


func _run(a: Dictionary) -> bool:
	if String(a["do"]) == "juice":
		_main.cfg.juice[String(a["moment"])] = a["preset"]
		return true
	if String(a["do"]) == "feast":
		return _feast(a)
	if String(a["do"]) == "open_fusion":   # 點開合成蛋（玩家點了才破殼）；蛋還沒生出來、還在演就等
		var e: Egg = _main._fusion_egg
		if e == null or not is_instance_valid(e) or not e.can_open() or _main._card_alive():
			return false
		_main._open_fusion_egg(e)
		return true
	return super._run(a)


## 短片第二批（ads/shorts2/）：合成 A 的吞材料、元氣彈、生合成蛋，但不開收藏頁（另一個 OS 視窗錄不到）。
## {"do": "feast", "item": 成品 id, "n": 10, "from": [x, y]}：假的合成格放在主視窗 PNG 座標 from（可以是負的 = 視窗左邊，
## Remotion 在那裡畫材料格），十件從那裡起飛。CraftFlight 視窗照開（計時、arrived 才會叫 hen.feast_gulp），但藏起來；
## 每格把每件材料的位置記進 meta 的 "flight"（PNG px），Remotion 照著畫材料的圖。成品直接進收藏庫（跟 grant 一樣）。
## 母雞還在演別的、窩裡有蛋就等。
func _feast(a: Dictionary) -> bool:
	if not _main.hen.can_feast() or _main._egg != null or _main._fusion_egg != null or _main._card_alive():
		return false
	var item_id := String(a["item"])
	var item: Dictionary = _main.tailer.prizes.by_id[item_id]
	var n := int(a.get("n", 10))
	var from: Array = a.get("from", [-420.0, 300.0])
	var wp := Vector2(DisplayServer.window_get_position())
	var starts: Array = []
	for i in n:
		var c := wp + Vector2(float(from[0]) + (i % 5) * 96.0, float(from[1]) + floorf(i / 5.0) * 96.0)
		starts.append({"rect": Rect2(c - Vector2(36, 36), Vector2(72, 72)), "tex": null})
	_main._craft_job = {"starts": starts, "p": Juice.preset(_main.cfg, "craft"), "seq": -1}
	_main.tailer._dispatch({"event": "item_granted", "item_id": item_id, "rarity": String(item.rarity), "via": "craft"})
	var fl: CraftFlight = _main._flight
	if fl != null and is_instance_valid(fl):
		fl.hide()   # 不在 David 的桌面上閃；_process 照跑
		_flight_obj = fl
	return true


var _flight_obj: CraftFlight = null


## 材料現在在哪（主視窗 PNG px）、多大（相對剛起飛）、飛完沒：[[x, y, k], ...]，飛完的那件是 null。
func _flight_meta() -> Array:
	var out: Array = []
	if _flight_obj == null or not is_instance_valid(_flight_obj):
		return out
	var wp := Vector2(DisplayServer.window_get_position())
	for it in _flight_obj._items:
		var sp: Sprite2D = it.s
		if it.done or not is_instance_valid(sp) or not sp.visible:
			out.append(null)
			continue
		var q := Vector2(_flight_obj.position) + sp.position - wp
		out.append([snappedf(q.x, 0.1), snappedf(q.y, 0.1), snappedf(sp.scale.x / maxf(float(it.base), 0.0001), 0.01)])
	return out


func _capture() -> void:
	if not _ready_to_run or _skip or _frames >= _total:
		return
	var img := get_root().get_texture().get_image()
	var path := _out.path_join("f_%05d.png" % _frames)
	_tasks.append(WorkerThreadPool.add_task(func() -> void: img.save_png(path)))
	var s := _scale
	var m := {"i": _frames, "t": _frames / _fps, "w": img.get_width(), "h": img.get_height(), "scale": s,
		"lv": _main.hen.level, "shown": _main.hen.shown_level(), "state": _main.hen.state}
	if _main.hen.visible:
		var hb: Rect2 = _main.world.get_global_transform() * _main.hen.visual_box_world()
		m["hen_box"] = [snappedf(hb.position.x * s, 0.1), snappedf(hb.position.y * s, 0.1), snappedf(hb.end.x * s, 0.1), snappedf(hb.end.y * s, 0.1)]
	if _main.hen._use_rig:
		m["body"] = _main.hen._rig.level
	if _main._session_live:
		m["pct"] = _main._usage_bar.shown_pct()
	m["bites"] = _bites
	m["bursts"] = _bursts
	m["think"] = _main.hen.think_mode()   # 頭上的泡泡：dots / bulb / land / ask …（"" = 沒有）：剪輯拿來對燈泡、「?」的音效
	m["nap"] = _main._nap_started         # 額度用完、雞已經睡著（提示、鬧鐘、Z 都在）
	var fm := _flight_meta()
	if not fm.is_empty():
		m["flight"] = fm
	m["fusion"] = _main._fusion_egg != null
	var egg_now: Egg = _main._egg if _main._egg != null else _main._fusion_egg   # 合成蛋也算（短片第二批）
	if egg_now != null and is_instance_valid(egg_now):
		var egg: Egg = egg_now
		if _hooked_egg != egg:
			_hooked_egg = egg
			egg.burst.connect(func() -> void: _bursts += 1)
		var p: Vector2 = egg.get_global_transform_with_canvas() * egg.get_rect().get_center()
		m["egg"] = [snappedf(p.x * s, 0.1), snappedf(p.y * s, 0.1)]
	if _main._card_alive():
		var card: Control = _main._card
		var q: Vector2 = card.get_global_transform_with_canvas() * (PrizeCard.CARD / 2.0)
		m["card"] = [snappedf(q.x * s, 0.1), snappedf(q.y * s, 0.1)]
	_meta.store_line(JSON.stringify(m))
	_frames += 1
	# 背景壓縮完的先收掉（不要讓佇列一直長）
	while not _tasks.is_empty() and WorkerThreadPool.is_task_completed(_tasks[0]):
		WorkerThreadPool.wait_for_task_completion(_tasks.pop_front())
	if _frames >= _total:
		for t in _tasks:
			WorkerThreadPool.wait_for_task_completion(t)
		_tasks.clear()
		_meta.close()
		var f := FileAccess.open(_out.path_join("actions.json"), FileAccess.WRITE)
		f.store_string(JSON.stringify(_log, "  "))
		f.close()
		print("[ad_render] %d frames -> %s（最大落後 %.1f ms）" % [_frames, _out, _max_lag / 1000.0])
		quit(0)
