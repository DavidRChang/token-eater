class_name EventTailer
extends Node
## 讀 events.jsonl（DESIGN.md §10 契約 schema 3）：
## 啟動時從檔尾回找最後一筆 start 還原快照，之後只 tail 新行；
## 壞行、未知 event 一律跳過；檔案被輪替（變小）就重開；
## 超過 3 × heartbeat_sec 沒任何事件 → offline，再收到事件 → online。

signal snapshot(level: int, progress: float, egg_pending: bool, count: int)
signal tick(sessions: int)
signal count(n: int, total: int)
signal fatness(level: int, progress: float)
signal deflate(deflate_total: int)
signal egg
signal egg_opened
signal item_granted(item_id: String, rarity: String, via: String)
signal craft_failed(reason: String)   # 合成不合規則（同 TokenEngine）：Main 解開收藏頁
signal outfit_changed   # 測試用的 outfit 事件換好了裝（tools/juice_test.ps1）：Main 照收藏頁按「穿上」那樣演
signal craft_demo(ids: Array, open_egg: bool)   # 測試用的 craft 事件（tools/craft_test.ps1 -Auto）：Main 照玩家在收藏頁合成那樣演；open_egg = 生出來的合成蛋也替玩家點開
signal offline
signal online
signal schema_mismatch(schema: int)
signal claude_state(state: String)   # claude 事件：Claude 在忙／在等你／閒著（同 TokenEngine）；start / stop 一律回到閒著
signal sessions_changed(n: int)      # sessions 事件：同時在忙／在等你的 session 有幾個（同 TokenEngine，大餐牌子）；start / stop 回到 0
signal subagents(n: int)             # subagents 事件：在跑的子 agent 有幾個（同 TokenEngine，小雞）

const SCHEMA := 3
const POLL_SEC := 0.25

var path: String
var heartbeat_sec := 30.0
var from_start := false

var prizes: PrizeTable          # 與 TokenEngine 同名：Main 透過 source 取用
var inventory: Inventory        # tail 模式只在記憶體（path 空），不碰玩家的 inventory.json
var _rng := RandomNumberGenerator.new()
var _egg_pending := false   # 窩裡有沒開殼的蛋（最多一顆）；依快照 / egg / egg_opened 追蹤，供 open_egg 模擬開殼
var _pos := 0
var _buf := ""
var _poll := 0.0
var _last_event_msec := 0
var _is_offline := false
var _stopped := false
var _claude := "idle"


func start(p: String, hb_sec: float, replay_from_start: bool, repo_root: String) -> void:
	path = p
	heartbeat_sec = hb_sec
	from_start = replay_from_start
	prizes = PrizeTable.new(repo_root.path_join("prizes.json"))
	if not prizes.valid:
		push_error("獎品目錄無法使用（%s）" % prizes.error)
	inventory = Inventory.new("")
	prizes.refresh_custom_pets(inventory)   # players' own pets in <data_dir>/custom_pets/ (CustomPets)
	_rng.randomize()
	_last_event_msec = Time.get_ticks_msec()
	_restore()


## 點蛋開殼：tail 模式沒有後端，本地清掉那顆、本地擲骰，依序發 egg_opened、item_granted（與 TokenEngine.open_egg 同介面同順序）。
func open_egg() -> void:
	if not _egg_pending:
		return
	_egg_pending = false
	var item := prizes.roll(_rng, inventory.unlocked_pets(prizes))   # 已解鎖的寵物不再擲
	if not item.is_empty():
		inventory.eggs_opened += 1
		inventory.grant(item, prizes.has_art(item))
	egg_opened.emit()
	if not item.is_empty():
		item_granted.emit(String(item.id), String(item.rarity), "egg")


## 合成（本地模擬，同 TokenEngine.craft）。
func craft(ids: Array) -> void:
	var item := inventory.craft(prizes, _rng, ids)
	if item.is_empty():
		craft_failed.emit("rules")
		return
	item_granted.emit(String(item.id), String(item.rarity), "craft")


func _restore() -> void:
	_buf = ""
	_pos = 0
	if not FileAccess.file_exists(path):
		push_warning("事件檔不存在：%s（等待後端建立）" % path)
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_warning("無法開啟事件檔：%s" % path)
		return
	if from_start:
		# 回放模式：從頭把所有事件當新事件播（--replay 的輸出沒有 start）。
		f.close()
		return
	var text := f.get_as_text()
	_pos = f.get_length()
	f.close()
	var lines := text.split("\n", false)
	for i in range(lines.size() - 1, -1, -1):
		var ev = _parse(lines[i])
		if ev != null and ev.get("event") == "start":
			_apply_snapshot(ev, _egg_in(ev))
			return
	print("[tailer] 檔內沒有 start 快照，從 Lv1 開始")


func _process(delta: float) -> void:
	_poll += delta
	if _poll >= POLL_SEC:
		_poll = 0.0
		_read_new()
	if not _is_offline and not _stopped:
		if Time.get_ticks_msec() - _last_event_msec > int(3.0 * heartbeat_sec * 1000.0):
			_is_offline = true
			offline.emit()


func _read_new() -> void:
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var size := f.get_length()
	if size < _pos:
		# 檔案被輪替或清空：從頭來。
		f.close()
		print("[tailer] 事件檔變小，重新讀取")
		_restore()
		return
	if size == _pos:
		f.close()
		return
	f.seek(_pos)
	var bytes := f.get_buffer(size - _pos)
	f.close()
	_pos = size
	_buf += bytes.get_string_from_utf8()
	var parts := _buf.split("\n")
	_buf = parts[parts.size() - 1]  # 最後一段可能是半行，留到下次
	for i in range(parts.size() - 1):
		var ev = _parse(parts[i])
		if ev != null:
			_dispatch(ev)


func _parse(line: String):
	line = line.strip_edges()
	if line.is_empty():
		return null
	var v = JSON.parse_string(line)
	return v if v is Dictionary else null


func _mark_alive() -> void:
	_last_event_msec = Time.get_ticks_msec()
	_stopped = false
	if _is_offline:
		_is_offline = false
		online.emit()


func _dispatch(ev: Dictionary) -> void:
	_mark_alive()
	match String(ev.get("event", "")):
		"start":
			_apply_snapshot(ev, _egg_in(ev))
			_set_claude("idle")
			subagents.emit(0)
			_set_sessions(0)
		"stop":
			# stop 的快照是寫檔那端的認知；tail 模式的開殼是本地模擬（fake_events.py 不知道），蛋以本地為準
			_apply_snapshot(ev, _egg_pending)
			_set_claude("idle")
			subagents.emit(0)
			_set_sessions(0)
			_stopped = true
			_is_offline = true
			offline.emit()
		"heartbeat":
			pass
		"claude":
			var st := String(ev.get("state", "idle"))
			_set_claude(st if st in ClaudeStatus.STATES else "idle")
		"subagents":
			subagents.emit(clampi(int(ev.get("n", 0)), 0, 99))
		"sessions":
			_set_sessions(clampi(int(ev.get("n", 0)), 0, 99))
		"tick":
			tick.emit(int(ev.get("sessions", 1)))
		"count":
			count.emit(int(ev.get("n", 0)), int(ev.get("count", 0)))
		"fatness":
			fatness.emit(int(ev.get("level", 1)), float(ev.get("progress", 0.0)))
		"deflate":
			deflate.emit(int(ev.get("deflate_total", 0)))
		"egg":
			_egg_pending = true
			egg.emit()
		"egg_opened":
			_egg_pending = false
			egg_opened.emit()
		"item_granted":
			# 檔案裡的獎品（fake_events --auto-open）：目錄查得到才算，不認得的 id 跳過
			var item: Dictionary = prizes.by_id.get(String(ev.get("item_id", "")), {})
			if not item.is_empty():
				inventory.grant(item, prizes.has_art(item))
				item_granted.emit(String(item.id), String(ev.get("rarity", item.rarity)), String(ev.get("via", "egg")))
		"outfit":
			_outfit(ev.get("items", []))
		"stock":
			var counts = ev.get("items", {})
			if counts is Dictionary:
				_stock(counts)
		"craft":
			# 測試用（tools/craft_test.ps1 -Auto，後端不會寫）：{"event": "craft", "items": [id...], "open_egg": false}
			# 像玩家開合成視窗、放進這幾件、按「合成」；open_egg：生出來的合成蛋也替玩家點開（-OpenEggs）
			var ids = ev.get("items", [])
			if ids is Array:
				craft_demo.emit(ids, bool(ev.get("open_egg", false)))
		_:
			pass  # 未知事件（舊 coin / egg_check、未來新增）一律跳過


## 測試用（tools/juice_test.ps1，後端不會寫）：{"event": "outfit", "items": [id...]} 換成這一整套帽／臉／頸，
## 像在收藏頁試穿完按「穿上」——沒有的先放進收藏庫（tail 模式只在記憶體）。不認得的 id 跳過。
func _outfit(ids: Array) -> void:
	var target := inventory.equipped.duplicate()
	for slot in Juice.EQUIP_ORDER:
		target[slot] = ""
	for id in ids:
		var item: Dictionary = prizes.by_id.get(String(id), {})
		var slot := PrizeTable.slot_of(item)
		if item.is_empty() or slot == "":
			continue
		inventory.items[String(id)] = maxi(inventory.count_of(String(id)), 1)
		target = Inventory.equip_rules(target, slot, item)
	if inventory.set_equipped(target, prizes):
		outfit_changed.emit()


## 測試用（tools/craft_test.ps1，後端不會寫）：{"event": "stock", "items": {id: 數量}} 把收藏庫裡這幾件直接設成這個數量
## （0 = 拿掉），不演揭曉、不標 NEW——合成要先有 craft_cost 件同稀有度的（tail 模式只在記憶體）。不認得的 id 跳過。
## 收藏頁開著時不會跟著重畫：開收藏頁之前送。
func _stock(counts: Dictionary) -> void:
	var total := 0
	for id in counts:
		if not prizes.by_id.has(String(id)):
			continue
		var n := maxi(int(counts[id]), 0)
		if n > 0:
			inventory.items[String(id)] = n
			total += n
		else:
			inventory.items.erase(String(id))
			inventory.unseen.erase(String(id))
	print("[tailer] stock：收藏庫放好 %d 件（測試用）" % total)
## Claude 的狀態（只有變了才發）。
var _sessions_n := 0


func _set_sessions(n: int) -> void:
	if n != _sessions_n:
		_sessions_n = n
		sessions_changed.emit(n)


## 現在同時開的 session 數（同 TokenEngine）。
func parallel_sessions() -> int:
	return _sessions_n


func _set_claude(st: String) -> void:
	if st != _claude:
		_claude = st
		claude_state.emit(st)


## 快照裡的 eggs_pending（契約是 0/1 整數）→ 窩裡有沒有蛋。
static func _egg_in(ev: Dictionary) -> bool:
	return int(ev.get("eggs_pending", 0)) > 0


## 套用 start / stop 快照；蛋的狀態由呼叫端決定（stop 以本地為準）。
func _apply_snapshot(ev: Dictionary, egg_pending: bool) -> void:
	var schema := int(ev.get("schema", 0))
	if schema != SCHEMA:
		schema_mismatch.emit(schema)
	_egg_pending = egg_pending
	snapshot.emit(int(ev.get("level", 1)), float(ev.get("progress", 0.0)),
		_egg_pending, int(ev.get("count", 0)))
