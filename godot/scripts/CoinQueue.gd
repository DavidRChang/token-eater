class_name CoinQueue
extends Node
## monitor.py ConsoleHen 的移植：幣一枚一枚吃，平常每枚 eat_base_sec；
## 每次有幣進來就把期限設為 now + burst_drain_sec；
## 每咬一口的間隔 = min(eat_base_sec, 剩餘時間 / 佇列長度)——不管積多少都在期限內吃完。
## 暫停（juice pass 1b）：雞在演 5 秒的大演出（進化、氣球、變身）或離線睡覺時 hold 住，口數照記、不咬；
## 原因全部 release 之後，積的口在 burst_drain_sec 內吃完（一枚都不會掉）。
##
## 想事情慢慢啄（2026-12-07 Daniel：「雞雞在 thinking 的時候要依然繼續一兩顆在吃，才有 combo 沒斷的感覺」；David 挑「真的尾巴＋先借」）：
## AI 在忙（set_work_state("busy")）時，一則回覆的口照樣很快吃（至少馬上咬一口），只是最後 tail_reserve 枚留著，
## 吃完那一陣之後每 nibble_min_sec～nibble_max_sec 秒啄 1～2 枚（nibble_pair_chance 兩枚，間隔 nibble_pair_gap_sec）。
## 尾巴啄完 AI 還在忙、這一趟真的吃過（_task_ate：空的「hi」不會吃到假的）→ 先借著啄，最多 borrow_max 枚；
## 下一則回覆進來先扣掉借的（總口數 = 真的 token 數）。AI 在問你（waiting）→ 停著不啄；AI 做完（idle）→ 尾巴照平常的速度吃完，
## 吃完把這一趟清掉（借的不追了）。nibble_enabled = false 就跟改版前一模一樣。

signal bite(interval: float, remaining: int)
signal drained

var eat_base_sec := 1.0
var burst_drain_sec := 5.0

# 想事情慢慢啄的手感數字（測試會改小）
var nibble_enabled := true
var tail_reserve := 3            # AI 在忙時一則回覆最後留幾枚慢慢啄
var borrow_max := 10             # 尾巴啄完最多先借幾枚
var nibble_min_sec := 2.0
var nibble_max_sec := 4.0
var nibble_pair_chance := 0.35   # 這次啄兩枚的機率
var nibble_pair_gap_sec := 0.25  # 兩枚之間隔多久

var _queue := 0
var _deadline := 0.0
var _next_bite := 0.0
var _busy := false          # 排了下一口（_next_bite）；慢慢啄停著（在問你、借滿）時是 false
var _holds := {}            # 暫停原因（"show" 演出中 / "transform_pending" 等著變身 / "sleep" 離線）：有任何一個就不咬

var _work := "idle"         # AI 在做什麼（Hen.set_claude_state 轉來）：busy / waiting / idle
var _task_ate := false      # 這一趟真的餵過口（idle 而且吃完才清）
var _borrowed := 0          # 先借吃了幾枚：下一則回覆扣回來
var _in_nibble := false     # 這一陣吃完了、剩下的（尾巴＋借的）慢慢啄；新的回覆、AI 做完才離開
var _nibble_left := 0       # 這次（1～2 枚）還剩幾枚
var _last_bite_nibble := false
var _nibble_rng := RandomNumberGenerator.new()   # 測試可以設 seed


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func size() -> int:
	return _queue


## 沒有急著要吃的口。慢慢啄的時候兩口之間也算空：雞可以閒著、待播的演出可以插隊（演出 hold 住，啄就跟著停）；
## 一次啄兩枚中間那一下不算空（兩枚接著吃，不回 idle）。
func is_empty() -> bool:
	if _in_nibble:
		return _nibble_left <= 0
	return _queue == 0 and not _busy


func held() -> bool:
	return not _holds.is_empty()


## 正在想事情慢慢啄（還有得啄、沒停著）：連吃計數器靠這個不淡。在問你、借滿、hold 住都是 false。
func is_nibbling() -> bool:
	return _in_nibble and _busy and _holds.is_empty() and _nibble_ok()


## 上一口是慢慢啄的那種（雞的想事情泡泡不因為這口噗掉）。
func last_bite_was_nibble() -> bool:
	return _last_bite_nibble


## 先借吃了幾枚（還沒被下一則回覆扣回來）。
func borrowed() -> int:
	return _borrowed


## 一則回覆的口正在很快吃（不是慢慢啄）。
func is_burst_active() -> bool:
	return not _in_nibble and (_queue > 0 or _busy)


func hold(reason: String) -> void:
	_holds[reason] = true


## 收掉一個暫停原因；全部收完、又有積的口：期限重算，下一幀才咬（呼叫端常常還在演出狀態，這一幀咬下去會被雞丟掉）。
## 慢慢啄中：下一口重新排（演完、噗完再等一下才啄）。
func release(reason: String) -> void:
	if not _holds.erase(reason) or not _holds.is_empty():
		return
	if _in_nibble:
		if _busy:
			_nibble_left = 0
			_next_bite = _now() + _rand_nibble_delay()
		return
	if _queue > 0:
		_deadline = _now() + burst_drain_sec
		_busy = true
		_next_bite = _now()


## AI 的狀態（Hen.set_claude_state）：busy 開始／接著慢慢啄；waiting 停著；idle 尾巴照平常的速度吃完、這一趟清掉。
func set_work_state(s: String) -> void:
	if s == _work:
		return
	_work = s
	if s == "busy":
		_schedule_nibble()
	elif s == "idle":
		_finish_task()
	elif _in_nibble and _busy:
		_busy = false   # 在問你：先不啄（尾巴留著，回了接著啄、做完一口氣吃完）
		_nibble_left = 0


func feed(n: int) -> void:
	if n <= 0:
		return
	_task_ate = true
	var deduct := mini(n, _borrowed)   # 想事情時先借吃的，從這則扣回來
	_borrowed -= deduct
	n -= deduct
	if n <= 0:
		if not _busy:
			_schedule_nibble()   # 借滿停著：還了就接著啄
		return
	if _in_nibble:
		_in_nibble = false
		_nibble_left = 0
		_busy = false   # 排好的慢慢啄取消：這則回覆馬上咬
	_queue += n
	_deadline = _now() + burst_drain_sec
	if not _busy and _holds.is_empty():
		_bite_now()


func _process(_delta: float) -> void:
	if not _holds.is_empty():
		return
	if _busy and _now() >= _next_bite:
		_bite_now()


func _bite_now() -> void:
	if _in_nibble:
		_nibble_bite()
		return
	var now := _now()
	if _queue <= 0:
		_busy = false
		_schedule_nibble()   # 這一餐吃完時 AI 剛好回來忙：接著慢慢啄
		if _work == "idle":
			_end_task()
		drained.emit()
		return
	var reserve := _reserve()
	var left := maxf(0.0, _deadline - now)
	var interval := minf(eat_base_sec, left / float(_queue - reserve))   # 留著的尾巴不算：前面那一陣照樣在期限內吃完
	_queue -= 1
	_busy = true
	_next_bite = now + interval
	_last_bite_nibble = false
	if _queue <= reserve and _nibble_ok():
		_in_nibble = true   # 這一陣吃完了：剩下的尾巴（和之後借的）慢慢啄
		_nibble_left = 0
		_next_bite = now + maxf(interval, _rand_nibble_delay())
	print("[hen] 咬！（佇列剩 %d，間隔 %.2fs）" % [_queue, interval])
	bite.emit(interval, _queue)


## 慢慢啄一枚：先吃留著的尾巴，沒了就先借（下一則回覆扣回來）。
func _nibble_bite() -> void:
	var now := _now()
	if not _nibble_ok():
		_nibble_left = 0
		if _queue > 0:   # 中途把慢慢啄關掉：尾巴照平常的速度吃完
			_in_nibble = false
			_deadline = now + burst_drain_sec
			_next_bite = now
			return
		_busy = false   # 借滿：停著（新的回覆、AI 回來忙再說）
		drained.emit()
		return
	if _nibble_left <= 0:
		_nibble_left = 2 if _nibble_budget() >= 2 and _nibble_rng.randf() < nibble_pair_chance else 1
	if _queue > 0:
		_queue -= 1
	else:
		_borrowed += 1
	_nibble_left -= 1
	_last_bite_nibble = true
	var interval := nibble_pair_gap_sec
	if _nibble_left > 0:
		_next_bite = now + interval
	else:
		var delay := _rand_nibble_delay()
		_next_bite = now + delay
		interval = minf(eat_base_sec, delay)
	print("[hen] 啄一口（想事情；佇列剩 %d，先借 %d）" % [_queue, _borrowed])
	bite.emit(interval, _queue)


## 這則回覆要留幾枚尾巴：AI 在忙才留，至少馬上吃一枚（只有一枚的回覆整枚馬上吃）。
func _reserve() -> int:
	if not nibble_enabled or _work != "busy":
		return 0
	return mini(tail_reserve, maxi(_queue - 1, 0))


## 慢慢啄還能啄幾枚：尾巴＋還能借的（這一趟沒吃過就不借）。
func _nibble_budget() -> int:
	return _queue + (maxi(borrow_max - _borrowed, 0) if _task_ate else 0)


func _nibble_ok() -> bool:
	return nibble_enabled and _work == "busy" and _nibble_budget() > 0


## 排下一次慢慢啄（已經排了、正在很快吃、AI 不忙、沒得啄就不排）。
func _schedule_nibble() -> void:
	if _busy or not _nibble_ok() or (_queue > 0 and not _in_nibble):
		return
	_in_nibble = true
	_nibble_left = 0
	_busy = true
	_next_bite = _now() + _rand_nibble_delay()


## AI 做完了：不再慢慢啄；留著的尾巴照平常的速度（burst_drain_sec 內）吃完，吃完（_bite_now）才清這一趟；本來就吃完了就馬上清。
func _finish_task() -> void:
	if not _in_nibble:
		if _queue == 0 and not _busy:
			_end_task()
		return   # 還在很快吃：照吃（不留尾巴了），吃完清
	_in_nibble = false
	_nibble_left = 0
	if _queue > 0:
		_deadline = _now() + burst_drain_sec
		_busy = true
		_next_bite = _now()
		return
	_busy = false
	_end_task()
	drained.emit()


func _end_task() -> void:
	_task_ate = false
	_borrowed = 0


func _rand_nibble_delay() -> float:
	return _nibble_rng.randf_range(nibble_min_sec, maxf(nibble_min_sec, nibble_max_sec))
