class_name ClaudeSettings
extends RefCounted
## 「自動繼續 Claude」開關要動的那一行 Claude Code 設定（2026-11-16 Daniel；玩家在同意對話框按「允許」之後才碰）。
## Claude Code 2.1.234 起內建「額度重置後自動接著做」，設定鍵 autoContinueAtUsageLimit（~/.claude/settings.json），沒寫 = 開著（預設）。
## 只有玩家自己關掉過（寫了 false）才需要改：先把整個檔備份到遊戲資料夾，再只把那個 false 換成 true——
## 文字取代、不重新序列化 JSON（鍵的順序、數字格式、縮排、換行都不動）。沒有這個鍵、已經是 true、或檔案讀不懂 → 一個字都不寫。
## 開關關掉時（restore）：只有當初是我們改的（AppConfig.auto_flipped）、而且現在還是 true，才換回 false。

const KEY := "autoContinueAtUsageLimit"
const BACKUP := "claude_settings_backup.json"

static var _re: RegEx


static func _regex() -> RegEx:
	if _re == null:
		_re = RegEx.create_from_string("(\"" + KEY + "\"\\s*:\\s*)(true|false)\\b")
	return _re


static func settings_path(claude_dir: String) -> String:
	return claude_dir.path_join("settings.json")


## 設定檔裡這個鍵現在是什麼："missing"（沒寫 = 預設開著）/ "true" / "false" / "ambiguous"（出現不只一次：不碰）。
static func state_of(text: String) -> String:
	var ms := _regex().search_all(text)
	if ms.is_empty():
		return "missing"
	if ms.size() > 1:
		return "ambiguous"
	return ms[0].get_string(2)


## 把唯一那個值換成 to，其他字元原封不動；換不了（沒有、不只一個、已經是 to）回 ""。
static func flip_text(text: String, to: bool) -> String:
	var ms := _regex().search_all(text)
	if ms.size() != 1:
		return ""
	var m: RegExMatch = ms[0]
	var want := "true" if to else "false"
	if m.get_string(2) == want:
		return ""
	return text.substr(0, m.get_start(2)) + want + text.substr(m.get_end(2))


## 開關打開：需要時把 false 改成 true（先備份）。回傳 {flipped: 改了沒, error: 給玩家看的原因（空 = 沒事）}。
static func enable(claude_dir: String, data_dir: String) -> Dictionary:
	var path := settings_path(claude_dir)
	if not FileAccess.file_exists(path):
		return {"flipped": false, "error": ""}   # 沒有設定檔 = 全部預設 = 自動繼續開著
	var text := _read(path)
	var top: Variant = _parse(text)
	if not (top is Dictionary):
		return {"flipped": false, "error": "讀不懂 Claude 的 settings.json，沒有改"}
	if not _is(top.get(KEY), false):
		return {"flipped": false, "error": ""}   # 沒寫或 true：已經開著
	var out := flip_text(text, true)
	if out == "":
		return {"flipped": false, "error": "settings.json 裡的 autoContinueAtUsageLimit 不只一個，沒有改"}
	if DirAccess.copy_absolute(path, data_dir.path_join(BACKUP)) != OK:
		return {"flipped": false, "error": "備份不了 settings.json，沒有改"}
	if not _write(path, out):
		return {"flipped": false, "error": "寫不進 Claude 的 settings.json"}
	print("[auto] Claude 的 %s：false → true（備份在 %s）" % [KEY, data_dir.path_join(BACKUP)])
	return {"flipped": true, "error": ""}


## 開關關掉（只在當初是我們改的時候叫）：現在還是 true 就換回 false；玩家後來自己動過（變成 false、拿掉）就不碰。
static func restore(claude_dir: String) -> bool:
	var path := settings_path(claude_dir)
	if not FileAccess.file_exists(path):
		return false
	var text := _read(path)
	var top: Variant = _parse(text)
	if not (top is Dictionary) or not _is(top.get(KEY), true):
		return false
	var out := flip_text(text, false)
	if out == "" or not _write(path, out):
		return false
	print("[auto] Claude 的 %s 改回 false（開關關掉了）" % KEY)
	return true


## v 是不是剛好這個布林值（JSON 裡寫 0、"false"、null 都不算；不同型別直接比會報錯）。
static func _is(v: Variant, want: bool) -> bool:
	return v is bool and v == want


## 讀成字串、一個位元組都不丟：Godot 解 UTF-8 會把開頭的 BOM 吃掉，這裡自己補回 "﻿"，_write 再原樣寫出去。
static func _read(path: String) -> String:
	var bytes := FileAccess.get_file_as_bytes(path)
	var bom := bytes.size() >= 3 and bytes[0] == 0xEF and bytes[1] == 0xBB and bytes[2] == 0xBF
	return ("﻿" if bom else "") + bytes.get_string_from_utf8()


## 整個檔要是合法 JSON 才動（開頭的 BOM 先拿掉再 parse；寫回去時原文照舊帶著）。
static func _parse(text: String) -> Variant:
	var json := JSON.new()
	if json.parse(text.trim_prefix("﻿")) != OK:
		return null
	return json.data


static func _write(path: String, text: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(text.to_utf8_buffer())   # "﻿" 開頭 → EF BB BF，跟原檔一樣
	f.close()
	return true
