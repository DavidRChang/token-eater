extends SceneTree
## OtelReceiver (Strict Privacy Mode's OTLP/HTTP JSON listener), headless:
##   [1] DELTA / CUMULATIVE parsing (sessions, baseline of series that started before us, counter reset)
##   [2] chunked transfer decoding
##   [3] a real 127.0.0.1 socket: 200 with an exact Content-Length, chunked POST, and every refusal
##       (405 / 404 / 403 Origin / 403 Host / 415 protobuf / 415 gzip / 411 / 400 / 413)
##   [4] port clamp, bind failure is reported
##   godot --headless --path godot -s res://tests/test_otel.gd

const PORT := 14318

var _fails := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok " + msg)
	else:
		_fails += 1
		print("FAIL " + msg)


func _payload(temporality: int, points: Array, resource := []) -> String:
	var dps := []
	for p in points:
		var attrs := [{"key": "type", "value": {"stringValue": p.type}}, {"key": "model", "value": {"stringValue": p.get("model", "claude-sonnet-4-5")}}]
		if p.has("session"):
			attrs.append({"key": "session.id", "value": {"stringValue": p.session}})
		var dp := {"asInt": str(p.value), "attributes": attrs}
		if p.has("start"):
			dp["startTimeUnixNano"] = str(p.start)
		dps.append(dp)
	return JSON.stringify({"resourceMetrics": [{"resource": {"attributes": resource}, "scopeMetrics": [{"metrics": [
		{"name": "claude_code.cost.usage", "sum": {"aggregationTemporality": 1, "dataPoints": [{"asDouble": 1.5}]}},
		{"name": "claude_code.token.usage", "sum": {"aggregationTemporality": temporality, "dataPoints": dps}}]}]}]})


func _sum(items: Array, field: String) -> int:
	var n := 0
	for it in items:
		n += int(it.usage[field])
	return n


func _initialize() -> void:
	_test_parse()
	_test_chunked()
	_test_socket()
	_test_port()
	if _fails == 0:
		print("ALL OK")
		quit(0)
	else:
		print("%d FAIL" % _fails)
		quit(1)


func _test_parse() -> void:
	print("[1] parsing")
	var rx := OtelReceiver.new()
	var r1 := rx.parse_otlp_json(_payload(1, [{"type": "input", "value": 12000, "session": "s1"}, {"type": "output", "value": 3000, "session": "s1"},
		{"type": "cacheRead", "value": 5000, "session": "s1"}, {"type": "cacheCreation", "value": 700, "session": "s1"}]))
	_check(r1.size() == 1 and r1[0].model == "claude-sonnet-4-5" and r1[0].session == "s1", "delta: one (model, session) batch")
	_check(_sum(r1, "input_tokens") == 12000 and _sum(r1, "output_tokens") == 3000, "delta: input 12000 / output 3000")
	_check(_sum(r1, "cache_read_input_tokens") == 5000 and _sum(r1, "cache_creation_input_tokens") == 700, "delta: cache read 5000 / creation 700")
	_check(rx.parse_otlp_json("not json").is_empty() and rx.parse_otlp_json("[]").is_empty(), "garbage -> nothing")
	var two := rx.parse_otlp_json(_payload(1, [{"type": "output", "value": 10, "session": "a"}, {"type": "output", "value": 20, "session": "b"}]))
	_check(two.size() == 2 and _sum(two, "output_tokens") == 30, "two sessions -> two batches (parallel sessions count)")

	# cumulative: series started after we listened count in full, then by increase
	rx.listen_started_unix_nano = 1000
	var p1 := _payload(2, [{"type": "output", "value": 10000, "start": 5000, "session": "c1"}], [{"key": "service.name", "value": {"stringValue": "claude-code"}}])
	var p2 := _payload(2, [{"type": "output", "value": 25000, "start": 5000, "session": "c1"}], [{"key": "service.name", "value": {"stringValue": "claude-code"}}])
	_check(_sum(rx.parse_otlp_json(p1), "output_tokens") == 10000, "cumulative: new series (started after we listened) counts 10000")
	_check(_sum(rx.parse_otlp_json(p2), "output_tokens") == 15000, "cumulative: next report counts only the increase (15000)")
	_check(rx.parse_otlp_json(p2).is_empty(), "cumulative: same value again -> nothing")
	# a second process (other resource attributes, same model/type) is its own series
	var other := _payload(2, [{"type": "output", "value": 4000, "start": 6000, "session": "c2"}], [{"key": "process.pid", "value": {"intValue": "77"}}])
	_check(_sum(rx.parse_otlp_json(other), "output_tokens") == 4000, "cumulative: another process is a separate series (resource attrs in the key)")
	# started before we listened -> baseline only, then increases count
	var old1 := _payload(2, [{"type": "input", "value": 900000, "start": 10, "session": "old"}])
	var old2 := _payload(2, [{"type": "input", "value": 900500, "start": 10, "session": "old"}])
	_check(rx.parse_otlp_json(old1).is_empty(), "cumulative: series older than the listener is baselined (no 900k burst)")
	_check(_sum(rx.parse_otlp_json(old2), "input_tokens") == 500, "cumulative: then only its increase counts (500)")
	# same start time but the value went down = restarted counter
	var reset := _payload(2, [{"type": "input", "value": 200, "start": 10, "session": "old"}])
	_check(_sum(rx.parse_otlp_json(reset), "input_tokens") == 200, "cumulative: value went down -> counter reset, counts 200")
	# a new start time is a new series
	var restarted := _payload(2, [{"type": "output", "value": 300, "start": 9000, "session": "c1"}], [{"key": "service.name", "value": {"stringValue": "claude-code"}}])
	_check(_sum(rx.parse_otlp_json(restarted), "output_tokens") == 300, "cumulative: new startTimeUnixNano = new series")
	rx.free()


func _test_chunked() -> void:
	print("[2] chunked transfer")
	var whole := "5\r\nhello\r\n6\r\n world\r\n0\r\n\r\n".to_utf8_buffer()
	var d := OtelReceiver.decode_chunked(whole)
	_check(bool(d.done) and String(d.error) == "" and d.body.get_string_from_utf8() == "hello world", "complete body decodes")
	var part := OtelReceiver.decode_chunked("5\r\nhel".to_utf8_buffer())
	_check(not bool(part.done) and String(part.error) == "", "partial body: wait for more")
	var ext := OtelReceiver.decode_chunked("3;x=y\r\nabc\r\n0\r\nX-Trailer: 1\r\n\r\n".to_utf8_buffer())
	_check(bool(ext.done) and ext.body.get_string_from_utf8() == "abc", "chunk extensions + trailer fields")
	var bad := OtelReceiver.decode_chunked("zz\r\nabc\r\n0\r\n\r\n".to_utf8_buffer())
	_check(bool(bad.done) and String(bad.error) == "bad chunk size", "bad hex size -> error")
	var big := OtelReceiver.decode_chunked("7fffffff\r\n".to_utf8_buffer())
	_check(String(big.error) == "too large", "oversized chunk -> too large")


## Send raw bytes to the receiver, pump both sides, return {"code", "length" (header), "body_bytes", "body"}.
func _send(rx: OtelReceiver, raw: PackedByteArray) -> Dictionary:
	var client := StreamPeerTCP.new()
	var out := {"code": -1, "length": -1, "body_bytes": -1, "body": ""}
	if client.connect_to_host("127.0.0.1", rx.port) != OK:
		return out
	var t0 := Time.get_ticks_msec()
	while client.get_status() == StreamPeerTCP.STATUS_CONNECTING and Time.get_ticks_msec() - t0 < 2000:
		client.poll()
		rx.poll()
		OS.delay_msec(2)
	if client.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return out
	client.put_data(raw)
	var got := PackedByteArray()
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 3000:
		rx.poll()
		client.poll()
		var n := client.get_available_bytes()
		if n > 0:
			var r: Array = client.get_data(n)
			if int(r[0]) == OK:
				got.append_array(r[1])
		var parsed := _parse_response(got)
		if int(parsed.code) > 0 and int(parsed.body_bytes) >= int(parsed.length):
			out = parsed
			break
		OS.delay_msec(2)
	client.disconnect_from_host()
	for _i in 5:
		rx.poll()
	return out


func _parse_response(got: PackedByteArray) -> Dictionary:
	var res := {"code": -1, "length": -1, "body_bytes": -1, "body": ""}
	var end := OtelReceiver.find_header_end(got)
	if end < 0:
		return res
	var head := got.slice(0, end).get_string_from_utf8().split("\r\n")
	res.code = head[0].get_slice(" ", 1).to_int()
	for ln in head:
		if ln.to_lower().begins_with("content-length:"):
			res.length = ln.substr(15).strip_edges().to_int()
	var body := got.slice(end + 4)
	res.body_bytes = body.size()
	res.body = body.get_string_from_utf8()
	return res


func _req(method: String, path: String, headers: Dictionary, body: String) -> PackedByteArray:
	var b := body.to_utf8_buffer()
	var text := "%s %s HTTP/1.1\r\n" % [method, path]
	for k in headers:
		text += "%s: %s\r\n" % [k, String(headers[k]).replace("{len}", str(b.size()))]
	text += "\r\n"
	var out := text.to_utf8_buffer()
	out.append_array(b)
	return out


func _test_socket() -> void:
	print("[3] 127.0.0.1 socket")
	var rx := OtelReceiver.new()
	var ok_bind := rx.start_listening(PORT)
	_check(ok_bind and rx.listening and rx.port == PORT, "binds 127.0.0.1:%d" % PORT)
	if not ok_bind:
		rx.free()
		return
	var got := []
	rx.tokens_received.connect(func(u, m, s): got.append({"u": u, "m": m, "s": s}))
	var payload := _payload(1, [{"type": "input", "value": 12000, "session": "sock"}, {"type": "output", "value": 3000, "session": "sock"}])
	var json_h := {"Host": "127.0.0.1:%d" % PORT, "Content-Type": "application/json", "Content-Length": "{len}"}

	var r := _send(rx, _req("POST", "/v1/metrics", json_h, payload))
	_check(r.code == 200 and r.body == "{\"partialSuccess\":{}}", "POST /v1/metrics -> 200 partialSuccess (%s)" % [r])
	_check(r.length == 21 and r.body_bytes == 21, "Content-Length is the exact body size (21)")
	_check(got.size() == 1 and int(got[0].u.input_tokens) == 12000 and int(got[0].u.output_tokens) == 3000 and got[0].s == "sock", "tokens_received(usage, model, session)")

	# chunked, split in the middle of the JSON, with a charset parameter on the content type
	var pb := payload.to_utf8_buffer()
	var cut := pb.size() / 2
	var chunked := ("POST /v1/metrics HTTP/1.1\r\nHost: localhost:%d\r\nContent-Type: application/json; charset=utf-8\r\nTransfer-Encoding: chunked\r\n\r\n" % PORT).to_utf8_buffer()
	chunked.append_array(("%x\r\n" % cut).to_utf8_buffer())
	chunked.append_array(pb.slice(0, cut))
	chunked.append_array(("\r\n%x\r\n" % (pb.size() - cut)).to_utf8_buffer())
	chunked.append_array(pb.slice(cut))
	chunked.append_array("\r\n0\r\n\r\n".to_utf8_buffer())
	got.clear()
	r = _send(rx, chunked)
	_check(r.code == 200 and got.size() == 1 and int(got[0].u.input_tokens) == 12000, "chunked POST decoded -> 200 + tokens")

	got.clear()
	_check(_send(rx, _req("GET", "/v1/metrics", {"Host": "127.0.0.1"}, "")).code == 405, "GET -> 405")
	_check(_send(rx, _req("POST", "/v1/logs", json_h, payload)).code == 404, "/v1/logs -> 404 (metrics only)")
	var origin_h := json_h.duplicate()
	origin_h["Origin"] = "https://evil.example"
	_check(_send(rx, _req("POST", "/v1/metrics", origin_h, payload)).code == 403, "Origin header (browser) -> 403")
	var host_h := json_h.duplicate()
	host_h["Host"] = "attacker.example:%d" % PORT
	_check(_send(rx, _req("POST", "/v1/metrics", host_h, payload)).code == 403, "foreign Host (DNS rebinding) -> 403")
	var proto_h := json_h.duplicate()
	proto_h["Content-Type"] = "application/x-protobuf"
	_check(_send(rx, _req("POST", "/v1/metrics", proto_h, payload)).code == 415, "protobuf -> 415 (not a fake 200)")
	var gzip_h := json_h.duplicate()
	gzip_h["Content-Encoding"] = "gzip"
	_check(_send(rx, _req("POST", "/v1/metrics", gzip_h, payload)).code == 415, "gzip -> 415")
	_check(_send(rx, _req("POST", "/v1/metrics", {"Host": "127.0.0.1", "Content-Type": "application/json"}, "")).code == 411, "no length -> 411")
	_check(_send(rx, _req("POST", "/v1/metrics", json_h, "{not json")).code == 400, "bad JSON -> 400")
	var huge_h := json_h.duplicate()
	huge_h["Content-Length"] = str(OtelReceiver.MAX_BODY_BYTES + 1)
	_check(_send(rx, _req("POST", "/v1/metrics", huge_h, "")).code == 413, "too large -> 413")
	_check(got.is_empty(), "no refused request produced tokens")
	rx.stop_listening()
	_check(not rx.listening, "stop_listening closes the port")
	rx.free()


func _test_port() -> void:
	print("[4] port")
	_check(OtelReceiver.clamp_port(80) == 1024 and OtelReceiver.clamp_port(70000) == 65535 and OtelReceiver.clamp_port(4318) == 4318, "port clamped to 1024..65535")
	var blocker := TCPServer.new()
	if blocker.listen(PORT + 1, "127.0.0.1") == OK:
		var rx := OtelReceiver.new()
		var msgs := []
		rx.bind_failed.connect(func(m): msgs.append(m))
		var ok := rx.start_listening(PORT + 1)
		_check(not ok and not rx.listening, "port already taken -> start_listening false")
		_check(msgs.size() == 1 and String(msgs[0]).contains("--otel-port") and rx.last_error == msgs[0], "bind_failed says what to do (%s)" % [msgs])
		rx.free()
		blocker.stop()
	else:
		print("  (skip: could not open the blocker port %d)" % (PORT + 1))
