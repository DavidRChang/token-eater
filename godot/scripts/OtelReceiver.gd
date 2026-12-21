class_name OtelReceiver
extends Node
## Strict Privacy Mode's only token source: a local OpenTelemetry (OTLP/HTTP **JSON**) metrics receiver for Claude Code.
## Binds 127.0.0.1 only and accepts exactly one request shape: `POST /v1/metrics` with `Content-Type: application/json`
## (identity or chunked transfer, no compression), from a non-browser client (any `Origin` header -> 403) addressed to
## 127.0.0.1 / localhost. From the payload it reads only the `claude_code.token.usage` sums (count per `type` + `model`,
## `session.id` to count parallel sessions); every other metric and attribute is ignored and nothing is written to disk.
##
## Claude Code setup (README.md / docs/PRIVACY.md):
##   CLAUDE_CODE_ENABLE_TELEMETRY=1
##   OTEL_METRICS_EXPORTER=otlp
##   OTEL_EXPORTER_OTLP_PROTOCOL=http/json
##   OTEL_EXPORTER_OTLP_ENDPOINT=http://127.0.0.1:4318

signal tokens_received(usage: Dictionary, model: String, session: String)
signal bind_failed(message: String)

const HOST := "127.0.0.1"
const DEFAULT_PORT := 4318
const METRICS_PATH := "/v1/metrics"
const TOKEN_METRIC := "claude_code.token.usage"
const MAX_HEADER_BYTES := 16 * 1024
const MAX_BODY_BYTES := 2 * 1024 * 1024
const MAX_PEERS := 16
const PEER_TIMEOUT_MSEC := 5000
const LINGER_MSEC := 250          # after the response: give the client time to read it before the socket closes
const MAX_CUMULATIVE_KEYS := 4096

var port: int = DEFAULT_PORT
var listening := false
var last_error := ""
var listen_started_unix_nano := 0   # cumulative series that started before this are baselined, not counted
var _server: TCPServer = null
var _peers: Array = []              # {"peer": StreamPeerTCP, "buf": PackedByteArray, "t0": int, "done_at": int}
var _last_cum := {}                 # cumulative series key -> last value


static func clamp_port(p: int) -> int:
	return clampi(p, 1024, 65535)


func start_listening(bind_port: int = DEFAULT_PORT) -> bool:
	stop_listening()
	port = clamp_port(bind_port)
	_server = TCPServer.new()
	var err := _server.listen(port, HOST)
	if err != OK:
		_server = null
		last_error = ("Strict Privacy Mode: cannot listen on %s:%d (%s). Another program may be using it - pick another port "
			+ "with --otel-port=<port> or \"otel_port\" in config.json and point OTEL_EXPORTER_OTLP_ENDPOINT at it.") % [HOST, port, error_string(err)]
		push_warning("[otel] " + last_error)
		bind_failed.emit(last_error)
		return false
	last_error = ""
	listening = true
	listen_started_unix_nano = int(Time.get_unix_time_from_system() * 1000000.0) * 1000
	print("[otel] listening on http://%s:%d%s (OTLP/HTTP JSON, token counts only)" % [HOST, port, METRICS_PATH])
	return true


func stop_listening() -> void:
	for p in _peers:
		var peer: StreamPeerTCP = p.peer
		if peer != null:
			peer.disconnect_from_host()
	_peers.clear()
	if _server != null:
		_server.stop()
		_server = null
	listening = false


func _exit_tree() -> void:
	stop_listening()


func _process(_delta: float) -> void:
	poll()


func poll() -> void:
	if not listening or _server == null:
		return
	while _server.is_connection_available():
		var incoming := _server.take_connection()
		if incoming == null:
			break
		if _peers.size() >= MAX_PEERS:
			incoming.disconnect_from_host()
			continue
		_peers.append({"peer": incoming, "buf": PackedByteArray(), "t0": Time.get_ticks_msec(), "done_at": -1})
	var now := Time.get_ticks_msec()
	var keep: Array = []
	for entry in _peers:
		var peer: StreamPeerTCP = entry.peer
		peer.poll()
		if int(entry.done_at) >= 0:   # answered: linger briefly so the client reads the response, then close
			if now - int(entry.done_at) > LINGER_MSEC or peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
				peer.disconnect_from_host()
			else:
				keep.append(entry)
			continue
		var avail := peer.get_available_bytes()
		if avail > 0:
			var res: Array = peer.get_data(avail)
			if int(res[0]) == OK:
				var buf: PackedByteArray = entry.buf
				buf.append_array(res[1])
				entry.buf = buf
		if _try_handle(entry):
			entry.done_at = now
			keep.append(entry)
		elif now - int(entry.t0) > PEER_TIMEOUT_MSEC or peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			peer.disconnect_from_host()
		else:
			keep.append(entry)
	_peers = keep


## One request per connection. Returns true once a response was sent.
func _try_handle(entry: Dictionary) -> bool:
	var raw: PackedByteArray = entry.buf
	var peer: StreamPeerTCP = entry.peer
	var head_end := find_header_end(raw)
	if head_end < 0:
		if raw.size() > MAX_HEADER_BYTES:
			_respond(peer, 431, "Request Header Fields Too Large", "request headers too large")
			return true
		return false
	var req := parse_head(raw.slice(0, head_end).get_string_from_utf8())
	var headers: Dictionary = req.headers
	if String(req.method) == "" or String(req.path) == "":
		_respond(peer, 400, "Bad Request", "malformed request line")
		return true
	if headers.has("origin"):   # browsers always send Origin on cross-site POST: no web page may feed the hen
		_respond(peer, 403, "Forbidden", "browser requests are not accepted")
		return true
	if not _host_ok(String(headers.get("host", ""))):
		_respond(peer, 403, "Forbidden", "Host must be 127.0.0.1 or localhost")
		return true
	if String(req.path).get_slice("?", 0) != METRICS_PATH:
		_respond(peer, 404, "Not Found", "only POST %s is served" % METRICS_PATH)
		return true
	if String(req.method) != "POST":
		_respond(peer, 405, "Method Not Allowed", "use POST", "Allow: POST\r\n")
		return true
	var encoding := String(headers.get("content-encoding", "")).strip_edges().to_lower()
	if encoding != "" and encoding != "identity":
		_respond(peer, 415, "Unsupported Media Type", "compressed bodies are not supported; set OTEL_EXPORTER_OTLP_COMPRESSION=none")
		return true
	var ctype := String(headers.get("content-type", "")).get_slice(";", 0).strip_edges().to_lower()
	if ctype != "application/json":
		_respond(peer, 415, "Unsupported Media Type", "only OTLP/HTTP JSON is supported; set OTEL_EXPORTER_OTLP_PROTOCOL=http/json")
		return true
	var rest := raw.slice(head_end + 4)
	var body := PackedByteArray()
	var te := String(headers.get("transfer-encoding", "")).strip_edges().to_lower()
	if te != "":
		if te != "chunked":
			_respond(peer, 501, "Not Implemented", "unsupported Transfer-Encoding")
			return true
		var dec := decode_chunked(rest)
		if String(dec.error) != "":
			_respond(peer, 413 if String(dec.error) == "too large" else 400, "Payload Too Large" if String(dec.error) == "too large" else "Bad Request", String(dec.error))
			return true
		if not bool(dec.done):
			return false
		body = dec.body
	else:
		if not headers.has("content-length"):
			_respond(peer, 411, "Length Required", "Content-Length or chunked transfer required")
			return true
		var cl_text := String(headers["content-length"]).strip_edges()
		if not cl_text.is_valid_int() or cl_text.to_int() < 0:
			_respond(peer, 400, "Bad Request", "bad Content-Length")
			return true
		var cl := cl_text.to_int()
		if cl > MAX_BODY_BYTES:
			_respond(peer, 413, "Payload Too Large", "body larger than %d bytes" % MAX_BODY_BYTES)
			return true
		if rest.size() < cl:
			return false
		body = rest.slice(0, cl)
	var doc = JSON.parse_string(body.get_string_from_utf8())
	if not (doc is Dictionary):
		_respond(peer, 400, "Bad Request", "body is not an OTLP JSON object")
		return true
	for item in parse_otlp_dict(doc):
		tokens_received.emit(item.usage, item.model, item.session)
	_respond(peer, 200, "OK", "")
	return true


static func _host_ok(host: String) -> bool:
	if host == "":
		return true   # HTTP/1.0 clients may omit it; the socket itself is loopback-only
	var h := host.strip_edges().to_lower()
	if h.begins_with("["):
		h = h.get_slice("]", 0) + "]"
	else:
		h = h.get_slice(":", 0)
	return h in ["127.0.0.1", "localhost", "[::1]"]


func _respond(peer: StreamPeerTCP, code: int, reason: String, message: String, extra_headers := "") -> void:
	peer.put_data(response_bytes(code, reason, message, extra_headers))
	if code != 200:
		print("[otel] %d %s: %s" % [code, reason, message])


## The exact bytes of a response: Content-Length is the body's UTF-8 byte count.
static func response_bytes(code: int, reason: String, message: String, extra_headers := "") -> PackedByteArray:
	var body := "{\"partialSuccess\":{}}" if code == 200 else JSON.stringify({"code": code, "message": message})
	var b := body.to_utf8_buffer()
	var head := "HTTP/1.1 %d %s\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n%s\r\n" % [
		code, reason, b.size(), extra_headers]
	var out := head.to_utf8_buffer()
	out.append_array(b)
	return out


## Byte index of the CRLF CRLF that ends the headers, -1 if not there yet.
static func find_header_end(raw: PackedByteArray) -> int:
	var n := mini(raw.size(), MAX_HEADER_BYTES + 4)
	for i in range(0, n - 3):
		if raw[i] == 13 and raw[i + 1] == 10 and raw[i + 2] == 13 and raw[i + 3] == 10:
			return i
	return -1


static func parse_head(text: String) -> Dictionary:
	var lines := text.split("\r\n")
	var first := lines[0].strip_edges().split(" ", false)
	var out := {"method": "", "path": "", "headers": {}}
	if first.size() == 3 and first[2].begins_with("HTTP/"):
		out.method = first[0].to_upper()
		out.path = first[1]
	for i in range(1, lines.size()):
		var c := lines[i].find(":")
		if c > 0:
			out.headers[lines[i].substr(0, c).strip_edges().to_lower()] = lines[i].substr(c + 1).strip_edges()
	return out


static func _find_crlf(data: PackedByteArray, from: int) -> int:
	for i in range(from, data.size() - 1):
		if data[i] == 13 and data[i + 1] == 10:
			return i
	return -1


## HTTP/1.1 chunked body -> {"done": bool, "body": PackedByteArray, "error": String ("" = fine so far)}.
static func decode_chunked(data: PackedByteArray) -> Dictionary:
	var out := PackedByteArray()
	var pos := 0
	while true:
		var eol := _find_crlf(data, pos)
		if eol < 0:
			return {"done": false, "body": out, "error": "too large" if data.size() - pos > 64 else ""}
		var size_text := data.slice(pos, eol).get_string_from_ascii().get_slice(";", 0).strip_edges()
		if size_text == "" or size_text.length() > 8 or not size_text.is_valid_hex_number(false):
			return {"done": true, "body": out, "error": "bad chunk size"}
		var n := size_text.hex_to_int()
		if out.size() + n > MAX_BODY_BYTES:
			return {"done": true, "body": out, "error": "too large"}
		pos = eol + 2
		if n == 0:
			while true:   # optional trailer fields, then an empty line
				var t_eol := _find_crlf(data, pos)
				if t_eol < 0:
					return {"done": false, "body": out, "error": ""}
				if t_eol == pos:
					return {"done": true, "body": out, "error": ""}
				pos = t_eol + 2
		if data.size() < pos + n + 2:
			return {"done": false, "body": out, "error": ""}
		out.append_array(data.slice(pos, pos + n))
		if data[pos + n] != 13 or data[pos + n + 1] != 10:
			return {"done": true, "body": out, "error": "missing CRLF after chunk"}
		pos += n + 2
	return {"done": false, "body": out, "error": ""}


## OTLP/HTTP JSON text -> [{usage, model, session}] (see parse_otlp_dict).
func parse_otlp_json(body: String) -> Array:
	var doc = JSON.parse_string(body)
	return parse_otlp_dict(doc) if doc is Dictionary else []


## Token usage from an OTLP metrics document, one entry per (model, session):
## {"usage": {input_tokens, output_tokens, cache_creation_input_tokens, cache_read_input_tokens}, "model", "session"}.
## DELTA sums (aggregationTemporality 1, Claude Code's default) count as sent. CUMULATIVE sums (2) count the increase
## per series = metric + resource attributes + point attributes + startTimeUnixNano; a series first seen that started
## before this receiver did is only baselined (it holds tokens from before the game was watching); a value that went
## down is a restarted counter and counts in full.
func parse_otlp_dict(doc: Dictionary) -> Array:
	var by_key := {}
	var rms = doc.get("resourceMetrics", [])
	if not (rms is Array):
		return []
	for rm in rms:
		if not (rm is Dictionary):
			continue
		var res = rm.get("resource", {})
		var rattrs := _attrs_dict(res.get("attributes", []) if res is Dictionary else [])
		var rkey := _stable_key(rattrs)
		var sms = rm.get("scopeMetrics", [])
		for sm in (sms if sms is Array else []):
			if not (sm is Dictionary):
				continue
			var ms = sm.get("metrics", [])
			for metric in (ms if ms is Array else []):
				if not (metric is Dictionary) or String(metric.get("name", "")) != TOKEN_METRIC:
					continue
				var sum_obj = metric.get("sum", {})
				if not (sum_obj is Dictionary):
					continue
				var temporality := int(sum_obj.get("aggregationTemporality", 1))
				var dps = sum_obj.get("dataPoints", [])
				for dp in (dps if dps is Array else []):
					if not (dp is Dictionary):
						continue
					var val := _dp_int(dp)
					if val < 0:
						continue
					var attrs := _attrs_dict(dp.get("attributes", []))
					var kind := String(attrs.get("type", "input")).to_lower()
					var model := String(attrs.get("model", "claude-otel"))
					var session := String(attrs.get("session.id", rattrs.get("session.id", "otel")))
					var delta := val
					if temporality == 2:
						var start := _nano(dp.get("startTimeUnixNano", "0"))
						var ckey := "%s|%s|%s|%d" % [TOKEN_METRIC, rkey, _stable_key(attrs), start]
						if _last_cum.has(ckey):
							var prev := int(_last_cum[ckey])
							delta = val - prev if val >= prev else val
						elif start <= 0 or start < listen_started_unix_nano:
							delta = 0   # unknown start / started before we listened: baseline only
						if _last_cum.size() >= MAX_CUMULATIVE_KEYS and not _last_cum.has(ckey):
							_last_cum.clear()
						_last_cum[ckey] = val
					if delta <= 0:
						continue
					var gkey := model + "\n" + session
					if not by_key.has(gkey):
						by_key[gkey] = {"usage": {"input_tokens": 0, "output_tokens": 0, "cache_creation_input_tokens": 0,
							"cache_read_input_tokens": 0}, "model": model, "session": session}
					var field := _map_token_field(kind)
					var usage: Dictionary = by_key[gkey].usage
					usage[field] = int(usage[field]) + delta
	return by_key.values()


static func _nano(v) -> int:
	if v is String:
		return v.to_int() if v.is_valid_int() else 0
	if v is float or v is int:
		return int(v)
	return 0


static func _dp_int(dp: Dictionary) -> int:
	if dp.has("asInt"):
		var v = dp.get("asInt")
		if v is String:
			return v.to_int() if v.strip_edges().is_valid_int() else -1
		if v is float or v is int:
			return int(v)
		return -1
	if dp.has("asDouble"):
		var d = dp.get("asDouble")
		if d is String:
			return int(round(d.to_float())) if d.is_valid_float() else -1
		if d is float or d is int:
			return int(round(float(d)))
	return -1


static func _attrs_dict(arr) -> Dictionary:
	var d := {}
	if not (arr is Array):
		return d
	for a in arr:
		if not (a is Dictionary):
			continue
		var k := String(a.get("key", ""))
		var v = a.get("value", {})
		if not (v is Dictionary):
			continue
		if v.has("stringValue"):
			d[k] = String(v.stringValue)
		elif v.has("intValue"):
			d[k] = str(v.intValue)
		elif v.has("doubleValue"):
			d[k] = str(v.doubleValue)
		elif v.has("boolValue"):
			d[k] = str(v.boolValue)
	return d


static func _stable_key(d: Dictionary) -> String:
	var keys := d.keys()
	keys.sort()
	var parts := PackedStringArray()
	for k in keys:
		parts.append("%s=%s" % [k, d[k]])
	return "\u001f".join(parts)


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
