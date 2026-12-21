class_name PyCompat
extends RefCounted
## monitor.py 移植（M1.5）的相容層：讓 GDScript 產生的事件流與 Python 逐位元相同。
## 涵蓋 json.dumps 的排版、float 的 repr、round(x, 4)、datetime.fromisoformat、
## Python 3 的 round()（四捨六入五成雙）。

const SCALE := 10

## 已排好版的數字（例如 "12345.6"）：json_line 原樣輸出，不再經過 Godot 的 float 轉字串。
class Raw:
	var text: String
	func _init(t: String) -> void:
		text = t


static func raw(t: String) -> Raw:
	return Raw.new(t)


# ---------------------------------------------------------------- 數值

## Python 3 的 round(x)：.5 取偶數。
static func round_half_even(x: float) -> int:
	var fl := floorf(x)
	if x - fl == 0.5:
		var i := int(fl)
		return i if i % 2 == 0 else i + 1
	return int(round(x))


## token -> 內部整數單位（token × SCALE），同 monitor.py 的 to10()。
static func to10(v: float) -> int:
	return round_half_even(v * SCALE)


## Python repr(n10 / 10)：內部整數單位換回 token 的字串（"12345.6" / "200000.0"）。
static func tenths_repr(n10: int) -> String:
	var a := absi(n10)
	var s := "%d.%d" % [a / SCALE, a % SCALE]
	return ("-" + s) if n10 < 0 else s


## IEEE 754 位元：回傳 [尾數(含隱含位), 二進位指數]，x = M × 2^e。
static func _decompose(x: float) -> Array:
	var bits := PackedFloat64Array([x]).to_byte_array().decode_s64(0)
	var exp := (bits >> 52) & 0x7FF
	var frac := bits & 0xFFFFFFFFFFFFF
	if exp == 0:
		return [frac, -1074]
	return [frac | (1 << 52), exp - 1075]


## Python repr(round(x, 4))，x ≥ 0：以 double 的精確值做十進位四位四捨六入五成雙
## （CPython 用 dtoa mode 3，這裡用整數算術重現），再去掉尾端的 0。
static func round4_repr(x: float) -> String:
	if x <= 0.0:
		return "0.0"
	var me := _decompose(x)
	var m: int = me[0]
	var e: int = me[1]
	# x × 10^4 = M × 625 × 2^(e+4)；M < 2^53，M × 625 < 2^63 不溢位
	var n := m * 625
	var sh := -(e + 4)
	var q := 0
	if sh <= 0:
		q = n << (-sh)
	elif sh >= 64:
		q = 0
	elif sh == 63:
		q = 1 if n > (1 << 62) else 0
	else:
		q = n >> sh
		var r := n & ((1 << sh) - 1)
		var half := 1 << (sh - 1)
		if r > half or (r == half and (q & 1) == 1):
			q += 1
	var ip := q / 10000
	var fp := q % 10000
	if fp == 0:
		return "%d.0" % ip
	var frac := "%04d" % fp
	while frac.ends_with("0"):
		frac = frac.substr(0, frac.length() - 1)
	return "%d.%s" % [ip, frac]


## 非決定性的牆上時鐘 float（start/stop/heartbeat 的 ts）；不需與 Python 逐位元相同。
static func float_repr(v: float) -> String:
	var s := String.num(v, 6)
	if not s.contains(".") and not s.contains("e"):
		s += ".0"
	return s


# ---------------------------------------------------------------- 時間戳

static var _ts_re := RegEx.create_from_string(
	"^(\\d{4})-(\\d{2})-(\\d{2})(?:[T ](\\d{2}):(\\d{2})(?::(\\d{2})(?:[.,](\\d{1,6})\\d*)?)?)?(Z|[+-]\\d{2}:?\\d{2})?$")


## datetime.fromisoformat(s).timestamp() 的整數版：回傳 epoch 微秒；缺或壞回 -1。
## 無時區視為 UTC（同 monitor.py parse_ts）。
static func parse_ts_us(s) -> int:
	if not (s is String):
		return -1
	var m := _ts_re.search(s)
	if m == null:
		return -1
	var year := int(m.get_string(1))
	var month := int(m.get_string(2))
	var day := int(m.get_string(3))
	var hour := int(m.get_string(4)) if m.get_string(4) != "" else 0
	var minute := int(m.get_string(5)) if m.get_string(5) != "" else 0
	var second := int(m.get_string(6)) if m.get_string(6) != "" else 0
	if month < 1 or month > 12 or day < 1 or day > 31 or hour > 23 or minute > 59 or second > 59:
		return -1
	var frac := m.get_string(7)
	var us := int((frac + "000000").substr(0, 6)) if frac != "" else 0
	var epoch := Time.get_unix_time_from_datetime_dict({
		"year": year, "month": month, "day": day,
		"hour": hour, "minute": minute, "second": second})
	var tz := m.get_string(8)
	if tz != "" and tz != "Z":
		var sign := -1 if tz.begins_with("-") else 1
		var digits := tz.substr(1).replace(":", "")
		if digits.length() != 4:
			return -1
		epoch -= sign * (int(digits.substr(0, 2)) * 3600 + int(digits.substr(2, 2)) * 60)
	return epoch * 1000000 + us


## 微秒 -> Python 的 float 秒（同 timedelta.total_seconds 的整數除法，得到相同的 double）。
static func us_to_float(us: int) -> float:
	return float(us) / 1000000.0


## Python repr(timestamp)：微秒轉 "秒.小數"，去掉尾端 0（至少留一位）。
## 紀錄檔時間戳為毫秒精度（13 位有效數字），此寫法與 repr 的最短表示一致。
static func us_repr(us: int) -> String:
	var sec := us / 1000000
	var frac := "%06d" % (us % 1000000)
	while frac.length() > 1 and frac.ends_with("0"):
		frac = frac.substr(0, frac.length() - 1)
	return "%d.%s" % [sec, frac]


# ---------------------------------------------------------------- JSON

## json.loads(path.read_text(encoding="utf-8-sig"))：容忍 Windows 編輯器寫入的 BOM；
## 讀不到或不是合法 JSON 回 null。
static func read_json(path: String):
	var text := FileAccess.get_file_as_string(path)
	if text.begins_with(char(0xFEFF)):
		text = text.substr(1)
	return JSON.parse_string(text)


## 原子寫入 JSON：先寫 .tmp，舊檔轉 .bak，再改名（state.json / inventory.json 共用）。
static func write_json_atomic(path: String, obj: Dictionary) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("無法寫入 %s" % tmp)
		return false
	f.store_string(JSON.stringify(obj, "  ", false))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + ".bak")
	DirAccess.rename_absolute(tmp, path)
	return true


## json.dumps(obj, ensure_ascii=False) 的排版：{"k": v, "k2": v2}，依 Dictionary 插入順序。
static func json_line(obj: Dictionary) -> String:
	var parts := PackedStringArray()
	for k in obj:
		parts.append("%s: %s" % [JSON.stringify(String(k)), _json_value(obj[k])])
	return "{" + ", ".join(parts) + "}"


static func _json_value(v) -> String:
	# null / bool / int / String 的 JSON.stringify 輸出與 json.dumps 相同；只有 Raw 與 float 要特別處理
	if v is Raw:
		return v.text
	if v is float:
		return float_repr(v)
	return JSON.stringify(v)


## 內部整數單位 -> "12,345"（Python 的 f"{n10 / SCALE:,.0f}"：四捨六入五成雙）。
static func tokens_str(n10: int) -> String:
	return commas(round_half_even(n10 / float(SCALE)))


## 秒數 -> "m:ss"（負數夾成 0:00）。
static func mmss(sec: float) -> String:
	var s := maxi(int(sec), 0)
	return "%d:%02d" % [s / 60, s % 60]


## 秒數 -> "h:mm:ss"（負數夾成 0:00:00）。
static func hmmss(sec: float) -> String:
	var s := maxi(int(sec), 0)
	return "%d:%02d:%02d" % [s / 3600, s / 60 % 60, s % 60]


## 千分位（Python 的 {:,}）。
static func commas(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	var cnt := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		cnt += 1
		if cnt % 3 == 0 and i > 0:
			out = "," + out
	return ("-" + out) if n < 0 else out
