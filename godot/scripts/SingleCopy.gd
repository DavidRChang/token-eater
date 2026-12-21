class_name SingleCopy
extends RefCounted
## 同時只開一份遊戲（2026-12-04 David 回報「改大小後 Codex 那隻變兩隻、血條也兩條」：其實是開了兩份，
## 遊戲的 log 裡兩份的計數交錯寫、各存一次檔。兩份的雞疊在同一個位置看起來像一隻，一份改大小才分開）。
## 第一份在 127.0.0.1:PORT 開一個只收本機連線的小插座；第二份開不了 → 連過去說 HELLO，對方回 ACK 就確定是我們：
## 第二份什麼都不開、直接結束，第一份把雞叫回來（Main._on_second_copy：會議模式提早結束、跳一下叫一聲）。
## 那個 port 被別的程式佔了（連得上但不回 ACK、或連不上）→ 照常開，不擋人。
## 只看本機 127.0.0.1：Windows 防火牆不會跳出來問。程式結束（包括當掉）插座就放掉，不會留鎖。

const PORT := 47231   # open-source edition: its own port (47213 = the Steam build)
const HELLO := "token-eater hello"
const ACK := "token-eater here"
const WAIT_MSEC := 1500    # 第二份等第一份回話最多多久
const PEER_SEC := 2.0      # 第一份：連進來的不說話就斷掉

enum { OWNER, OTHER_COPY, NO_GUARD }   # claim() 的結果：這份是第一份／已經有一份在跑／插座開不了也問不到（照常開）

signal show_requested   # 第一份：有人又開了一次遊戲

var _server: TCPServer
var _peers: Array = []   # [{peer: StreamPeerTCP, until: 秒}]


## 開場叫一次。pump：測試用（同一個程式裡等回話時讓第一份 poll）。
func claim(port := PORT, pump := Callable()) -> int:
	_server = TCPServer.new()
	if _server.listen(port, "127.0.0.1") == OK:
		return OWNER
	_server = null
	return OTHER_COPY if _ask(port, pump) else NO_GUARD


## 第二份：連過去打招呼，WAIT_MSEC 內收到 ACK 才算。
static func _ask(port: int, pump: Callable) -> bool:
	var peer := StreamPeerTCP.new()
	if peer.connect_to_host("127.0.0.1", port) != OK:
		return false
	var said := false
	var got := ""
	var until := Time.get_ticks_msec() + WAIT_MSEC
	while Time.get_ticks_msec() < until:
		if pump.is_valid():
			pump.call()
		peer.poll()
		var st := peer.get_status()
		if st == StreamPeerTCP.STATUS_ERROR or st == StreamPeerTCP.STATUS_NONE:
			return false
		if st == StreamPeerTCP.STATUS_CONNECTED:
			if not said:
				peer.put_data((HELLO + "\n").to_utf8_buffer())
				said = true
			var n := peer.get_available_bytes()
			if n > 0:
				got += peer.get_utf8_string(n)
				if got.contains("\n"):
					break
		OS.delay_msec(10)
	peer.disconnect_from_host()
	return got.strip_edges() == ACK


## 第一份每幀叫：收新連線、讀招呼、回 ACK、發 show_requested。
func poll() -> void:
	if _server == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	while _server.is_connection_available():
		_peers.append({"peer": _server.take_connection(), "until": now + PEER_SEC, "got": ""})
	for p in _peers.duplicate():
		var peer: StreamPeerTCP = p.peer
		peer.poll()
		var n := peer.get_available_bytes() if peer.get_status() == StreamPeerTCP.STATUS_CONNECTED else 0
		if n > 0:
			p.got += peer.get_utf8_string(n)
		if String(p.got).contains("\n"):
			if String(p.got).strip_edges() == HELLO:
				peer.put_data((ACK + "\n").to_utf8_buffer())
				show_requested.emit()
			peer.disconnect_from_host()
			_peers.erase(p)
		elif now > float(p.until) or peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			peer.disconnect_from_host()
			_peers.erase(p)


func stop() -> void:
	for p in _peers:
		p.peer.disconnect_from_host()
	_peers.clear()
	if _server != null:
		_server.stop()
		_server = null
