extends "res://tests/ad_render.gd"
## 火雞短片（2026-11-26 David：給社群經營 agent 的直式短片，三隻雞吃幣、染成火雞）：ad_render.gd 照樣錄，只多兩件事——
##   劇本 "turkey": {"body": "#7a4a28", "head": "#a9c4e0", "puff": "#8a5a38"}
##     身體、頭各自換羽毛色（同 main 分支 HenRig.FX_SHADER 的 feather：只換亮、不太飽和的白羽毛跟它的陰影；雞冠、喙、尾羽、外框不動），
##     頭另一個顏色 = 火雞光禿禿的藍白臉（咬一口的閃光只讓羽毛變亮、不變色，見著色器）。puff = 吃東西、變胖時飛出來的羽毛粒子的顏色。進化閃白照 rig 的 _white 每格同步。
##     只在這次錄影的記憶體裡改材質，遊戲本身的程式、圖都不動。
##   遊戲音效：錄影時 Main 不是主場景、沒有 Sfx 節點（不出聲），這裡掛一個只記不播的 Sfx，每個 Sfx.play 記進 sfx.jsonl
##     （{cue, pitch, db, frame, t}，gap 規則照 Sfx._play、用錄影時間算），合成時用 ads/video/public/sfx/game_<cue>.wav 混。
##   godot --path godot --fixed-fps 30 -s res://tests/turkey_render.gd -- --events=<空的 jsonl> --from-start
##       --no-session --heartbeat=99999 --trailer-timeline=<json> --trailer-out=<目錄>

const TURKEY_SHADER := """
shader_type canvas_item;
uniform float white = 0.0;
uniform vec4 feather_color : source_color = vec4(1.0);
varying vec4 v_mod;
void vertex() { v_mod = COLOR; }
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float lum = dot(t.rgb, vec3(0.299, 0.587, 0.114));
	float mx = max(t.r, max(t.g, t.b));
	float sat = mx > 0.001 ? (mx - min(t.r, min(t.g, t.b))) / mx : 0.0;
	float w = smoothstep(0.45, 0.65, lum) * (1.0 - smoothstep(0.3, 0.45, sat));
	// 咬一口、進化集氣時 Hen 把 self_modulate 調到 > 1（白雞看起來只是更白）：換過色的羽毛先把亮度乘上去、到白為止再換色，
	// 不然棕色乘 1.7 會變橘
	float ml = dot(v_mod.rgb, vec3(0.299, 0.587, 0.114));
	vec3 feat = clamp(feather_color.rgb * (min(lum * ml, 1.0) / 0.9), 0.0, 1.0);
	vec4 c = vec4(mix(t.rgb * v_mod.rgb, feat, w), t.a * v_mod.a);
	c.rgb = mix(c.rgb, vec3(1.0), clamp(white, 0.0, 1.0));
	COLOR = c;
}
"""


class LogSfx extends Sfx:
	var rec: Object

	func _ready() -> void:
		pass   # 不載音檔、不出聲：只記

	func _play(cue: String, pitch: float, db: float, ends_in := -1.0) -> void:
		rec._log_sfx(cue, pitch, db, ends_in)


var _mat_body: ShaderMaterial
var _mat_head: ShaderMaterial
var _puff := Color.WHITE
var _sfx_file: FileAccess
var _sfx_last := {}


func _setup() -> void:
	super._setup()
	var tk: Dictionary = _tl.get("turkey", {})
	if not tk.is_empty():
		var sh := Shader.new()
		sh.code = TURKEY_SHADER
		_mat_body = ShaderMaterial.new()
		_mat_body.shader = sh
		_mat_body.set_shader_parameter("feather_color", Color.html(String(tk.get("body", "#7a4a28"))))
		_mat_head = ShaderMaterial.new()
		_mat_head.shader = sh
		_mat_head.set_shader_parameter("feather_color", Color.html(String(tk.get("head", tk.get("body", "#7a4a28")))))
		_puff = Color.html(String(tk.get("puff", tk.get("body", "#7a4a28"))))
		_main._fx.child_entered_tree.connect(_tint_puff)
		process_frame.connect(_keep_turkey)
		_keep_turkey()
	_sfx_file = FileAccess.open(_out.path_join("sfx.jsonl"), FileAccess.WRITE)
	var s := LogSfx.new()
	s.rec = self
	s.cfg = _main.cfg
	get_root().add_child(s)


## 每格：材質還掛著（保險）、進化閃白跟 rig 同步。
func _keep_turkey() -> void:
	var rig: Node = _main.hen._rig
	if rig == null or not is_instance_valid(rig):
		return
	for pair in [[rig._body, _mat_body], [rig._head, _mat_head], [rig._mouth, _mat_head]]:
		var n: CanvasItem = pair[0]
		if n.material != pair[1]:
			n.use_parent_material = false
			n.material = pair[1]
	var w := float(rig._white)
	_mat_body.set_shader_parameter("white", w)
	_mat_head.set_shader_parameter("white", w)


## 吃東西、變胖時飛出來的白羽毛粒子 → 火雞色（JuiceFx.feathers 先設好 modulate 才 add_child）。
func _tint_puff(n: Node) -> void:
	if n is Sprite2D and (n as Sprite2D).texture != null and (n as Sprite2D).texture.resource_path.ends_with("fx_feather.png"):
		(n as Sprite2D).modulate *= _puff


func _log_sfx(cue: String, pitch: float, db: float, _ends_in: float) -> void:
	if _skip or not _ready_to_run or _sfx_file == null or not Sfx.CUES.has(cue) or _frames >= _total:
		return
	var gap := float(Sfx.CUES[cue].get("gap", 0.03))
	if _t - float(_sfx_last.get(cue, -99.0)) < gap:
		return
	_sfx_last[cue] = _t
	_sfx_file.store_line(JSON.stringify({"cue": cue, "pitch": pitch, "db": db, "frame": _frames, "t": snappedf(_frames / _fps, 0.001)}))
	_sfx_file.flush()
