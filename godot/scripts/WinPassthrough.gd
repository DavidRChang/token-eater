extends RefCounted
## Main 以 preload 取用（不註冊 class_name：headless 跑法沒有編輯器的全域類別快取）。
## 整窗滑鼠穿透開關（跨平台包裝）。
## macOS：Godot 的 WINDOW_FLAG_MOUSE_PASSTHROUGH 就會穿到別的 app。
## Linux (X11; on a Wayland desktop the game runs through XWayland): there the game does not hear about the mouse while it
## is over another app, so a window that lets every click through would never notice the mouse coming back. The window gets
## its clickable areas instead (set_areas) and the X server lets the clicks everywhere else through.
## Windows：那個旗標只回 HTTRANSPARENT（僅同一程式的視窗有效），要改 WS_EX_TRANSPARENT 才穿得到 Chrome；
## GDScript 沒有 Win32 FFI，所以用 OS.execute_with_pipe 常駐一個 PowerShell 小幫手（tools/win_passthrough.ps1），
## 走 stdin 送指令。小幫手約 1 秒才起來，之前送的行會在管線裡排隊，起來就補套。
## 2026-12-17 perf-lag-fix：以前每個視窗（Main + 每隻 CoopHen）各開一個小幫手（一個約 75 MB），現在整個遊戲共用一個（static 那幾個）：
##   第一個 start() 開它、之後的接上去（_shared_refs 加一）；每個視窗送「set <自己的 hwnd> 1/0」；最後一個 stop() 才關。
##   Windows 有小幫手時不再先叫 Godot 的 window_set_flag：它會同步重寫 GWL_EXSTYLE，緊接著小幫手又改一次（style 來回改 → 點擊延遲、被吃掉）。

static var _shared_pipe: FileAccess   # 共用小幫手的 stdin（null = 沒在跑）
static var _shared_pid := -1
static var _shared_refs := 0          # 接在上面的視窗數
static var _shared_main_hwnd := 0     # 小幫手開的時候給的 -Hwnd（主視窗）："top"（hwnd 0）拉的就是它

const NOWHERE := Vector2i(-100000, -100000)
const STILL_SEC := 3.0                # XWayland: a mouse that has not moved for this long counts as gone (mouse_position)
const SLACK_PX := 1.0                 # X11: smaller moves of the areas are not sent
static var _x11 := DisplayServer.get_name() == "X11"
static var _xwayland := _x11 and OS.get_environment("WAYLAND_DISPLAY") != ""
static var _mouse_at := NOWHERE
static var _mouse_moved := 0          # msec

var _hwnd := 0       # 這個視窗的原生 handle（set 指令帶這個）
var _started := false   # 這一份接上共用小幫手了（stop 只扣一次）
var _on := false   # 最後一次送出的狀態，reapply 用
var _win := DisplayServer.MAIN_WINDOW_ID   # 管哪個視窗（第二隻雞 CodexCoop 是另一個原生視窗，2026-11-23）
var _window: Window
var _areas: Array[PackedVector2Array] = [PackedVector2Array()]   # X11: the areas the X server has now (this = nothing sent yet)


func start(repo_root: String, window: Window) -> void:
	_window = window
	_win = window.get_window_id()
	if OS.get_name() != "Windows" or DisplayServer.get_name() == "headless":
		return   # headless（回放／測試）沒有視窗，別白開小幫手
	var hwnd := DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE, _win)
	_attach(hwnd, _launch.bind(repo_root))


## 接上共用的小幫手（還沒有就用 launch 開一個；launch 回 {stdio, pid}，空的 = 開不起來）。回傳接上了沒。
## start() 給真的 PowerShell；測試給假的（寫進暫存檔的 FileAccess）。
func _attach(hwnd: int, launch: Callable) -> bool:
	if _started:
		return true
	if _shared_pipe == null:
		var info: Dictionary = launch.call()
		if info.is_empty() or info.get("stdio") == null:
			return false
		_shared_pipe = info.stdio
		_shared_pid = int(info.get("pid", -1))
		_shared_main_hwnd = int(info.get("main_hwnd", 0))
	_hwnd = hwnd
	_shared_refs += 1
	_started = true
	return true


## 開共用的小幫手：-Hwnd 一律給主視窗（"top" = 拉主視窗；別的視窗都用 "set <hwnd>"、"top <hwnd>" 指名）。
static func _launch(repo_root: String) -> Dictionary:
	var script := _script_path(repo_root)
	if script == "":
		push_warning("打包版找不到或寫不出 win_passthrough.ps1，雞以外的區域會擋住底下的 app")
		return {}
	var main_hwnd := DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE, DisplayServer.MAIN_WINDOW_ID)
	var info := OS.execute_with_pipe("powershell", [
		"-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden",
		"-File", script, "-Hwnd", str(main_hwnd), "-ParentPid", str(OS.get_process_id())], false)
	if info.is_empty():
		push_warning("啟動不了 win_passthrough.ps1，雞以外的區域會擋住底下的 app")
		return {}
	return {"stdio": info.stdio, "pid": info.pid, "main_hwnd": main_hwnd}


## 開發期跑 repo 裡的 tools/win_passthrough.ps1。打包版的檔在 pck 裡（res://bundle/），PowerShell 讀不到，
## 每次啟動照位元組複製一份到使用者資料夾再跑（跟著遊戲版本更新）。
static func _script_path(repo_root: String) -> String:
	if not AppConfig.shipped():
		var dev := ProjectSettings.globalize_path(repo_root.path_join("tools/win_passthrough.ps1"))
		return dev if FileAccess.file_exists(dev) else ""   # missing helper: _launch warns, the game runs without click-through
	var bytes := FileAccess.get_file_as_bytes("res://bundle/win_passthrough.ps1")
	if bytes.is_empty():
		return ""
	var dst := OS.get_user_data_dir().path_join("win_passthrough.ps1")
	var f := FileAccess.open(dst, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_buffer(bytes)
	f.close()
	return dst


# ---------------------------------------------------------------- 指令（一行一個；tools/win_passthrough.ps1 解析）

## 某個視窗開／關整窗穿透。
static func command_set(hwnd: int, on: bool) -> String:
	return "set %d %d" % [hwnd, 1 if on else 0]


## 拉到所有置頂視窗最上面（不搶焦點）：hwnd 0 = 小幫手的 -Hwnd（主視窗）。
static func command_top(hwnd: int) -> String:
	return "top" if hwnd == 0 else "top %d" % hwnd


## 把某個行程的視窗拉到前面：hint 只留可見字元（換行、控制字元拿掉：一行一個指令），最多 120 字。
static func command_focus(pid: int, hint: String) -> String:
	var clean := ""
	for ch in hint:
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127:
			clean += ch
	return "focus %d %s" % [pid, clean.strip_edges().left(120)]


## 送一行給共用小幫手（這一份沒接上就不送）。
func _send(line: String) -> bool:
	if not _started or _shared_pipe == null:
		return false
	_shared_pipe.store_line(line)
	_shared_pipe.flush()
	return true


func set_passthrough(on: bool) -> void:
	_on = on
	if _send(command_set(_hwnd, on)):
		return   # Windows：只讓小幫手改 ex-style（Godot 的旗標不先改一次，免得 style 來回被重寫）
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, on, _win)


## 視窗改大小後 Godot 可能重寫 ex-style，把最後狀態再送一次。
func reapply() -> void:
	if not _x11:   # there the areas stay set (set_areas)
		set_passthrough(_on)


# ---------------------------------------------------------------- X11: clickable areas

## The window takes the mouse by its areas (set_areas), not as a whole (set_passthrough).
static func by_areas() -> bool:
	return _x11


## Where the mouse is on the screen. Under XWayland the position just stops when the mouse goes on to a Wayland app, and no
## event says so: after STILL_SEC without a move it is NOWHERE, or what it touched last would stay hovered for good.
static func mouse_position() -> Vector2i:
	var at := DisplayServer.mouse_get_position()
	if not _xwayland:
		return at
	var now := Time.get_ticks_msec()
	if at != _mouse_at:
		_mouse_at = at
		_mouse_moved = now
	return at if now - _mouse_moved < STILL_SEC * 1000.0 else NOWHERE


## Every frame: these areas of the window (outlines, interface coordinates) take the mouse, the rest lets it through.
func set_areas(areas: Array[PackedVector2Array]) -> void:
	var to_px := Transform2D.IDENTITY.scaled(Vector2.ONE * _window.content_scale_factor)
	var px: Array[PackedVector2Array] = []
	for a in areas:
		px.append(to_px * a)
	if _close_to(px, _areas):
		return
	_areas = px
	_window.mouse_passthrough = px.is_empty()   # an empty polygon would mean: the whole window takes the mouse
	_window.mouse_passthrough_polygon = polygon_of(px)


## The same areas and no corner further than SLACK_PX away: while she breathes, the X server need not hear about every frame.
static func _close_to(a: Array[PackedVector2Array], b: Array[PackedVector2Array]) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if a[i].size() != b[i].size():
			return false
		for j in a[i].size():
			if a[i][j].distance_squared_to(b[i][j]) > SLACK_PX * SLACK_PX:
				return false
	return true


## One closed line around all the areas. What it goes around twice is outside again (even-odd rule), so areas that overlap
## (the pet sits in her nest) become one first. From the corner of the window to every piece and back the same way.
static func polygon_of(areas: Array[PackedVector2Array]) -> PackedVector2Array:
	var pieces: Array[PackedVector2Array] = []
	for a in areas:
		var whole := a
		var i := 0
		while i < pieces.size():
			var both := Geometry2D.merge_polygons(whole, pieces[i]).filter(
				func(line: PackedVector2Array) -> bool: return not Geometry2D.is_polygon_clockwise(line))   # clockwise = a hole
			if both.size() == 1:
				whole = both[0]
				pieces.remove_at(i)
				i = 0   # it is larger now: it may reach one that was apart before
			else:
				i += 1
		pieces.append(whole)
	var out := PackedVector2Array()
	for p in pieces:
		out.append(Vector2.ZERO)
		out.append_array(p)
		out.append(p[0])
	return out


## 把視窗拉到所有置頂視窗最上面、不搶焦點：hwnd = 0 是主視窗（合成時母雞要蓋過收藏頁），不然是那個視窗的原生 handle
## （合成材料的透明視窗要再疊在母雞上面）。Windows 交給小幫手照順序做（SWP_NOACTIVATE，只改 z 順序：玩家剛點的不是
## 我們的視窗也拉得上來）；小幫手沒起來、或別的平台：主視窗用 Godot 的 window_move_to_foreground（會搶焦點），別的視窗不動
## （剛 show 出來的本來就在最上面）。
## 小幫手在跑：raise_window 不會搶焦點（可以一直叫）。
func can_raise_quietly() -> bool:
	return _started and _shared_pipe != null


func raise_window(hwnd := 0) -> void:
	if _send(command_top(hwnd)):
		return
	if hwnd == 0 and DisplayServer.get_name() != "headless":
		DisplayServer.window_move_to_foreground()


## 把某個行程（Claude 的 pid）所在的視窗拉到前面（「?」冒出來時點雞，2026-11-27）：小幫手往上找它的祖先（終端機、VS Code）
## 擁有的視窗，標題有 hint（那個 session 的資料夾名）的優先。只有 Windows；小幫手沒起來就回 false。
func focus_process(pid: int, hint: String) -> bool:
	if pid <= 0:
		return false
	return _send(command_focus(pid, hint))


## 這一份放手；最後一份放手才關小幫手（stdin 關閉，小幫手的 ReadLine 回 null 就結束；保險再殺一次）。叫兩次只算一次。
func stop() -> void:
	if not _started:
		return
	_started = false
	_shared_refs -= 1
	if _shared_refs > 0:
		return
	_shared_refs = 0
	if _shared_pipe != null:
		_shared_pipe.close()
		_shared_pipe = null
	if _shared_pid > 0:
		OS.kill(_shared_pid)
	_shared_pid = -1
	_shared_main_hwnd = 0


## 共用小幫手的狀態（測試用）：{refs, pid, running}。
static func shared_state() -> Dictionary:
	return {"refs": _shared_refs, "pid": _shared_pid, "running": _shared_pipe != null, "main_hwnd": _shared_main_hwnd}
