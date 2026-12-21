extends SceneTree
## 預告片的遊戲層：在真的 Main 場景裡照 tools/trailer_timeline.json 的 "game" 劇本演一段，逐格存成透明 PNG，
## 另寫 meta.jsonl（每格的蛋、獎品卡位置）與 actions.json（每個動作實際執行的時刻）給 tools/trailer.py 合成。
##   godot --path godot --fixed-fps 30 -s res://tests/trailer_render.gd -- --events=<空的 jsonl> --from-start
##       --no-session --heartbeat=99999 --trailer-timeline=<json> --trailer-out=<目錄>
## 不打 Claude 的用量端點（--no-session，% 由劇本直接餵給 Main）、不寫 inventory.json / window.json / state.json。
## 錄影跟真實時間同步（每格補到 1/fps 秒）：CoinQueue 的吃幣節奏看的是真實時間，跑太快會吃得比遊戲裡慢。
## 劇本動作：{"t": 秒} 或 {"after": "<另一個動作的 id>", "dt": 秒}；hatch 等蛋生出來滿 min_egg_age 秒，
## dismiss_card 等卡出現滿 min_card_age 秒（= 點卡：還沒翻就翻、翻了就飛走）；grant {item, via} 直接發一件獎品
## （via "egg"（預設）卡從窩噴出來、"craft" 先有光點匯聚；2026-10-16 起獎品不自己穿上，飛進 ≡）。
## 收藏頁（2026-10-16 起先試穿再按「穿上」）：own {items, new, count} 先放進收藏庫（new = 標 NEW），preview {items} 一件件點來試穿，
## confirm 按「穿上」（變身），cancel 按「取消」；outfit {items, flash, show} 直接換一整套（show "none" = 不演，開場擺好用）。
## claude {state}：Claude 在忙（busy）／在等你（waiting）／閒著（idle）——雞想事情的泡泡。
## queue {burst_drain_sec}：縮時段落裡一陣幣幾秒吃完（預設 5）；演完記得設回 5。
## "lang": "en" / "zh" / "ja" / "ko" 這次錄影的介面語言（不寫 window.json）。
## 劇本的 "juice"（{時刻: 組名}，見 Juice.gd）只蓋記憶體裡的 cfg.juice，不寫 config.json；"offscreen": true 把錄影視窗挪到螢幕外
## （tools/juice_clips.py 一次錄十幾段，不要一直在 David 桌面上跳出來；視窗沒最小化就照樣畫）。
## 額度用完（2026-11-19，ads/sync_short）："limit_nap": true = session / weekly 動作跟真的遊戲一樣先餵 AutoContinue 再餵 Main：
## 到 100% 雞打呵欠在窩裡睡、旁邊擺鬧鐘；掉下來 = 鬧鐘響、醒來（再消風）。沒寫就跟以前一樣不睡（舊劇本錄出來不變）。
## session / weekly 動作可帶 "resets_at": "15:45"（今天當地時間；提示寫「3:45 PM」）；"auto_continue": true = 設定頁「自動繼續 Claude」
## 開著（只改記憶體：提示改寫「Claude 3:45 PM 自己接著做」）。AutoContinue 在錄影裡一律不讀寫 auto_continue.json、tail 模式也不會重開 Claude。

var _main: Node
var _tl: Dictionary
var _out := ""
var _fps := 30.0
var _total := 0
var _queue: Array = []      # 已排定時刻的動作（依 t 排序）
var _deferred: Array = []   # 等某個 id 執行後才排定的動作
var _t := 0.0
var _frames := 0
var _stepped := 0
var _count := 0
var _meta: FileAccess
var _ready_to_run := false
var _warmup := 8            # 開頭幾格不錄、劇本不走：等版面（待機提示、底欄）排好
var _skip := true
var _log: Array = []        # 實際執行的時刻（hatch 之類可能比劇本晚），給合成腳本對齊打字與游標
var _real0 := -1
var _max_lag := 0
var _egg_since := -1.0
var _card_since := -1.0


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--trailer-timeline="):
			_tl = JSON.parse_string(FileAccess.get_file_as_string(a.trim_prefix("--trailer-timeline=")))
		elif a.begins_with("--trailer-out="):
			_out = a.trim_prefix("--trailer-out=")
	if _tl.is_empty() or _out == "":
		push_error("需要 --trailer-timeline=<json> 與 --trailer-out=<目錄>")
		quit(1)
		return
	_fps = float(_tl.get("fps", 30))
	_total = int(round(float(_tl["duration"]) * _fps))
	for a in _tl["game"]:
		if a.has("after"):
			_deferred.append(a)
		else:
			_queue.append(a)
	_queue.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
	DirAccess.make_dir_recursive_absolute(_out)
	_meta = FileAccess.open(_out.path_join("meta.jsonl"), FileAccess.WRITE)
	_main = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(_main)
	_setup.call_deferred()


func _setup() -> void:
	# 獎品卡用英文名（prizes.json 是中文名）：只改記憶體裡的目錄，不寫檔
	var prizes: PrizeTable = _main.tailer.prizes
	var names: Dictionary = _tl.get("names", {})
	for id in names:
		if prizes.by_id.has(id):
			prizes.by_id[id]["name"] = names[id]
	var rnames: Dictionary = _tl.get("rarity_names", {})
	for r in rnames:
		if prizes.rarities.has(r):
			prizes.rarities[r]["name"] = rnames[r]
	# window.json 勾了 weekly 的話 Main 已經開始問真的用量端點：關掉，畫面上只出現劇本的數字
	if _main._session != null:
		_main._session.queue_free()
		_main._session = null
	var weekly: Variant = _tl.get("weekly", false)   # true = 只有 Weekly 那格（預告片）；["all", "fable"] = 列出來的那幾格
	for key in SessionUsage.WEEKLY_KEYS:
		var on: bool = (key in weekly) if weekly is Array else (key == SessionUsage.WEEKLY_ALL and bool(weekly))
		_main.cfg.weekly[key] = on
		_main._weekly[key]["box"].visible = on
		_main._weekly[key]["box"].set_text("%s: …" % _main.WEEKLY_NAMES[key])
	_main._bar.reset_size()
	if _main._auto != null:   # 錄影不碰 auto_continue.json（Main 開場可能讀到真的那一趟：只在記憶體清掉）
		_main._auto.data_dir = ""
		_main._auto._episode = {}
	if _tl.has("auto_continue"):
		_main.cfg.auto_continue = bool(_tl["auto_continue"])
	_main._apply_zoom(float(_tl.get("zoom", 1.0)))
	var juice: Dictionary = _tl.get("juice", {})
	for k in juice:
		if not String(k).begins_with("//"):
			_main.cfg.juice[String(k)] = juice[k]
	if _tl.has("lang"):   # 劇本指定介面語言 "en" / "zh"（審片的連吃中文版）：只改這次，不寫 window.json
		Lang.apply(String(_tl["lang"]))
	if bool(_tl.get("offscreen", false)):
		_main._parked = false   # Windows 開場先停在畫面外、兩幀後 Main 自己搬到右下角（v0.3）：錄影自己擺位置，不要被搬回去
		var right := 0
		for s in DisplayServer.get_screen_count():
			right = maxi(right, DisplayServer.screen_get_position(s).x + DisplayServer.screen_get_size(s).x)
		DisplayServer.window_set_position(Vector2i(right + 200, 0))
	if bool(_tl.get("bedtime", true)):
		_main._begin_session_wait()   # 開場：蓋被子睡覺、等第一筆 session %
	RenderingServer.frame_post_draw.connect(_capture)
	process_frame.connect(_step)
	_ready_to_run = true


func _step() -> void:
	if not _ready_to_run:
		return
	if _warmup > 0:
		_warmup -= 1
		_skip = true
		return
	_skip = false
	_pace()
	if _main._dash != null and _main._dash.visible:
		_english(_main._dash)
	if _main._egg != null and _egg_since < 0.0:
		_egg_since = _t
	elif _main._egg == null:
		_egg_since = -1.0
	if _main._card_alive() and _card_since < 0.0:
		_card_since = _t
	elif not _main._card_alive():
		_card_since = -1.0
	while not _queue.is_empty() and float(_queue[0]["t"]) <= _t:
		var a: Dictionary = _queue[0]
		if not _run(a):
			break   # 條件還沒到：下一格再試，後面的動作跟著等
		_queue.pop_front()
		_log.append({"do": a["do"], "id": a.get("id", ""), "t": _t, "i": _frames})
		_release(String(a.get("id", "")))
	_t += 1.0 / _fps


## 讓真實時間跟上遊戲時間：每格補睡到 _real0 + 格數 / fps。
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


## 動作的 "resets_at": "15:45" → 今天當地時間 15:45 的 unix 秒（AutoContinue.clock_text 反過來算，提示寫「3:45 PM」）；沒寫 = 0（不知道）。
func _resets_at(a: Dictionary) -> float:
	var s := String(a.get("resets_at", ""))
	if s == "":
		return 0.0
	var hm := s.split(":")
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var local := int(Time.get_unix_time_from_system()) + bias
	return float(local - local % 86400 + int(hm[0]) * 3600 + int(hm[1]) * 60 - bias)


## 某個 id 執行了：等它的動作排進佇列（t = 現在 + dt）。
func _release(id: String) -> void:
	if id == "":
		return
	for a in _deferred.duplicate():
		if String(a["after"]) == id:
			_deferred.erase(a)
			var b: Dictionary = a.duplicate()
			b["t"] = _t + float(a.get("dt", 0.0))
			_queue.append(b)
	_queue.sort_custom(func(x, y): return float(x["t"]) < float(y["t"]))


func _run(a: Dictionary) -> bool:
	var tailer: EventTailer = _main.tailer
	match String(a["do"]):
		"session":
			var until := _resets_at(a)
			if bool(_tl.get("limit_nap", false)) and _main._auto != null:   # 真的遊戲：SessionUsage.updated 先接 AutoContinue
				_main._auto.on_session(float(a["pct"]), until)
			_main._on_session_usage(float(a["pct"]), until)
		"weekly":   # key "all"（預設）= Weekly 那格、"fable" = Fable 那格
			var key := String(a.get("key", SessionUsage.WEEKLY_ALL))
			var w_until := _resets_at(a)
			if bool(_tl.get("limit_nap", false)) and _main._auto != null:
				_main._auto.on_weekly(key, float(a["pct"]), w_until)
			_main._on_weekly_usage(key, float(a["pct"]), w_until)
		"count":
			_count += int(a["n"])
			tailer._dispatch({"event": "count", "n": int(a["n"]), "count": _count})
		"tick":
			tailer._dispatch({"event": "tick", "sessions": 1})
		"queue":   # 縮時（「4 小時後」）：一陣幣幾秒吃完（CoinQueue.burst_drain_sec，只改記憶體；遊戲預設 5 秒）。2026-11-06 David：填血條時要一直在吃、一級一級變胖
			_main.hen.queue.burst_drain_sec = float(a.get("burst_drain_sec", 5.0))
		"claude":   # Claude 在忙／在等你／閒著（雞想事情；2026-10-18 David）：state = busy / waiting / idle
			tailer._dispatch({"event": "claude", "state": String(a.get("state", "busy"))})
		"egg":
			tailer._dispatch({"event": "egg"})
		"hatch":
			if _main._egg == null or _main._egg.hatching or _egg_since < 0.0:
				return false
			if _t - _egg_since < float(a.get("min_egg_age", 0.0)):
				return false
			_hatch(String(a["item"]))
		"dismiss_card":
			if not _main._card_alive() or _t - _card_since < float(a.get("min_card_age", 0.0)):
				return false
			_main._dismiss_card()
		"outfit":
			_outfit(a["items"], bool(a.get("flash", true)), String(a.get("show", "auto")))
		"grant":
			var item: Dictionary = tailer.prizes.by_id[String(a["item"])]
			tailer._dispatch({"event": "item_granted", "item_id": String(a["item"]), "rarity": String(item.rarity), "via": String(a.get("via", "egg"))})
			_fit_card_text()
		"own":
			_own(a.get("items", []), bool(a.get("new", false)), int(a.get("count", 1)))
		"preview":
			for id in a.get("items", []):
				_main._on_preview_toggled(tailer.prizes.by_id[String(id)])
		"confirm":
			_main._on_wear_requested()
		"cancel":
			_main._on_preview_cancelled()
		"flash":
			_main.hen.flash_accessories()
		"hover":   # 當作滑鼠移到蛋上（錄影視窗在螢幕外，真的滑鼠碰不到）；on false = 拿開
			_main.egg_hover_override = 1 if bool(a.get("on", true)) else 0
		"dashboard":
			_dashboard(bool(a.get("on", true)))
	return true


## 收藏視窗（Dashboard 是另一個 OS 視窗，不在主視窗的截圖裡）：開著時每格另存 d_%05d.png 給合成腳本疊到桌面左邊。
## 先把劇本 "collection" 列的物品放進收藏庫（只在記憶體），標籤照 "dash_labels" 換成英文（Dashboard 每次 refresh 都重建，所以每格再換一次）。
func _dashboard(on: bool) -> void:
	var inv: Inventory = _main.tailer.inventory
	if not on:
		if _main._dash != null and _main._dash.visible:
			_main._dash.close()
		return
	for id in _tl.get("collection", []):
		inv.items[String(id)] = maxi(int(inv.items.get(String(id), 0)), 1)
	inv.eggs_opened = maxi(inv.eggs_opened, int(_tl.get("eggs_opened", 0)))
	_main._open_dashboard()
	var pos: Array = _tl.get("dashboard_screen_pos", [80, 80])
	_main._dash.position = Vector2i(int(pos[0]), int(pos[1]))
	if bool(_tl.get("offscreen", false)):   # 錄影視窗在螢幕外：收藏視窗也擺過去（在它右邊），不在 David 桌面上跳出來
		_main._dash.position = DisplayServer.window_get_position() + Vector2i(DisplayServer.window_get_size().x + 40, 0)
	_english(_main._dash)


## 回傳有沒有改到字（有 = 這格之前還是中文）。
func _english(node: Node) -> bool:
	var labels: Dictionary = _tl.get("dash_labels", {})
	if labels.is_empty():
		return false
	var changed := false
	if node is Label or node is Button:
		var txt: String = node.text
		if labels.has(txt):
			node.text = labels[txt]
			changed = true
		elif txt.begins_with("開蛋 "):   # "開蛋 N · 合成 N"
			node.text = txt.replace("開蛋", "Eggs opened").replace("合成", "Crafted")
			changed = true
		elif txt.begins_with("試穿：") or txt.begins_with("試脫："):   # 試穿那一排：「試穿：巫師帽、墨鏡｜試脫：領結」（名字已換英文）
			node.text = txt.replace("試穿：", "Trying on: ").replace("試脫：", "Taking off: ").replace("｜", "  |  ").replace("、", ", ")
			changed = true
	for c in node.get_children():
		changed = _english(c) or changed
	return changed


## 跟 Main._open_egg 一樣破殼，只是獎品由劇本指定（tail 模式本來是本地擲骰）。
func _hatch(item_id: String) -> void:
	var tailer: EventTailer = _main.tailer
	var e: Egg = _main._egg
	e.hatched.connect(func() -> void:
		tailer._dispatch({"event": "egg_opened"})
		var item: Dictionary = tailer.prizes.by_id[item_id]
		tailer._dispatch({"event": "item_granted", "item_id": item_id, "rarity": String(item.rarity), "via": "egg"})
		_fit_card_text(), CONNECT_ONE_SHOT)
	_main.egg_hover_override = -1
	if e.juicy():
		e.burst.connect(_main.hen.hop, CONNECT_ONE_SHOT)
	else:
		_main.hen.hop()
	e.hatch(_main.hen.texture_for("egg_hatch_6.png", false))


## 英文名比中文長：兩行的名字縮小字級、稀有度往下挪，免得超出 120×64 的卡（卡面會裁掉超出去的字）。
## 一行放不下：差一點就把字縮小，差很多就在最後一個空白斷成兩行。
func _fit_card_text() -> void:
	if not _main._card_alive():
		return
	var labels: Array = []
	for c in _main._card._front.get_children():   # 名稱、稀有度在正面色塊底下（PrizeCard 2026-10-16 改成正反兩面）
		if c is Label:
			labels.append(c)
	if labels.size() < 2:
		return
	var name_l: Label = labels[0]
	var text := String(name_l.text)
	if not text.contains("\n"):
		# Label 會自己撐到放得下整行字（size 不能小於最小尺寸）：拿卡上真的有的寬度比
		var room := PrizeCard.CARD.x - name_l.position.x - 6.0
		var w := name_l.get_minimum_size().x
		if w <= room:
			return
		if not text.contains(" ") or w <= room * 1.2:
			name_l.label_settings = name_l.label_settings.duplicate()
			name_l.label_settings.font_size = maxi(int(floor(16.0 * room / w)), 11)
			return
		var at := text.rfind(" ")
		name_l.text = text.substr(0, at) + "\n" + text.substr(at + 1)
	name_l.label_settings = name_l.label_settings.duplicate()
	name_l.label_settings.font_size = 14
	name_l.position = Vector2(52.0, 4.0)
	name_l.size = Vector2(66.0, 38.0)
	labels[1].position = Vector2(52.0, 43.0)


## 換一整套裝：先卸下帽／臉／頸，再穿上清單裡的（收藏庫只在記憶體）。flash = 換完閃一下（雷射眼之類）。
## show："auto" = 照 juice.equip 演（變身或掉下來），"none" = 直接換好（開場先擺好的那套）。
func _outfit(ids: Array, flash := true, show := "auto") -> void:
	var tailer: EventTailer = _main.tailer
	var inv: Inventory = tailer.inventory
	for slot in ["hat", "face", "neck"]:
		inv.unequip(slot)
	for id in ids:
		var item: Dictionary = tailer.prizes.by_id[String(id)]
		inv.items[String(id)] = maxi(int(inv.items.get(String(id), 0)), 1)
		inv.equip(PrizeTable.slot_of(item), item)
	_main._apply_equipment(show)
	if flash:
		_main.hen.flash_accessories()
	if _main._dash != null and _main._dash.visible:
		_main._dash.refresh()   # 裝備勾勾跟著換


## 收藏庫（只在記憶體）先放這幾件：new = 標成沒看過（收藏頁的 NEW、≡ 的紅點）；count = 至少幾件（重複的獎品卡蓋 ×N）。
func _own(ids: Array, new := false, count := 1) -> void:
	var inv: Inventory = _main.tailer.inventory
	for id in ids:
		inv.items[String(id)] = maxi(int(inv.items.get(String(id), 0)), count)
		if new:
			inv.unseen[String(id)] = true
	_main._update_new_dot()
	if _main._dash != null and _main._dash.visible:
		_main._dash.refresh()


func _capture() -> void:
	if not _ready_to_run or _skip or _frames >= _total:
		return
	var img := get_root().get_texture().get_image()
	img.save_png(_out.path_join("f_%05d.png" % _frames))
	var m := {"i": _frames, "w": img.get_width(), "h": img.get_height(), "lv": _main.hen.level,
		"shown": _main.hen.shown_level(), "state": _main.hen.state}
	if _main._dash != null and _main._dash.visible:
		m["dash"] = true
		if not _english(_main._dash):   # 這格畫出來前視窗又重建過（還是中文）：不存，合成時沿用上一格
			_main._dash.get_texture().get_image().save_png(_out.path_join("d_%05d.png" % _frames))
	if _main.hen.visible:   # 雞（含帽子、轉圈、飛起來）實際佔的範圍（視窗 px）：審片腳本檢查有沒有出框
		var hb: Rect2 = _main.world.get_global_transform() * _main.hen.visual_box_world()
		m["hen_box"] = [snappedf(hb.position.x, 0.1), snappedf(hb.position.y, 0.1), snappedf(hb.end.x, 0.1), snappedf(hb.end.y, 0.1)]
	if _main.hen._use_rig:
		m["body"] = _main.hen._rig.level   # 畫面上真的是哪一級的身體（只有閒著才換，吃到一半升級會落後 lv）
	if _main._session_live:
		m["pct"] = _main._usage_bar.shown_pct()   # 合成的大字 % 照抄這格底欄血條填到的值（血條慢慢填，大字跟著數上去）
		m["target_pct"] = _main._session_pct
	if _main._egg != null:
		var egg: Egg = _main._egg
		var p: Vector2 = egg.get_global_transform_with_canvas() * egg.get_rect().get_center()
		m["egg"] = [p.x, p.y]
	if _main._card_alive():
		var card: Control = _main._card
		var q: Vector2 = card.get_global_transform_with_canvas() * (PrizeCard.CARD / 2.0)
		m["card"] = [q.x, q.y]
	_meta.store_line(JSON.stringify(m))
	_frames += 1
	if _frames >= _total:
		_meta.close()
		var f := FileAccess.open(_out.path_join("actions.json"), FileAccess.WRITE)
		f.store_string(JSON.stringify(_log, "  "))
		f.close()
		if not _queue.is_empty() or not _deferred.is_empty():
			push_warning("[trailer] 有動作沒跑到：%s %s" % [_queue, _deferred])
		print("[trailer] %d frames -> %s（最大落後 %.1f ms）" % [_frames, _out, _max_lag / 1000.0])
		quit(0)
