class_name OtelReceiver
extends Node
## Pure-GDScript local OpenTelemetry (OTLP/HTTP JSON) listener for Claude Code.
## Binds strictly to 127.0.0.1 (never exposed to LAN/internet) and reads ONLY
## numeric token counters (`claude_code.token.usage`) — zero access to `~/.claude/projects/*.jsonl`.
##
## Enable in Claude Code:
##   CLAUDE_CODE_ENABLE_TELEMETRY=1
##   OTEL_METRICS_EXPORTER=otlp
##   OTEL_EXPORTER_OTLP_PROTOCOL=http/json
##   OTEL_EXPORTER_OTLP_ENDPOINT=http://127.0.0.1:4318

signal tokens_received(usage: Dictionary, model: String)

const DEFAULT_HOST := "127.0.0.1"
const DEFAULT_PORT := 4318
const MAX_BODY_BYTES := 2 * 1024 * 1024

var port: int = DEFAULT_PORT
var listening: bool = false
var _server: TCPServer = null
var _peers: Array = []   # [{"peer": StreamPeerTCP, "buf": PackedByteArray, "t0": int}]
var _last_cum := {}      # cumulative key -> int last value (for CUMULATIVE temporality)


func start_listening(bind_port: int = DEFAULT_PORT) -> bool:
	stop_listening()
	port = bind_port
	_server = TCPServer.new()
	var err := _server.listen(port, DEFAULT_HOST)
	if err != OK:
		push_warning("[otel] Failed to bind %s:%d (err=%d)" % [DEFAULT_HOST, port, err])
		_server = null
		listening = false
		return false
	listening = true
	print("[otel] Listening for local OTLP/HTTP JSON on http://%s:%d/v1/metrics (zero file access)" % [DEFAULT_HOST, port])
	return true


func stop_listening() -> void:
	for p in _peers:
		if p.peer != null:
			p.peer.disconnect_from_host()
	_peers.clear()
	if _server != null:
		_server.stop()
		_server = null
	listening = false


func _process(_delta: float) -> void:
	poll()


func poll() -> void:
	if not listening or _server == null:
		return
	while _server.is_connection_available():
		var peer := _server.take_connection()
		if peer != null:
			_peers.append({"peer": peer, "buf": PackedByteArray(), "t0": Time.get_ticks_msec()})
	var now := Time.get_ticks_msec()
	var keep: Array = []
	for entry in _peers:
		var peer: StreamPeerTCP = entry.peer
		peer.poll()
		var avail := peer.get_available_bytes()
		if avail > 0:
			var res := peer.get_data(mini(avail, MAX_BODY_BYTES))
			if res[0] == OK and res[1] is PackedByteArray:
				entry.buf.append_array(res[1])
		if _try_handle(entry):
			peer.disconnect_from_host()
		elif now - int(entry.t0) > 5000 or entry.buf.size() > MAX_BODY_BYTES:
			peer.disconnect_from_host()
		elif peer.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			keep.append(entry)
	_peers = keep


func _try_handle(entry: Dictionary) -> bool:
	var raw: PackedByteArray = entry.buf
	var text := raw.get_string_from_utf8()
	var sep := text.find("\r\n\r\n")
	var sep_len := 4
	if sep < 0:
		sep = text.find("\n\n")
		sep_len = 2
	if sep < 0:
		return false
	var head := text.substr(0, sep)
	var content_len := 0
	for line in head.split("\n"):
		var low := line.strip_edges().to_lower()
		if low.begins_with("content-length:"):
			content_len = int(low.substr(15).strip_edges())
	var header_bytes := text.substr(0, sep + sep_len).to_utf8_buffer().size()
	if raw.size() < header_bytes + content_len:
		return false
	var body_bytes := raw.slice(header_bytes, header_bytes + content_len)
	var body := body_bytes.get_string_from_utf8()
	var parsed := parse_otlp_json(body)
	for item in parsed:
		tokens_received.emit(item.usage, item.model)
	var resp := "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: 20\r\nConnection: close\r\n\r\n{\"partialSuccess\":{}}"
	entry.peer.put_data(resp.to_utf8_buffer())
	return true


## Parse an OTLP/HTTP JSON metrics payload and return [{usage: Dictionary, model: String}].
## Handles both DELTA (aggregationTemporality == 1) and CUMULATIVE (== 2) sums.
func parse_otlp_json(body: String) -> Array:
	var out: Array = []
	if body.strip_edges() == "":
		return out
	var doc = JSON.parse_string(body)
	if not (doc is Dictionary):
		return out
	var by_model := {}
	for rm in doc.get("resourceMetrics", []):
		if not (rm is Dictionary):
			continue
		for sm in rm.get("scopeMetrics", []):
			if not (sm is Dictionary):
				continue
			for metric in sm.get("metrics", []):
				if not (metric is Dictionary):
					continue
				var mname := String(metric.get("name", ""))
				if mname != "claude_code.token.usage" and not mname.ends_with(".token.usage"):
					continue
				var sum_obj = metric.get("sum", {})
				if not (sum_obj is Dictionary):
					continue
				var temp := int(sum_obj.get("aggregationTemporality", 1))
				for dp in sum_obj.get("dataPoints", []):
					if not (dp is Dictionary):
						continue
					var val := _dp_int(dp)
					if val <= 0:
						continue
					var attrs := _attrs_dict(dp.get("attributes", []))
					var kind := String(attrs.get("type", "input")).to_lower()
					var model := String(attrs.get("model", "claude-otel"))
					var delta_val := val
					if temp == 2:   # AGGREGATION_TEMPORALITY_CUMULATIVE
						var ckey := "%s|%s|%s" % [mname, model, kind]
						var prev := int(_last_cum.get(ckey, 0))
						_last_cum[ckey] = val
						delta_val = maxi(0, val - prev) if prev > 0 else val
					if delta_val <= 0:
						continue
					var field := _map_token_field(kind)
					if not by_model.has(model):
						by_model[model] = {
							"input_tokens": 0,
							"output_tokens": 0,
							"cache_creation_input_tokens": 0,
							"cache_read_input_tokens": 0,
						}
					by_model[model][field] = int(by_model[model][field]) + delta_val
	for model in by_model.keys():
		out.append({"usage": by_model[model], "model": model})
	return out


static func _dp_int(dp: Dictionary) -> int:
	if dp.has("asInt"):
		return int(dp.get("asInt", 0))
	if dp.has("asDouble"):
		return int(round(float(dp.get("asDouble", 0.0))))
	return 0


static func _attrs_dict(arr) -> Dictionary:
	var d := {}
	if not (arr is Array):
		return d
	for a in arr:
		if not (a is Dictionary):
			continue
		var k := String(a.get("key", ""))
		var v = a.get("value", {})
		if v is Dictionary:
			if v.has("stringValue"):
				d[k] = String(v.stringValue)
			elif v.has("intValue"):
				d[k] = int(v.intValue)
	return d


static func _map_token_field(kind: String) -> String:
	match kind:
		"output":
			return "output_tokens"
		"cacheread", "cache_read":
			return "cache_read_input_tokens"
		"cachecreation", "cache_creation":
			return "cache_creation_input_tokens"
		_:
			return "input_tokens"
