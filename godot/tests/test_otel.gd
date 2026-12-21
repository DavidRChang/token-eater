extends SceneTree
## Headless unit test for OtelReceiver (Claude Code native local OTLP/HTTP JSON zero-file-access mode).

var _fails := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok " + msg)
	else:
		_fails += 1
		print("FAIL " + msg)


func _init() -> void:
	var rx := OtelReceiver.new()

	# 1. Delta temporality (aggregationTemporality = 1)
	var delta_payload := JSON.stringify({
		"resourceMetrics": [{
			"scopeMetrics": [{
				"metrics": [{
					"name": "claude_code.token.usage",
					"sum": {
						"aggregationTemporality": 1,
						"dataPoints": [
							{"asInt": "12000", "attributes": [
								{"key": "type", "value": {"stringValue": "input"}},
								{"key": "model", "value": {"stringValue": "claude-sonnet-4-5"}}
							]},
							{"asInt": "3000", "attributes": [
								{"key": "type", "value": {"stringValue": "output"}},
								{"key": "model", "value": {"stringValue": "claude-sonnet-4-5"}}
							]},
							{"asInt": "5000", "attributes": [
								{"key": "type", "value": {"stringValue": "cacheRead"}},
								{"key": "model", "value": {"stringValue": "claude-sonnet-4-5"}}
							]}
						]
					}
				}]
			}]
		}]
	})
	var r1 := rx.parse_otlp_json(delta_payload)
	_check(r1.size() == 1, "delta payload produces 1 model batch")
	_check(r1[0].model == "claude-sonnet-4-5", "model parsed cleanly")
	_check(int(r1[0].usage.input_tokens) == 12000, "input_tokens == 12000")
	_check(int(r1[0].usage.output_tokens) == 3000, "output_tokens == 3000")
	_check(int(r1[0].usage.cache_read_input_tokens) == 5000, "cache_read_input_tokens == 5000")

	# 2. Cumulative temporality (aggregationTemporality = 2): second report emits delta only
	var cum1 := JSON.stringify({
		"resourceMetrics": [{"scopeMetrics": [{"metrics": [{
			"name": "claude_code.token.usage",
			"sum": {"aggregationTemporality": 2, "dataPoints": [
				{"asInt": "10000", "attributes": [
					{"key": "type", "value": {"stringValue": "output"}},
					{"key": "model", "value": {"stringValue": "claude-opus-4"}}
				]}
			]}
		}]}]}]
	})
	var cum2 := JSON.stringify({
		"resourceMetrics": [{"scopeMetrics": [{"metrics": [{
			"name": "claude_code.token.usage",
			"sum": {"aggregationTemporality": 2, "dataPoints": [
				{"asInt": "25000", "attributes": [
					{"key": "type", "value": {"stringValue": "output"}},
					{"key": "model", "value": {"stringValue": "claude-opus-4"}}
				]}
			]}
		}]}]}]
	})
	var c1 := rx.parse_otlp_json(cum1)
	var c2 := rx.parse_otlp_json(cum2)
	_check(int(c1[0].usage.output_tokens) == 10000, "cumulative first report == 10000")
	_check(int(c2[0].usage.output_tokens) == 15000, "cumulative second report delta == 15000")

	# 3. Real localhost TCP roundtrip on ephemeral port
	var ok_bind := rx.start_listening(14318)
	_check(ok_bind, "OtelReceiver binds 127.0.0.1:14318")
	if ok_bind:
		var got := []
		rx.tokens_received.connect(func(u, m): got.append({"u": u, "m": m}))
		var client := StreamPeerTCP.new()
		client.connect_to_host("127.0.0.1", 14318)
		for _i in range(40):
			client.poll()
			if client.get_status() == StreamPeerTCP.STATUS_CONNECTED:
				break
			OS.delay_msec(5)
		var req := "POST /v1/metrics HTTP/1.1\r\nHost: 127.0.0.1:14318\r\nContent-Type: application/json\r\nContent-Length: %d\r\n\r\n%s" % [delta_payload.to_utf8_buffer().size(), delta_payload]
		client.put_data(req.to_utf8_buffer())
		for _i in range(40):
			rx.poll()
			if not got.is_empty():
				break
			OS.delay_msec(5)
		_check(got.size() == 1 and int(got[0].u.input_tokens) == 12000, "TCP OTLP POST triggers tokens_received")
		client.disconnect_from_host()
		rx.stop_listening()

	rx.free()
	if _fails == 0:
		print("ALL OK")
	quit(0 if _fails == 0 else 1)
