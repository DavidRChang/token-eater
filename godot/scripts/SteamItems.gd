class_name SteamItems
extends Node
## Steam Inventory Service（2026-11-18，DESIGN §07；Daniel P1「計時器移到 Steam」）：蛋裡是什麼、合成出什麼都由 Steam 決定，
## 收藏以 Steam 為準。Steam 那邊的設定（itemdef）由 tools/steam_itemdefs.py 從 prizes.json 產生、David 上傳到 Steamworks：
##   playtime_def（playtimegenerator）→ 每個稀有度的 generator（權重 = 機率）→ 物品；合成 = 稀有度 generator 的 exchange 配方。
## 這支只包 GodotSteam 的呼叫，結果用訊號回報；TokenEngine 決定什麼時候要（倒數到了才 request_drop）、怎麼演。
## _steam 不寫型別：真的是 Engine.get_singleton("Steam")，測試是假的（同名方法、同名訊號，tests/test_steam.gd）。
## 所有 result handle 一律明講（GodotSteam 的 inventory_handle 是共用欄位，每次呼叫都會被蓋掉）。

signal dropped(prize_id: String, iid: String)    # TriggerItemDrop 掉了一件；prize_id 空 = 目錄裡沒有這個 itemdef
signal drop_empty(reason: String)                # 沒掉："not_yet"（Steam 說時間還沒到）/ "error" / "offline"
signal exchanged(prize_id: String, iid: String)  # 合成成功：拿到的那件
signal exchange_failed(reason: String)
signal synced(owned: Array)                      # 整個收藏庫：[{prize_id, iid, def, qty}]（prize_id 空 = 目錄沒有）

const APP_ID := 5574930       # Token Eater 的 Steam app id（prizes.json 的 steam.app_id 給 tools/steam_itemdefs.py 用，兩邊一樣）
## 試玩版自己的 app id（2026-12-04 David：Steam 商店頁的 Download Demo）：Steamworks 正式版頁面「All associated packages, DLC,
## demos and tools」→「Add Demo」建好之後填這裡。0 = 還沒建：build_steam.py --demo 不給包。試玩版不走 Steam 收藏庫（AppConfig.demo）。
const DEMO_APP_ID := 5815970   # Token Eater Demo（David 12-04 Add Demo 建的，沒開獨立商店頁）


## 這個執行檔在 Steam 上是哪個 app（開機自動打開的 steam://rungameid 用）。
static func app_id() -> int:
	return DEMO_APP_ID if AppConfig.demo() and DEMO_APP_ID > 0 else APP_ID


## Steam DRM launch guard (2026-12-18 security pass). Main._ready calls this FIRST, before steamInitEx: a shipped build
## that was not started by Steam (exe double-clicked, copied elsewhere) asks Steam to start it properly and quits
## (SteamAPI_RestartAppIfNecessary: Steam opens if needed, checks the licence, launches the game again). Returns true =
## quit now. Never in a dev run / headless test (not shipped). A steam_appid.txt next to the exe turns it off (Valve's
## rule) - local test runs of a packaged build put one there; tools/build_steam.py refuses to ship one.
## Must run before steamInitEx: GodotSteam sets SteamAppId for its own init, which would make Steam think we were launched by it.
static func relaunch_through_steam() -> bool:
	var steam = Engine.get_singleton("Steam") if Engine.has_singleton("Steam") else null
	return relaunch_needed(steam, AppConfig.shipped(), app_id())


## The rule, without the engine (tests give a fake Steam and say whether this is a shipped build).
static func relaunch_needed(steam, is_shipped: bool, app: int) -> bool:
	if not is_shipped or steam == null or not steam.has_method("restartAppIfNecessary"):
		return false
	var again := bool(steam.restartAppIfNecessary(app))
	if again:
		print("[steam] not started by Steam: asking Steam to launch app %d, quitting this copy" % app)
	return again
const RESULT_OK := 1          # EResult k_EResultOK
const RESULT_EXPIRED := 27    # k_EResultExpired：GetAllItems 回的是快取，內容照樣能讀
const FLAG_REMOVED := 1 << 8  # k_ESteamItemRemoved
const FLAG_CONSUMED := 1 << 9 # k_ESteamItemConsumed

var available := false        # Steam 有啟動、目錄的 Steam 編號能用
var reason := ""              # 不能用的原因（給狀態列、log）
var _steam = null
var _prizes: PrizeTable
var _jobs := {}               # handle -> {"kind": "drop" | "sync" | "exchange", "seq": int}
var _mutation := 0            # 掉落、合成每完成一次 +1：比它早要的收藏庫清單過時了，重要一次
var _pump := true             # 真的 Steam：每格叫 run_callbacks（測試的假 Steam 自己決定什麼時候回）
var _expect := {}             # instance id -> {"present": bool, "until": msec}：我們自己的掉落／合成／GenerateItems 剛生出（或用掉）的；
                              # 清單要跟它們對得上才收（2026-11-18 真機：變動後幾分鐘內 GetAllItems 回的是舊快取，EResult 照樣 OK）
var _sync_again := -1.0       # 幾秒後再要一次清單（-1 = 不用）：剛開機送不出去、Steam 回了舊快取

const EXPECT_SEC := 600.0     # 對不上的等多久就不管了（例如剛掉的那件玩家馬上交易掉）
const STALE_RETRY_SEC := 60.0


## 啟動 Steam（GodotSteam 的 steamInitEx）。回傳 {"steam": 單例或 null, "reason": 失敗原因}。
## 給 app_id：Steam 不必從 Steam 用戶端啟動也認得這是哪個遊戲（開發期、直接點 exe），一樣記遊玩時間、一樣要擁有這個遊戲。
static func boot(app_id: int) -> Dictionary:
	if not Engine.has_singleton("Steam"):
		return {"steam": null, "reason": "GodotSteam 沒裝（python tools/get_godotsteam.py）"}
	var s = Engine.get_singleton("Steam")
	var r: Dictionary = s.steamInitEx(app_id, false)
	if int(r.get("status", -1)) != 0:
		return {"steam": null, "reason": "Steam 沒開或沒登入（%s）" % String(r.get("verbal", ""))}
	return {"steam": s, "reason": ""}


## Main 開機時給：steam = boot() 的單例（失敗 null，why = 原因）。pump = 每格叫 run_callbacks（測試的假 Steam 給 false）。
func setup(steam, why := "", pump := true) -> void:
	_steam = steam
	_pump = pump
	reason = why if steam == null else ""


## TokenEngine 讀完目錄後接上（目錄的 Steam 編號有錯也算不能用）。
func attach(prizes: PrizeTable) -> void:
	_prizes = prizes
	if _steam != null and prizes.steam_error != "":
		reason = "prizes.json 的 Steam 編號：" + prizes.steam_error
	available = _steam != null and reason == ""
	if available and not _steam.inventory_result_ready.is_connected(_on_result_ready):
		_steam.inventory_result_ready.connect(_on_result_ready)
	print("[steam] %s" % ("收藏庫連上 Steam" if available else "不能用：" + reason))


## 開發用（--steam-grant=1002x10,1006）：Steam 的 GenerateItems 給自己這些 itemdef（只對 Steamworks 合作夥伴群組的帳號有用），
## 好了自己同步一次。
func dev_grant(spec: String) -> void:
	if not _online():
		return
	var defs := PackedInt64Array()
	var qty := PackedInt32Array()
	for part in spec.split(",", false):
		var kv := part.split("x")
		defs.append(int(kv[0]))
		qty.append(int(kv[1]) if kv.size() > 1 else 1)
	print("[steam] 開發用：GenerateItems %s" % spec)
	_start(_steam.generateItems(defs, qty), "grant", null)


## The GodotSteam singleton this node pumps (null = Steam did not start). Telemetry / AbTest / SaveSeal use it too.
func api():
	return _steam


func shutdown() -> void:
	if _steam != null and _pump:
		_steam.steamShutdown()
	available = false


func _process(delta: float) -> void:
	if _pump and _steam != null:
		_steam.run_callbacks()
	if _sync_again >= 0.0:
		_sync_again -= delta
		if _sync_again < 0.0:
			sync()


func _online() -> bool:
	return available and _steam.loggedOn()


## 倒數到了：請 Steam 掉一件（Steam 自己再算一次遊玩時間夠不夠）。結果 → dropped / drop_empty。
func request_drop() -> void:
	if not _online():
		drop_empty.emit("offline")
		return
	_start(_steam.triggerItemDrop(_prizes.playtime_def), "drop", drop_empty)


## 整個收藏庫（結果 → synced）。Steam 有頻率限制（太勤會回快取），呼叫端自己節流。
## 2026-11-18 真機：剛啟動 Steam 時 GetAllItems 會當場拒絕（handle 0）→ 5 秒後再要。
func sync() -> void:
	if not _online():
		return
	_sync_again = -1.0
	var h: int = _steam.getAllItems()
	if h == 0:
		print("[steam] 收藏庫清單送不出去，5 秒後再要")
		_sync_again = 5.0
		return
	_jobs[h] = {"kind": "sync", "seq": _mutation}


## 合成：picks（instance id 字串 -> 用掉幾個；同一件可能是一疊）換一件 to_def（稀有度 generator，配方在 Steam 那邊驗）。
## 結果 → exchanged / exchange_failed。
func exchange(to_def: int, picks: Dictionary) -> void:
	if not _online():
		exchange_failed.emit("offline")
		return
	var ids := PackedInt64Array()
	var qty := PackedInt32Array()
	for iid in picks:
		ids.append(String(iid).to_int())
		qty.append(int(picks[iid]))
	_start(_steam.exchangeItems(PackedInt64Array([to_def]), PackedInt32Array([1]), ids, qty), "exchange", exchange_failed)


## handle 0 = Steam 當場就拒絕了（沒開、參數錯）。
func _start(handle: int, kind: String, fail: Variant) -> void:
	if handle == 0:
		print("[steam] %s 送不出去" % kind)
		if fail is Signal:
			(fail as Signal).emit("error")
		return
	_jobs[handle] = {"kind": kind, "seq": _mutation}


func _on_result_ready(result: int, handle: int) -> void:
	if not _jobs.has(handle):
		return   # 不是我們要的（別的呼叫、或已經處理過）
	var job: Dictionary = _jobs[handle]
	_jobs.erase(handle)
	var ok: bool = result == RESULT_OK or (result == RESULT_EXPIRED and String(job.kind) == "sync")
	var rows: Array = _steam.getResultItems(handle) if ok else []
	_steam.destroyResult(handle)
	if ok and String(job.kind) != "sync":
		_remember(rows)
	match String(job.kind):
		"drop":
			_mutation += 1
			var got := _granted(rows)
			if not ok:
				print("[steam] 掉落失敗（EResult %d）" % result)
				drop_empty.emit("error")
			elif got.is_empty():
				drop_empty.emit("not_yet")
			else:
				if got.size() > 1:
					print("[steam] 一次掉了 %d 件，只演第一件（其他的下次同步出現在收藏頁）" % got.size())
				dropped.emit(String(got[0].prize_id), String(got[0].iid))
		"exchange":
			_mutation += 1
			var got := _granted(rows)
			if not ok or got.is_empty():
				print("[steam] 合成被拒（EResult %d）" % result)
				exchange_failed.emit("rejected")
			else:
				exchanged.emit(String(got[0].prize_id), String(got[0].iid))
		"grant":
			_mutation += 1
			print("[steam] GenerateItems %s（EResult %d）" % ["好了" if ok else "失敗", result])
			sync()
		"sync":
			if not ok:
				print("[steam] 收藏庫讀取失敗（EResult %d），30 秒後再要" % result)
				_sync_again = 30.0
			elif int(job.seq) != _mutation:
				sync()   # 要清單之後又掉了／合成了：這份是舊的，重要
			elif _stale(rows):
				# 2026-11-18 真機：掉落／合成完馬上要清單，Steam 回了之前的快取（EResult 照樣 OK、時間戳也是新的）→ 不收，等一下再要。
				# 不擋的話：剛生的蛋會被當成「Steam 沒有那件」收掉、合成掉的 10 件又跑回收藏。
				print("[steam] Steam 回的清單還沒算進剛才的掉落／合成（快取），%.0f 秒後再要" % STALE_RETRY_SEC)
				_sync_again = STALE_RETRY_SEC
			else:
				synced.emit(_granted(rows))


## 我們自己的變動（掉落、合成、GenerateItems 的結果）：生出來的應該出現在之後的清單、用掉的不該再出現。
func _remember(rows: Array) -> void:
	var until := Time.get_ticks_msec() + int(EXPECT_SEC * 1000.0)
	for row in rows:
		if not (row is Dictionary):
			continue
		var gone := int(row.get("flags", 0)) & (FLAG_REMOVED | FLAG_CONSUMED) != 0 or int(row.get("quantity", 0)) <= 0
		_expect[str(int(row.get("item_id", 0)))] = {"present": not gone, "until": until}


## 這份清單是不是還沒算進我們剛才的變動（舊快取）。對得上就把記著的清掉；太久的不管。
func _stale(rows: Array) -> bool:
	var have := {}
	for got in _granted(rows):
		have[String(got.iid)] = true
	var now := Time.get_ticks_msec()
	var stale := false
	for iid in _expect.keys():
		var e: Dictionary = _expect[iid]
		if now > int(e.until):
			_expect.erase(iid)
		elif bool(e.present) != have.has(iid):
			stale = true
	if not stale:
		_expect.clear()
	return stale


## result 裡實際在玩家手上的物品（被移除、被用掉的不算）：[{prize_id, iid, def, qty}]。
func _granted(rows: Array) -> Array:
	var out: Array = []
	for row in rows:
		if not (row is Dictionary):
			continue
		var flags := int(row.get("flags", 0))
		var qty := int(row.get("quantity", 0))
		if flags & (FLAG_REMOVED | FLAG_CONSUMED) or qty <= 0:
			continue
		var def := int(row.get("item_definition", 0))
		var item := _prizes.item_for_def(def)
		if item.is_empty():
			print("[steam] 收藏庫有目錄裡沒有的 itemdef %d（新版才有的物品？）" % def)
		out.append({"prize_id": String(item.get("id", "")), "iid": str(int(row.get("item_id", 0))), "def": def, "qty": qty})
	return out
