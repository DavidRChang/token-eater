class_name AgentFeast
extends RefCounted
## 大餐（Feast）的偵測，一隻寵物一個（2026-12-17 David：改成「同一個 agent 同時開好幾個 session」；
## 以前是好幾個不同的 agent 同時在吃——不同的寵物並排在吃本來就看得出來，不用牌子）。
## 這隻寵物的 agent 現在有 N 個最上層的 session 在忙／在等你（各家資料來源的 sessions_changed(n)；子 agent 不算，那是小雞）：
##   N >= MIN_SESSIONS（2）→ 大餐開始（count = N：2×、3×…；started）；
##   N 變多 → 馬上升級（changed，peak 記這一場最多幾個）；
##   N 變少 → 先撐 grace_sec（5 秒）才降級／結束：連著幾輪之間 session 會閒一下又忙，牌子不要一下收一下出。
##     撐著的時候又掉更多（3 → 2 → 1）：從最後那次重算 5 秒；回到原本的數目（2 → 1 → 2）：當作沒掉過，不發訊號。
##   撐完還有 2 個以上 → 降級（changed）；不到 2 個 → 大餐結束（ended：這一場最多幾個、吃了幾秒）。
## 這裡只管偵測（不碰畫面，好測）；樣子在 FeastBadge.gd。時間全部由呼叫的人給（Main／CoopHen 用 Time.get_ticks_msec 的秒；測試直接給數字）。

signal started(count: int)                 # 大餐開始（count >= MIN_SESSIONS）
signal changed(count: int, prev: int)      # 大餐中同時開的數目變了（升級或降級，還是 >= MIN_SESSIONS）
signal ended(peak: int, sec: float)        # 大餐結束：這一場最多幾個、吃了幾秒

const MIN_SESSIONS := 2       # 同時幾個 session 才算大餐
const DROP_GRACE_SEC := 5.0   # 數目變少之後撐多久才降級／結束

var grace_sec := DROP_GRACE_SEC
var sessions := 0           # 資料來源最後報的數目（原始的，沒有撐）
var count := 0              # 牌子上的數目（0 = 沒在大餐）
var peak := 0               # 這一場最多幾個（結束後留著，到下一場開始才重算）
var feasts := 0             # 開遊戲以來開過幾場
var best := 0               # 開遊戲以來最多幾個
var started_at := -1.0      # 這一場開始的時間（-1 = 沒在大餐）
var last_duration := 0.0    # 上一場吃了幾秒
var _level := 0             # 撐過之後的數目（變多馬上跟、變少等 grace_sec）
var _drop_at := -1.0        # 什麼時候降到 sessions（-1 = 沒有在等）


## 資料來源報的數目（sessions_changed(n)）。變多馬上算；變少開始（或重新）等 grace_sec。
func set_sessions(n: int, now: float) -> void:
	n = maxi(n, 0)
	if n < sessions and n < _level:
		_drop_at = now + grace_sec   # 又掉了：從這次重算
	sessions = n
	if n >= _level:
		_drop_at = -1.0   # 回來了（或變多）：不降了
		_apply(n, now)


## 每幀叫：撐的時間到了就照現在的數目降級／結束。
func update(now: float) -> void:
	if _drop_at >= 0.0 and now >= _drop_at:
		_drop_at = -1.0
		_apply(sessions, now)


## 這隻寵物換一家跟、收掉了：馬上歸零（不等 grace_sec）。
func reset(now: float) -> void:
	sessions = 0
	_drop_at = -1.0
	_apply(0, now)


func feasting() -> bool:
	return count >= MIN_SESSIONS


## 數目變少了、還在撐（牌子上的數目比資料來源報的多）。
func holding() -> bool:
	return _drop_at >= 0.0


## 這一場吃了幾秒（沒在大餐 = 0）。
func duration(now: float) -> float:
	return maxf(now - started_at, 0.0) if count > 0 else 0.0


func _apply(n: int, now: float) -> void:
	_level = n
	if n >= MIN_SESSIONS:
		best = maxi(best, n)
		if count == 0:
			count = n
			peak = n
			started_at = now
			feasts += 1
			started.emit(n)
		elif n != count:
			var prev := count
			count = n
			peak = maxi(peak, n)
			changed.emit(n, prev)
	elif count > 0:
		last_duration = maxf(now - started_at, 0.0)
		count = 0
		started_at = -1.0
		ended.emit(peak, last_duration)
