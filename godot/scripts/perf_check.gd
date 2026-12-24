class_name PerfCheck extends Node

# 성능 측정: looks at the city from near, middle and far for a few seconds each and shows how smoothly it runs, with a
# button that copies the result as text (device and graphics chip, no personal data).

const VIEWS := [["가까이", 190.0], ["중간", 700.0], ["멀리", 2200.0]]
const SETTLE := 1.2
const LOOK := 3.2

var main: Node3D
var running := false
var _view := -1
var _t := 0.0
var _last := 0
var _frames := PackedFloat32Array()
var _all := PackedFloat32Array()
var _rows: Array = []
var _was := {}
var _spot := Vector3.ZERO
var _draws := 0
var _prims := 0
var _banner: PanelContainer
var _banner_text: Label
var _card: PanelContainer
var report := ""

func setup(m: Node3D) -> void:
	main = m
	name = "PerfCheck"
	process_priority = 100

func start() -> void:
	if running or main._busy:
		return
	var hud: SkylinesHUD = main.hud
	hud.close_panels()
	close()
	var cam: SkylinesCamera = main.cam
	_was = {"target": cam.target, "dist": cam.distance, "yaw": cam.yaw_deg, "pitch": cam.pitch_deg, "cap": Engine.max_fps}
	_spot = _middle(main.sim)
	running = true
	_rows = []
	_all.clear()
	_view = -1
	Engine.max_fps = 0
	if _banner == null:
		_banner = hud._panel(Color(0.045, 0.07, 0.115, 0.95), 12, 10)
		_banner.z_index = 58
		_banner_text = hud._label("", 15)
		_banner.add_child(_banner_text)
		hud._root.add_child(_banner)
	_banner.visible = true
	_next()

# The densest square of the city
static func _middle(sim: CitySimulation) -> Vector3:
	var cells := {}
	var best := Vector3(TerrainField.WORLD_CENTER, 0, TerrainField.WORLD_CENTER)
	var most := 0
	for b in sim.buildings:
		var k := Vector2i(int(b["pos"].x / 200.0), int(b["pos"].z / 200.0))
		cells[k] = int(cells.get(k, 0)) + 1
		if cells[k] > most:
			most = cells[k]
			best = b["pos"]
	return best

func _next() -> void:
	_view += 1
	_t = 0.0
	_last = 0
	_frames.clear()
	_draws = 0
	_prims = 0
	if _view >= VIEWS.size():
		_finish()
		return
	_banner_text.text = "성능을 재는 중입니다 · %s (%d/%d)" % [VIEWS[_view][0], _view + 1, VIEWS.size()]
	_banner.reset_size()
	_banner.position = Vector2((main.hud._root.size.x - _banner.size.x) * 0.5, 84.0)

func _process(_dt: float) -> void:
	if not running:
		return
	var cam: SkylinesCamera = main.cam
	cam.target = _spot
	cam.distance = VIEWS[_view][1]
	cam.yaw_deg = 32.0 + _t * 9.0
	cam.pitch_deg = 34.0
	cam.snap_immediately()
	var now := Time.get_ticks_usec()
	var sec := float(now - _last) / 1000000.0 if _last > 0 else 0.0
	_last = now
	_t += sec
	if _t < SETTLE or sec <= 0.0:
		return
	_frames.append(sec)
	_draws = maxi(_draws, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
	_prims = maxi(_prims, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
	if _t >= SETTLE + LOOK:
		_all.append_array(_frames)
		var m := measure(_frames)
		_rows.append([VIEWS[_view][0], m[0], m[1], _draws, _prims])
		_next()

# [mean frames per second, mean of the slowest hundredth]
static func measure(frames: PackedFloat32Array) -> Array:
	if frames.is_empty():
		return [0.0, 0.0]
	var f := frames.duplicate()
	f.sort()
	var sum := 0.0
	for s in f:
		sum += s
	var n := maxi(1, int(ceil(float(f.size()) * 0.01)))
	var slow := 0.0
	for i in range(n):
		slow += f[f.size() - 1 - i]
	return [float(f.size()) / sum, float(n) / slow]

func _finish() -> void:
	running = false
	Engine.max_fps = _was["cap"]
	var cam: SkylinesCamera = main.cam
	cam.target = _was["target"]
	cam.distance = _was["dist"]
	cam.yaw_deg = _was["yaw"]
	cam.pitch_deg = _was["pitch"]
	cam.snap_immediately()
	_banner.visible = false
	main.tune.rest(3.0)
	report = _text()
	_show()

func _text() -> String:
	var sim: CitySimulation = main.sim
	var vp := main.get_viewport()
	var px := DisplayServer.window_get_size()
	var hz := DisplayServer.screen_get_refresh_rate()
	var m := measure(_all)
	var out: Array = ["Metroville 3D %s 성능 측정" % GameVersion.display()]
	out.append("기종: %s · %s" % [OS.get_model_name(), OS.get_name()])
	out.append("그래픽 칩: %s" % RenderingServer.get_video_adapter_name())
	out.append("화면: %d×%d%s · 3D 해상도 %d%% · 화질 %s%s" % [px.x, px.y, " · %dHz" % roundi(hz) if hz > 0.0 else "", roundi(vp.scaling_3d_scale * 100.0),
		main.QUALITY_NAMES[main._quality], "(자동)" if main.tune.on else ""])
	out.append("도시: 인구 %s명 · 건물 %s동" % [CitySimulation._fmt(int(sim.state["population"])), CitySimulation._fmt(sim.buildings.size())])
	for r in _rows:
		out.append("%s: %.0ffps · 하위 1%% %.0ffps · 그리기 %d · 삼각형 %s" % [r[0], r[1], r[2], r[3], CitySimulation._fmt(r[4])])
	out.append("평균 %.0ffps · 하위 1%% %.0ffps · 메모리 %dMB" % [m[0], m[1], int(OS.get_static_memory_usage() / 1048576) + int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)])
	return "\n".join(out)

func close() -> void:
	if _card != null:
		_card.queue_free()
		_card = null

func _show() -> void:
	var hud: SkylinesHUD = main.hud
	close()
	_card = hud._panel(Color(0.045, 0.07, 0.115, 0.98), 16, 14)
	_card.z_index = 52
	hud._root.add_child(hud._reg(_card))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_card.add_child(v)
	var lines := report.split("\n")
	var up := 3 if hud.compact else 0
	v.add_child(hud._label("성능 측정 결과", 18 + up))
	var last := hud._label(lines[lines.size() - 1], 16 + up, Color(0.55, 0.92, 0.65))
	v.add_child(last)
	var body := hud._label("\n".join(lines.slice(1, lines.size() - 1)), 13 + up, Color(0.82, 0.89, 0.97))
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.x = minf(520.0, hud._root.size.x - 60.0)
	v.add_child(body)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	for it in [["결과 복사", func(): DisplayServer.clipboard_set(report); hud.toast("성능 측정 결과를 복사했습니다"), Color(0.08, 0.48, 0.32)], ["닫기", close, SkylinesHUD.BTN_BG]]:
		var b := Button.new()
		b.text = it[0]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 42 if not hud.compact else 50)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hud._style_btn(b, it[2], 9)
		b.pressed.connect(it[1])
		h.add_child(b)
	_card.reset_size()
	_card.position = (hud._root.size - _card.size) * 0.5
