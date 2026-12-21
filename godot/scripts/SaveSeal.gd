class_name SaveSeal
extends RefCounted
## 打包版存檔封條（2026-11-18 David／Daniel：之後要交易、賣物品，存檔不能用記事本改）。
## state.json / inventory.json / daily_burn.json / pet_bonds.json 寫成 {"data": "<原本的 JSON 字串>", "v": 2, "seal": …, "acct": …}；
## 金鑰是 res://bundle/save_key（tools/build_steam.py 從 repo 外的 secrets.json 放進去，包在加密的 pck 裡，不進 git）。
## data 被改過、封條不對、或是沒封條的舊檔 → 當成讀不到（GameState / Inventory 會退回 .bak，都不行就從零開始），
## 原檔另存一份 .rejected 備查。開發版（repo 根的存檔、沒有 save_key）照舊寫明文、不檢查。
## 擋得住手改存檔、把兩個存檔拼裝；擋不住整包備份還原重抽、也擋不住從遊戲裡挖出金鑰的人——
## 能交易的物品要以 Steam Inventory（伺服器）為準（Inventory.gd：M4）。
##
## v2 (2026-12-18 security pass): the seal is bound to WHO and WHERE, so a save copied from another player is refused.
##   "seal" = HMAC(key, "m|<this machine>|" + data)      machine scope: OS.get_unique_id() (never written anywhere)
##   "acct" = HMAC(key, "s|<Steam ID>|" + data)          account scope: only when Steam told us who is playing (set_account)
## A file is accepted when EITHER seal checks out here: same machine (also when Steam is offline / not started yet),
## or same Steam account (the player's own save restored on a new PC). Another player's file fails both.
## Old v1 files (one unscoped "seal" = HMAC(key, data), builds up to 2026-12-17) are still accepted while
## accept_legacy is true, so nobody loses progress on this update; the next save rewrites them as v2.
## Turn accept_legacy off in a later build, once the players of the v1 builds have launched a v2 build once.
## Dev / tests without a key (enabled() false): plain JSON in, plain JSON out, exactly as before.

const KEY_FILE := "save_key"
const VERSION := 2

static var _key := PackedByteArray()
static var _key_read := false
static var _account := ""           # Steam ID of the player (Main after steamInitEx); "" = unknown this launch
static var _machine = null          # OS.get_unique_id(), read once; tests override with use_test_machine
static var accept_legacy := true    # v1 (unscoped) seals still open (one-time migration; see the header)


## 測試用（tests/test_saveseal.gd）：開發版沒有 bundle/save_key，直接給一把；給空的 = 關掉封條。
static func use_test_key(k: PackedByteArray) -> void:
	_key = k
	_key_read = true


## Tests: pretend to be this machine ("" = a platform with no device id).
static func use_test_machine(m: String) -> void:
	_machine = m


## Main, right after Steam started (SteamItems.boot): the Steam ID of the logged-in player. "" / "0" = unknown.
static func set_account(steam_id: String) -> void:
	_account = "" if steam_id == "0" else steam_id


static func enabled() -> bool:
	return not _get_key().is_empty()


static func _get_key() -> PackedByteArray:
	if not _key_read:
		_key_read = true
		if AppConfig.shipped() and FileAccess.file_exists(AppConfig.bundle_dir().path_join(KEY_FILE)):   # open-source edition: no key = plain saves
			var f := FileAccess.open(AppConfig.bundle_dir().path_join(KEY_FILE), FileAccess.READ)
			if f != null:
				_key = f.get_buffer(f.get_length())
			if _key.size() < 32:
				_key = PackedByteArray()
				push_error("[save] 打包版沒有存檔金鑰（%s）：存檔不封條" % KEY_FILE)
	return _key


static func _machine_id() -> String:
	if _machine == null:
		_machine = OS.get_unique_id()   # Windows: hardware profile GUID; macOS: IOPlatformUUID; "" where there is none
	return String(_machine)


static func _hmac(text: String) -> String:
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, _get_key(), text.to_utf8_buffer()).hex_encode()


## v1: unscoped (what builds up to 2026-12-17 wrote).
static func _mac(text: String) -> String:
	return _hmac(text)


static func _mac_machine(text: String) -> String:
	return _hmac("m|%s|%s" % [_machine_id(), text])


static func _mac_account(text: String) -> String:
	return _hmac("s|%s|%s" % [_account, text])


## 要寫進檔案的樣子：沒有金鑰就原樣。
static func wrap(obj: Dictionary) -> Dictionary:
	if not enabled():
		return obj
	var text := JSON.stringify(obj)
	var out := {"data": text, "v": VERSION, "seal": _mac_machine(text)}
	if _account != "":
		out["acct"] = _mac_account(text)
	return out


## 讀出來的 JSON（PyCompat.read_json 的結果）→ 存檔內容；封條不對回 null，並把原檔另存 .rejected。
static func unwrap(raw, path: String):
	if not enabled():
		return raw
	if raw is Dictionary and raw.get("data") is String and _verified(raw):
		var inner = JSON.parse_string(raw["data"])
		if inner is Dictionary:
			return inner
	if raw != null:
		print("[save] %s 封條不對（被改過、別人的存檔或是舊版存檔），不採用；原檔另存 %s.rejected" % [path.get_file(), path.get_file()])
		DirAccess.copy_absolute(path, path + ".rejected")
	return null


## The seal(s) on raw check out for this machine or this Steam account (v2), or it is a valid v1 file while
## accept_legacy is on. A v2 file never falls back to the v1 rule (no downgrade by editing "v").
static func _verified(raw: Dictionary) -> bool:
	var text: String = raw["data"]
	if raw.has("v"):
		if not (raw.get("v") is float or raw.get("v") is int) or int(raw["v"]) != VERSION:
			return false
		if raw.get("seal") is String and raw["seal"] == _mac_machine(text):
			return true
		return _account != "" and raw.get("acct") is String and raw["acct"] == _mac_account(text)
	return accept_legacy and raw.get("seal") is String and raw["seal"] == _mac(text)
