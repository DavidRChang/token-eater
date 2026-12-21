extends SceneTree
## 同時只開一份（SingleCopy.gd，2026-12-04 David「改大小後 Codex 那隻變兩隻」= 開了兩份）的 headless 測試：
##   godot --headless --path godot -s res://tests/test_single_copy.gd
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。
## 用測試自己的 port（不是 SingleCopy.PORT），David 的遊戲開著也能跑。
## 兩個真的程式一前一後開：先開一份（godot --path godot），再開一次，第二份的 log 要印 [single] 已經有一份在跑、馬上結束；
## 第一份印 [single] 又開了一次、跳一下叫一聲。

const PORT_A := 47291
const PORT_B := 47292

var _fails := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _initialize() -> void:
	print("[1] 第一份佔位，第二份敲門：第一份回話、叫她出來")
	var a := SingleCopy.new()
	var shows := [0]
	a.show_requested.connect(func() -> void: shows[0] += 1)
	_check(a.claim(PORT_A) == SingleCopy.OWNER, "第一份：OWNER")
	var b := SingleCopy.new()
	var t0 := Time.get_ticks_msec()
	_check(b.claim(PORT_A, a.poll) == SingleCopy.OTHER_COPY, "第二份：OTHER_COPY（已經有一份在跑）")
	_check(Time.get_ticks_msec() - t0 < 1000, "第二份很快就知道（%d ms）" % (Time.get_ticks_msec() - t0))
	_check(shows[0] == 1, "第一份發了一次 show_requested（%d）" % shows[0])

	print("[2] 再開一次：再叫一次")
	_check(SingleCopy.new().claim(PORT_A, a.poll) == SingleCopy.OTHER_COPY, "第三份也是 OTHER_COPY")
	_check(shows[0] == 2, "show_requested 第二次（%d）" % shows[0])

	print("[3] 第一份結束：位子放掉，下一份當第一份")
	a.stop()
	var c := SingleCopy.new()
	_check(c.claim(PORT_A) == SingleCopy.OWNER, "結束後再開：OWNER")
	c.stop()

	print("[4] port 被別的程式佔了、不回話：照常開（NO_GUARD），不擋人")
	var foreign := TCPServer.new()
	_check(foreign.listen(PORT_B, "127.0.0.1") == OK, "別的程式佔著 %d" % PORT_B)
	t0 = Time.get_ticks_msec()
	_check(SingleCopy.new().claim(PORT_B) == SingleCopy.NO_GUARD, "連得上但不回 ACK → NO_GUARD")
	var waited := Time.get_ticks_msec() - t0
	_check(waited < SingleCopy.WAIT_MSEC + 500, "最多等 %d ms 左右（%d ms）" % [SingleCopy.WAIT_MSEC, waited])

	print("[5] 別的程式回了怪話：照常開")
	var pump := func() -> void:
		while foreign.is_connection_available():
			var p := foreign.take_connection()
			p.put_data("HTTP/1.1 400 Bad Request\n".to_utf8_buffer())
	_check(SingleCopy.new().claim(PORT_B, pump) == SingleCopy.NO_GUARD, "回的不是 ACK → NO_GUARD")
	foreign.stop()

	print("[6] 第一份：連進來的說錯話、不說話，都不叫她")
	var d := SingleCopy.new()
	var d_shows := [0]
	d.show_requested.connect(func() -> void: d_shows[0] += 1)
	_check(d.claim(PORT_A) == SingleCopy.OWNER, "OWNER")
	var wrong := StreamPeerTCP.new()
	wrong.connect_to_host("127.0.0.1", PORT_A)
	var quiet := StreamPeerTCP.new()
	quiet.connect_to_host("127.0.0.1", PORT_A)
	var said := false
	var wrong_got := 0
	var until := Time.get_ticks_msec() + int(SingleCopy.PEER_SEC * 1000.0) + 600
	while Time.get_ticks_msec() < until:
		wrong.poll()
		quiet.poll()
		if not said and wrong.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			wrong.put_data("hello?\n".to_utf8_buffer())
			said = true
		d.poll()
		if wrong.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			wrong_got += maxi(wrong.get_available_bytes(), 0)
		OS.delay_msec(10)
	_check(d_shows[0] == 0, "沒有 show_requested（%d）" % d_shows[0])
	_check(d._peers.is_empty(), "兩個連線都斷掉了（剩 %d）" % d._peers.size())
	_check(wrong_got == 0, "說錯話的沒收到 ACK（%d bytes）" % wrong_got)
	d.stop()

	print("[7] 一般的開法才管：測試、預覽（帶開發參數）不管")
	_check(not AppConfig.plain_launch() or OS.get_cmdline_user_args().is_empty(), "plain_launch 跟 `--` 後的參數一致")
	_check(AppConfig._player_arg("--lang=en") and AppConfig._player_arg("--mute"), "--lang、--mute 是玩家參數（不影響）")
	_check(not AppConfig._player_arg("--second-copy") and not AppConfig._player_arg("--codex-dir=x"), "--second-copy、--codex-dir 是開發參數（不管）")

	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)
