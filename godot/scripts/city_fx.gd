class_name CityFX
extends Node3D

# Shows for the eye: fireworks when something great is finished, smoke and fire of a rocket launch, dust where a building
# lands, flocks of birds, and what the seasons send through the air (petals, leaves, snowflakes, fireflies). Everything
# is made when it is needed and costs nothing while there is nothing to see.

const PUFFS := 420
const PALETTES := [
	[Color(1.0, 0.72, 0.25), Color(1.0, 0.30, 0.12)], [Color(0.35, 0.78, 1.0), Color(0.30, 0.35, 1.0)], [Color(1.0, 0.42, 0.70), Color(0.75, 0.25, 1.0)],
	[Color(0.50, 1.0, 0.55), Color(0.95, 1.0, 0.45)], [Color(1.0, 0.95, 0.80), Color(1.0, 0.70, 0.30)], [Color(1.0, 0.35, 0.30), Color(1.0, 0.85, 0.40)],
]
const LAUNCH_WAIT := 9.0             # seconds between the call and the lift-off: time to fly there
const FLIGHT := 24.0

var sim: CitySimulation
var renderer: CityRenderer
var cam: SkylinesCamera
var audio: GameAudio
var lite := false                    # phones: fewer sparks and flakes
var month_shown := 0                 # photo mode shows another season (0: today)
var hold := false                    # screenshots: the moment stands still
var _rng := RandomNumberGenerator.new()
var _gl := RenderingServer.get_rendering_device() == null    # Compatibility clips bright colours to white
var _burst_mesh: ArrayMesh
var _shells: Array = []              # {n, m, t, life}
var _shows: Array = []               # {pos, left, next, spread, high}
var _flash: OmniLight3D
var _puffs: Array = []               # [pos, vel, age, life, size0, size1, colour, alpha, spin, heat]
var _puff_mm: MultiMeshInstance3D
var _launches: Array = []            # {bid, t, node, flame, at}
var _birds: MultiMeshInstance3D
var _bird_t := 0.0
var _bird_show := 0.0
var _air: CPUParticles3D
var _air_kind := ""

func setup(s: CitySimulation, r: CityRenderer, c: SkylinesCamera, a: GameAudio, phone: bool) -> void:
	sim = s
	renderer = r
	cam = c
	audio = a
	lite = phone
	sim.grand_finished.connect(func(b): celebrate(b["pos"], 16.0, maxf(GrandModels.top_of(b["type"]) * 0.8, 70.0), Vector2(b["w"], b["d"]).length() * 0.6))
	sim.rocket_launched.connect(launch)
	sim.building_razed.connect(func(b): dust(b["pos"], maxf(float(b["w"]), float(b["d"])) * 1.15))
	sim.building_removed.connect(func(bid): _launches = _launches.filter(func(l): return l["bid"] != bid or _drop_launch(l)))
	sim.world_changed.connect(clear)

func clear() -> void:
	_shows.clear()
	for s in _shells:
		(s["n"] as Node).queue_free()
	_shells.clear()
	for l in _launches:
		_drop_launch(l)
	_launches.clear()
	_puffs.clear()

func _drop_launch(l: Dictionary) -> bool:
	if l["node"] != null and is_instance_valid(l["node"]):
		(l["node"] as Node).queue_free()
	return false

func busy() -> bool:
	return not _shows.is_empty() or not _shells.is_empty() or not _launches.is_empty()

# Volume falls with the distance from the camera
func _loud(at: Vector3) -> float:
	return clampf(1.25 - cam.global_position.distance_to(at) / 2600.0, 0.0, 1.0)

# ---------------------------------------------------------------------------------------------------------------
# Fireworks
# ---------------------------------------------------------------------------------------------------------------
func celebrate(at: Vector3, secs: float = 10.0, high: float = 90.0, spread: float = 60.0) -> void:
	if sim.quiet:
		return
	_shows.append({"pos": at, "left": secs, "next": 0.0, "high": high, "spread": maxf(30.0, spread)})
	if _shows.size() > 3:
		_shows.pop_front()

func _mesh() -> ArrayMesh:
	if _burst_mesh != null:
		return _burst_mesh
	var dirs := 70 if lite else 130
	var steps := 3 if lite else 5
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var ix := PackedInt32Array()
	for i in range(dirs):
		# evenly spread over the sphere, a little ragged
		var y := 1.0 - 2.0 * (float(i) + 0.5) / float(dirs)
		var a := 2.39996 * float(i)
		var rr := sqrt(1.0 - y * y)
		var d := Vector3(cos(a) * rr, y, sin(a) * rr) * _rng.randf_range(0.82, 1.05)
		var q := _rng.randf()
		for s in range(steps):
			var o := v.size()
			for c in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				v.append(d)
				uv.append(c)
				uv2.append(Vector2(float(s), q))
			ix.append_array(PackedInt32Array([o, o + 1, o + 2, o, o + 2, o + 3]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = ix
	_burst_mesh = ArrayMesh.new()
	_burst_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _burst_mesh

func shell(at: Vector3, r: float) -> void:
	var pal: Array = PALETTES[_rng.randi_range(0, PALETTES.size() - 1)]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/burst.gdshader")
	var life := _rng.randf_range(2.1, 3.0)
	m.set_shader_parameter("radius", r)
	m.set_shader_parameter("size", r * 0.027)
	m.set_shader_parameter("fall", r * 0.17)
	m.set_shader_parameter("life", life)
	m.set_shader_parameter("col_a", pal[0])
	m.set_shader_parameter("col_b", pal[1])
	m.set_shader_parameter("energy", 1.7 if _gl else 3.6)
	var n := MeshInstance3D.new()
	n.mesh = _mesh()
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb = AABB(Vector3(-r, -r * 2.0, -r) * 1.2, Vector3(r, r * 1.6, r) * 2.4)
	n.position = at
	n.rotation = Vector3(_rng.randf() * TAU, _rng.randf() * TAU, 0)
	add_child(n)
	_shells.append({"n": n, "m": m, "t": 0.0, "life": life, "col": pal[0]})
	if audio != null:
		audio.play_at("firework", _loud(at) * 0.8)

# Seen from above, the sky over the city is outside the picture: burst only as high as it still shows
func _in_view(p: Vector3, low: float) -> Vector3:
	if cam.is_position_behind(p):
		return p
	var top := cam.get_viewport().get_visible_rect().size.y * 0.25
	while p.y > low and cam.unproject_position(p).y < top:
		p.y -= 12.0
	return p

func _update_fireworks(dt: float) -> void:
	for s in _shows:
		s["left"] = float(s["left"]) - dt
		s["next"] = float(s["next"]) - dt
		if float(s["next"]) <= 0.0 and float(s["left"]) > 0.0 and _shells.size() < (5 if lite else 10):
			s["next"] = _rng.randf_range(0.28, 0.75) * (1.5 if lite else 1.0)
			var a := _rng.randf() * TAU
			var sp: float = float(s["spread"]) * _rng.randf_range(0.3, 1.0)
			var hi: float = float(s["high"])
			var from: Vector3 = s["pos"]
			shell(_in_view(from + Vector3(cos(a) * sp, hi + _rng.randf_range(20.0, 70.0), sin(a) * sp), from.y + hi * 0.55), _rng.randf_range(42.0, 84.0) * clampf(hi / 110.0, 0.9, 1.6))
	_shows = _shows.filter(func(s): return float(s["left"]) > 0.0)
	var glow := 0.0
	for s in _shells:
		s["t"] = float(s["t"]) + dt
		(s["m"] as ShaderMaterial).set_shader_parameter("t", s["t"])
		glow = maxf(glow, 1.0 - float(s["t"]) / 0.7)
	var keep: Array = []
	for s in _shells:
		if float(s["t"]) < float(s["life"]):
			keep.append(s)
		else:
			(s["n"] as Node).queue_free()
	_shells = keep
	# the burst lights up the roofs below
	if glow > 0.0 and not lite:
		if _flash == null:
			_flash = OmniLight3D.new()
			_flash.omni_range = 320.0
			_flash.omni_attenuation = 1.2
			_flash.shadow_enabled = false
			add_child(_flash)
		var top: Dictionary = _shells[_shells.size() - 1]
		_flash.position = (top["n"] as Node3D).position
		_flash.light_color = top["col"]
	if _flash != null:
		_flash.light_energy = maxf(0.0, glow) * 5.0
		_flash.visible = glow > 0.0

# ---------------------------------------------------------------------------------------------------------------
# Smoke and dust
# ---------------------------------------------------------------------------------------------------------------
func puff(at: Vector3, vel: Vector3, life: float, s0: float, s1: float, col: Color, alpha: float, heat: float = 0.0) -> void:
	if _puffs.size() >= (PUFFS if not lite else PUFFS / 2):
		_puffs.pop_front()
	_puffs.append([at, vel, 0.0, life, s0, s1, col, alpha, _rng.randf() * TAU, heat])

# A building sets down: a ring of dust
func dust(at: Vector3, w: float) -> void:
	if cam.current_distance() > 900.0:
		return
	var n := 7 if lite else 14
	for i in range(n):
		var a := TAU * (float(i) + _rng.randf()) / float(n)
		var d := Vector3(cos(a), 0, sin(a))
		puff(at + d * w * 0.42 + Vector3(0, 0.8, 0), d * _rng.randf_range(3.0, 7.0) + Vector3(0, _rng.randf_range(0.6, 1.8), 0), _rng.randf_range(0.9, 1.6),
			w * 0.10 + 1.0, w * 0.22 + 2.5, Color(0.80, 0.76, 0.69), 0.55)

func _update_puffs(dt: float) -> void:
	if _puffs.is_empty():
		if _puff_mm != null:
			_puff_mm.visible = false
		return
	if _puff_mm == null:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		mm.mesh = q
		mm.instance_count = PUFFS
		_puff_mm = MultiMeshInstance3D.new()
		_puff_mm.multimesh = mm
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/puff.gdshader")
		m.set_shader_parameter("fire", 1.25 if _gl else 3.2)
		_puff_mm.material_override = m
		_puff_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_puff_mm.custom_aabb = AABB(Vector3(0, -200, 0), Vector3(TerrainField.WORLD_SIZE, 9000, TerrainField.WORLD_SIZE))
		add_child(_puff_mm)
	var keep: Array = []
	for p in _puffs:
		p[2] = float(p[2]) + dt
		if float(p[2]) >= float(p[3]):
			continue
		p[0] = (p[0] as Vector3) + (p[1] as Vector3) * dt
		p[1] = (p[1] as Vector3) * exp(-1.5 * dt)
		keep.append(p)
	_puffs = keep
	# far ones first, so that near smoke covers them
	var eye := cam.global_position
	if _puffs.size() > 1:
		_puffs.sort_custom(func(a, b): return eye.distance_squared_to(a[0]) > eye.distance_squared_to(b[0]))
	var mm := _puff_mm.multimesh
	mm.visible_instance_count = _puffs.size()
	for i in range(_puffs.size()):
		var p: Array = _puffs[i]
		var k: float = float(p[2]) / float(p[3])
		mm.set_instance_transform(i, Transform3D(Basis(), p[0]))
		mm.set_instance_color(i, p[6])
		mm.set_instance_custom_data(i, Color(lerpf(p[4], p[5], 1.0 - pow(1.0 - k, 2.0)), float(p[8]) + k * 0.8, float(p[7]) * minf(1.0, k * 9.0) * pow(1.0 - k, 0.7), float(p[9]) * maxf(0.0, 1.0 - k * 7.0)))
	_puff_mm.visible = true

# ---------------------------------------------------------------------------------------------------------------
# What it cost rises from the place where it was built
# ---------------------------------------------------------------------------------------------------------------
var _texts: Array = []               # [Label, world position, age]
var _text_layer: CanvasLayer

func float_text(at: Vector3, text: String, col: Color) -> void:
	if _text_layer == null:
		_text_layer = CanvasLayer.new()
		_text_layer.layer = 0
		add_child(_text_layer)
	if _texts.size() > 5:
		(_texts.pop_front()[0] as Node).queue_free()
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 19 if not lite else 21)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.08, 0.85))
	l.add_theme_constant_override("outline_size", 7)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text_layer.add_child(l)
	_texts.append([l, at + Vector3(0, 6, 0), 0.0])
	_update_texts(0.0)

func _update_texts(dt: float) -> void:
	var keep: Array = []
	for t in _texts:
		t[2] = float(t[2]) + dt
		var l: Label = t[0]
		var a: float = t[2]
		if a > 1.6:
			l.queue_free()
			continue
		keep.append(t)
		l.visible = not cam.is_position_behind(t[1])
		l.position = cam.unproject_position(t[1]) - Vector2(l.size.x * 0.5, 30.0 + 46.0 * (1.0 - pow(1.0 - a / 1.6, 3.0)))
		l.modulate.a = clampf((1.6 - a) / 0.6, 0.0, 1.0)
	_texts = keep

# ---------------------------------------------------------------------------------------------------------------
# Rocket launch
# ---------------------------------------------------------------------------------------------------------------
func launch(b: Dictionary) -> void:
	if sim.quiet or b.is_empty():
		return
	_launches.append({"bid": int(b["id"]), "t": -LAUNCH_WAIT, "node": null, "flame": null, "yaw": float(b["yaw"]), "pos": b["pos"], "acc": 0.0, "roar": false})

func _pad_of(l: Dictionary) -> Vector3:
	return (l["pos"] as Vector3) + Basis(Vector3.UP, float(l["yaw"])) * (GrandModels.PAD + Vector3(0, 3.4, 0))

func _standing_rocket(bid: int) -> Node3D:
	var root: Node3D = renderer._bnodes.get(bid)
	if root == null or not is_instance_valid(root):
		return null
	return root.find_child("Rocket", true, false) as Node3D

func _update_launches(dt: float) -> void:
	for l in _launches:
		l["t"] = float(l["t"]) + dt
		var t: float = l["t"]
		var pad := _pad_of(l)
		if t < 0.0:
			# vapour while it is being fuelled
			l["acc"] = float(l["acc"]) + dt
			if float(l["acc"]) > 0.22:
				l["acc"] = 0.0
				puff(pad + Vector3(_rng.randf_range(-3, 3), _rng.randf_range(10, 34), _rng.randf_range(-3, 3)), Vector3(_rng.randf_range(2, 6), -2.0, _rng.randf_range(-1, 1)), 1.8, 1.0, 4.0, Color(0.96, 0.98, 1.0), 0.45)
			continue
		if l["node"] == null:
			var r := GrandModels.rocket(renderer.B, lite)
			add_child(r)
			r.global_position = pad
			l["node"] = r
			var cone := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 2.3
			cm.bottom_radius = 0.9
			cm.height = 26.0
			cm.radial_segments = 16
			cm.rings = 6
			cm.cap_top = false
			cm.cap_bottom = false
			cone.mesh = cm
			var fm := ShaderMaterial.new()
			fm.shader = load("res://shaders/flame.gdshader")
			fm.set_shader_parameter("energy", 1.3 if _gl else 3.2)
			cone.material_override = fm
			cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cone.position.y = -13.0
			r.add_child(cone)
			l["flame"] = cone
			if not lite:
				var li := OmniLight3D.new()
				li.light_color = Color(1.0, 0.62, 0.28)
				li.light_energy = 7.0
				li.omni_range = 260.0
				li.position.y = -14.0
				r.add_child(li)
		var stand := _standing_rocket(l["bid"])
		if stand != null:
			stand.visible = false
		if not bool(l["roar"]):
			l["roar"] = true
			if audio != null:
				audio.play_at("launch", _loud(pad))
		var up := maxf(0.0, t - 1.6)
		var h := 1.15 * up * up + 0.10 * up * up * up
		var lean := clampf((up - 7.0) / 14.0, 0.0, 1.0)
		var at := pad + Vector3(lean * lean * 900.0, h, 0)
		var nd: Node3D = l["node"]
		nd.global_position = at
		nd.rotation = Vector3(0, up * 0.05, -lean * 0.75)
		(l["flame"] as Node3D).scale = Vector3(1, 0.85 + 0.3 * _rng.randf(), 1) * (0.5 if t < 1.6 else 1.0)
		if t < 9.0:
			cam.shake = maxf(cam.shake, 0.9 * _loud(at) * (1.0 - t / 9.0))
		l["acc"] = float(l["acc"]) + dt
		var gap := 0.05 if not lite else 0.10
		while float(l["acc"]) > gap:
			l["acc"] = float(l["acc"]) - gap
			if h < 90.0:      # the pad disappears in a rolling cloud
				for _i in range(2):
					var a := _rng.randf() * TAU
					var out := _rng.randf_range(12.0, 105.0)
					puff(pad + Vector3(cos(a) * 6.0, 4.0, sin(a) * 6.0), Vector3(cos(a) * out, _rng.randf_range(6.0, 34.0) * (1.3 - out / 105.0), sin(a) * out), _rng.randf_range(5.0, 8.5), 7.0, _rng.randf_range(22.0, 38.0), Color(0.99, 0.97, 0.94).darkened(_rng.randf() * 0.10), 1.0, 0.5)
			if h < 2600.0:    # the trail that stays in the sky
				puff(at + Vector3(_rng.randf_range(-1, 1), -22.0, _rng.randf_range(-1, 1)), Vector3(_rng.randf_range(-3, 3), -22.0, _rng.randf_range(-3, 3)), _rng.randf_range(5.0, 8.0), 4.0, 17.0 + h * 0.014, Color(1.0, 0.99, 0.97), 1.0, 1.0)
	var keep: Array = []
	for l in _launches:
		if float(l["t"]) < FLIGHT:
			keep.append(l)
			continue
		_drop_launch(l)
		var stand := _standing_rocket(l["bid"])
		if stand != null:
			stand.visible = true      # the next one is rolled out
	_launches = keep

# ---------------------------------------------------------------------------------------------------------------
# Birds and the air of the season
# ---------------------------------------------------------------------------------------------------------------
func _update_birds(dt: float, night: float) -> void:
	var cd := cam.current_distance()
	var want := cd < 1100.0 and night < 0.45 and float(sim.state["rain"]) < 0.3
	if _birds == null:
		if not want:
			return
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for sx in [-1.0, 1.0]:
			# half a gull: arm, hand and half the body
			var root := Vector3(0, 0, 0.20)
			var heel := Vector3(0, 0, -0.14)
			var wrist := Vector3(0.52 * sx, 0, 0.30)
			var inner := Vector3(0.56 * sx, 0, 0.04)
			var tip := Vector3(1.34 * sx, 0, -0.20)
			for tri in [[root, wrist, heel], [wrist, inner, heel], [wrist, tip, inner],
					[Vector3(0, 0, 0.62), Vector3(0.10 * sx, 0, 0.18), Vector3(0, 0, -0.30)], [Vector3(0.10 * sx, 0, 0.18), Vector3(0.05 * sx, 0, -0.42), Vector3(0, 0, -0.30)],
					[Vector3(0, 0, -0.24), Vector3(0.17 * sx, 0, -0.66), Vector3(0, 0, -0.60)]]:
				for p in tri:
					st.set_uv(Vector2(absf(p.x), 0.5 + p.z))
					st.add_vertex(p)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = st.commit()
		mm.instance_count = 16 if lite else 34
		for i in range(mm.instance_count):
			var side := i % 2
			mm.set_instance_transform(i, Transform3D())
			mm.set_instance_custom_data(i, Color(_rng.randf_range(38, 66) + side * 40.0, _rng.randf_range(-9, 9) + side * 16.0, float(side) * 2.4 + _rng.randf_range(0.0, 0.9), (0.15 if side == 0 else -0.12) * _rng.randf_range(0.97, 1.03)))
		_birds = MultiMeshInstance3D.new()
		_birds.multimesh = mm
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/birds.gdshader")
		_birds.material_override = m
		_birds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_birds.custom_aabb = AABB(Vector3(0, -100, 0), Vector3(TerrainField.WORLD_SIZE, 2000, TerrainField.WORLD_SIZE))
		add_child(_birds)
		_bird_t = 0.0
	_bird_show = move_toward(_bird_show, 1.0 if want else 0.0, dt * 0.8)
	_birds.visible = _bird_show > 0.01
	(_birds.material_override as ShaderMaterial).set_shader_parameter("show", _bird_show)
	_bird_t -= dt
	var c := _birds.get_meta("c", Vector3.INF) as Vector3
	if c == Vector3.INF or (_bird_t <= 0.0 and c.distance_to(cam.target) > 520.0):
		if c != Vector3.INF and _bird_show > 0.05:
			_bird_show = maxf(0.0, _bird_show - dt * 2.0)    # fade out, then turn up near the camera again
			return
		_bird_t = 6.0
		c = cam.target + Vector3(_rng.randf_range(-160, 160), 0, _rng.randf_range(-160, 160))
		c.y = maxf(TerrainField.WATER_LEVEL, TerrainField.sample_height(c.x, c.z)) + _rng.randf_range(46, 78)
		_birds.set_meta("c", c)
		(_birds.material_override as ShaderMaterial).set_shader_parameter("centre", c)

# What floats around in the streets at this time of the year
func _kind_now(night: float) -> String:
	var st := sim.state
	if float(st["rain"]) > 0.2:
		return ""
	if float(st["snow"]) > 0.3:
		return "snow"
	var mo := month_shown if month_shown > 0 else sim.month()
	if mo == 4:
		return "petal"
	if mo == 10 or mo == 11:
		return "leaf"
	if mo >= 6 and mo <= 8 and night > 0.7:
		return "firefly"
	return ""

func _update_air(night: float, near_ok: bool) -> void:
	var kind := _kind_now(night) if near_ok and cam.current_distance() < 420.0 else ""
	if kind == "":
		if _air != null:
			_air.emitting = false
		return
	if _air == null:
		_air = CPUParticles3D.new()
		_air.local_coords = false
		_air.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		add_child(_air)
	if kind != _air_kind:
		_air_kind = kind
		var q := QuadMesh.new()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if kind in ["firefly", "snow"] else BaseMaterial3D.SHADING_MODE_PER_PIXEL
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.vertex_color_use_as_albedo = true
		_air.amount = {"snow": 700, "petal": 260, "leaf": 180, "firefly": 90}[kind] / (3 if lite else 1)
		_air.lifetime = {"snow": 7.0, "petal": 8.0, "leaf": 6.0, "firefly": 6.0}[kind]
		_air.gravity = Vector3(0, {"snow": -0.4, "petal": -0.35, "leaf": -0.8, "firefly": 0.0}[kind], 0)
		_air.direction = Vector3(1, -0.3, 0.4)
		_air.spread = 40.0 if kind != "firefly" else 180.0
		_air.initial_velocity_min = {"snow": 1.2, "petal": 1.4, "leaf": 1.6, "firefly": 0.3}[kind]
		_air.initial_velocity_max = {"snow": 3.0, "petal": 3.2, "leaf": 3.8, "firefly": 1.0}[kind]
		_air.angular_velocity_min = -160.0
		_air.angular_velocity_max = 160.0
		var sz: float = {"snow": 0.22, "petal": 0.26, "leaf": 0.42, "firefly": 0.30}[kind]
		q.size = Vector2(sz, sz * (1.0 if kind != "petal" else 0.7))
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		_air.color = {"snow": Color(0.95, 0.97, 1.0), "petal": Color(1.0, 0.74, 0.83), "leaf": Color(0.90, 0.46, 0.14), "firefly": Color(0.80, 1.0, 0.40)}[kind]
		if kind == "firefly":
			m.emission_enabled = true
			m.emission = Color(0.75, 1.0, 0.35)
			m.emission_energy_multiplier = 3.0
		q.material = m
		_air.mesh = q
	var cd := cam.current_distance()
	var f := cam.global_position.lerp(cam.target, 0.72)
	var ground := TerrainField.sample_height(f.x, f.z)
	var half := clampf(cd * 0.42, 26.0, 130.0)
	_air.emission_box_extents = Vector3(half, 12.0 if _air_kind != "firefly" else 3.0, half)
	_air.global_position = Vector3(f.x, ground + (16.0 if _air_kind != "firefly" else 3.5), f.z)
	_air.emitting = true

func update(dt: float, night: float, moving: bool, air: bool) -> void:
	dt = minf(dt, 0.1) if not hold else 0.0
	var d := dt if moving else 0.0       # a photographer can stop a burst in mid-air
	_update_fireworks(d)
	_update_launches(d)
	_update_puffs(d)
	_update_texts(dt)
	_update_birds(dt, night)
	_update_air(night, air)
