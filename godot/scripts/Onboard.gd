class_name Onboard
extends RefCounted
## 第一次開遊戲的時間線（2026-12-04 上架計畫：「第一次開要在 10 秒內自己找到 Claude Code，設定要 5 分鐘玩家就解除安裝了」）。
## 每個里程碑只印一次「[onboard] <名字> +N ms」，N = Time.get_ticks_msec()（引擎一起來就開始算，比雙擊執行檔晚幾十毫秒）：
##   ready = Main._ready（場景載好）、window = 視窗搬到右下角（看得到了）、claude = 這台電腦有 Claude Code（本機的檔）、
##   login = 讀到 Claude Code 的登入、pct = 第一筆 session %、awake = 雞醒來（待機畫面結束）、coin = 第一枚硬幣（Claude 真的在做事）。
## 只印、不存檔：量第一次開的速度用（tests/test_onboard.gd、手動開遊戲看 console）。

static var _marks := {}


## 記一個里程碑（同名第二次起不理）；回傳那時的毫秒。
static func mark(what: String) -> int:
	if not _marks.has(what):
		_marks[what] = Time.get_ticks_msec()
		print("[onboard] %s +%d ms" % [what, _marks[what]])
	return int(_marks[what])


## 這個里程碑記過了沒（-1 = 還沒）。
static func at(what: String) -> int:
	return int(_marks.get(what, -1))
