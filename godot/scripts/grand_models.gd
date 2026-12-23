class_name GrandModels
extends RefCounted

# 국책 사업 모형: the seven national projects, at any stage of construction. Everything is drawn through a small kit that
# knows how high the site has got: pieces above the cut are left out, pieces above the finished height are still bare
# concrete and steel. BuildingBuilder merges the parts by material as for every other building; wheels and rockets stay
# separate nodes so that they can move.

static var _mats := {}
static var _roofs := {}

static func mat(k: String) -> Material:
	if _mats.has(k):
		return _mats[k]
	var m: Material
	match k:
		"white": m = BuildingBuilder.std_mat(Color(0.82, 0.83, 0.85), 0.42, 0.05)
		"steel": m = BuildingBuilder.std_mat(Color(0.72, 0.76, 0.81), 0.32, 0.55)
		"dark": m = BuildingBuilder.std_mat(Color(0.12, 0.14, 0.18), 0.45, 0.25)
		"raw": m = BuildingBuilder.std_mat(Color(0.56, 0.55, 0.53), 0.92, 0.0)
		"granite": m = BuildingBuilder.std_mat(Color(0.66, 0.64, 0.60), 0.90, 0.0)
		"stone": m = BuildingBuilder.std_mat(Color(0.63, 0.61, 0.57), 0.92, 0.0)
		"red": m = BuildingBuilder.std_mat(Color(0.52, 0.13, 0.10), 0.62, 0.0)
		"teal": m = BuildingBuilder.std_mat(Color(0.13, 0.42, 0.38), 0.60, 0.0)
		"gold": m = BuildingBuilder.std_mat(Color(0.95, 0.72, 0.28), 0.28, 0.75)
		"cream": m = BuildingBuilder.std_mat(Color(0.84, 0.77, 0.63), 0.88, 0.0)
		"orange": m = BuildingBuilder.std_mat(Color(0.93, 0.45, 0.12), 0.45, 0.05)
		"palm": m = BuildingBuilder.std_mat(Color(0.18, 0.46, 0.17), 0.85, 0.0)
		"jungle": m = BuildingBuilder.std_mat(Color(0.12, 0.33, 0.13), 0.90, 0.0)
		"bloom": m = BuildingBuilder.std_mat(Color(0.90, 0.38, 0.55), 0.80, 0.0)
		"water": m = BuildingBuilder.std_mat(Color(0.12, 0.42, 0.52), 0.06, 0.15)
		"glass":
			var g := BuildingBuilder.std_mat(Color(0.62, 0.84, 0.92, 0.26), 0.06, 0.35)
			g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			g.cull_mode = BaseMaterial3D.CULL_DISABLED
			g.emission_enabled = true
			g.emission = Color(0.55, 0.95, 0.70)
			g.emission_energy_multiplier = 0.0
			m = g
		"warm":     # windows and lanterns
			var w := BuildingBuilder.std_mat(Color(0.95, 0.80, 0.52), 0.5, 0.0)
			w.emission_enabled = true
			w.emission = Color(1.0, 0.72, 0.36)
			w.emission_energy_multiplier = 0.1
			m = w
		"plasma":
			var pl := BuildingBuilder.std_mat(Color(1.0, 0.55, 0.95), 0.3, 0.0)
			pl.emission_enabled = true
			pl.emission = Color(1.0, 0.18, 0.80)
			pl.emission_energy_multiplier = 1.6
			m = pl
		"tile":
			var t := BuildingBuilder.std_mat(Color(0.30, 0.32, 0.36), 0.55, 0.10)
			t.albedo_texture = _tile_rows()
			t.cull_mode = BaseMaterial3D.CULL_DISABLED
			t.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			m = t
		"led_wheel": m = _led(Color(0.05, 0.38, 1.0), Color(1.0, 0.08, 0.50), Color(1.0, 0.62, 0.10), 0.8, 0.0, 1.9)
		"led_arena": m = _led(Color(0.30, 0.08, 1.0), Color(0.02, 0.60, 1.0), Color(1.0, 0.16, 0.60), 0.6, 0.0, 1.5)
		"led_tower": m = _led(Color(0.08, 0.50, 1.0), Color(0.50, 0.16, 1.0), Color(1.0, 0.80, 0.50), 0.5, 1.0, 1.9)
		_: m = BuildingBuilder.std_mat(Color.MAGENTA, 1.0, 0.0)
	_mats[k] = m
	return m

static func _led(a: Color, b: Color, c: Color, speed: float, rise: float, energy: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/grand_led.gdshader")
	m.set_shader_parameter("col_a", a)
	m.set_shader_parameter("col_b", b)
	m.set_shader_parameter("col_c", c)
	m.set_shader_parameter("speed", speed)
	m.set_shader_parameter("rise", rise)
	m.set_shader_parameter("energy", energy)
	return m

static func _tile_rows() -> ImageTexture:
	var img := Image.create(16, 16, false, Image.FORMAT_RGB8)
	for x in range(16):
		var round_tile := 0.62 + 0.38 * sin(PI * (float(x) + 0.5) / 16.0)
		for y in range(16):
			var lap := 0.80 if y < 2 else 1.0
			var v := round_tile * lap
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

const FLOOD := [["white", Color(0.55, 0.68, 1.0), 0.16], ["granite", Color(1.0, 0.70, 0.40), 0.10], ["stone", Color(1.0, 0.66, 0.36), 0.12],
	["cream", Color(1.0, 0.66, 0.34), 0.30], ["red", Color(1.0, 0.20, 0.10), 0.16], ["teal", Color(0.20, 0.80, 0.60), 0.14], ["steel", Color(0.45, 0.60, 1.0), 0.08]]

static func set_night(n: float) -> void:
	(mat("glass") as StandardMaterial3D).emission_energy_multiplier = 0.30 * n
	(mat("warm") as StandardMaterial3D).emission_energy_multiplier = lerpf(0.05, 2.6, n)
	(mat("plasma") as StandardMaterial3D).emission_energy_multiplier = lerpf(1.3, 2.4, n)
	for e in FLOOD:      # floodlights: pale structures stand out softly after dark
		var m := mat(e[0]) as StandardMaterial3D
		m.emission_enabled = n > 0.02
		m.emission = e[1]
		m.emission_energy_multiplier = float(e[2]) * n

# ---------------------------------------------------------------------------
class Kit:
	var B: BuildingBuilder
	var root: Node3D
	var cut := INF          # built up to this height
	var done := INF         # finished up to this height
	var lite := false

	func m(mt: Material, y: float) -> Material:
		return mt if y <= done else GrandModels.mat("raw")

	func box(c: Vector3, s: Vector3, mt: Material, yaw: float = 0.0) -> void:
		var y0 := c.y - s.y * 0.5
		if y0 >= cut:
			return
		var y1 := minf(c.y + s.y * 0.5, cut)
		B.spawn_box(root, Vector3(c.x, (y0 + y1) * 0.5, c.z), Vector3(s.x, y1 - y0, s.z), yaw, m(mt, c.y))

	func beam(a: Vector3, b: Vector3, th: float, mt: Material) -> void:
		var lo := a if a.y <= b.y else b
		var hi := b if a.y <= b.y else a
		if lo.y >= cut:
			return
		if hi.y > cut:
			hi = lo.lerp(hi, (cut - lo.y) / maxf(0.01, hi.y - lo.y))
		B.spawn_beam(root, lo, hi, th, m(mt, lo.y))

	func add(mesh: Mesh, pos: Vector3, mt: Material, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE, y_test: float = -INF) -> void:
		var y := pos.y if y_test == -INF else y_test
		if y >= cut:
			return
		var n := B.add_mesh_node(root, "Part", mesh, m(mt, y))
		n.position = pos
		n.rotation = rot
		n.scale = scl

	# foot at `at`
	func cyl(at: Vector3, r_top: float, r_bot: float, h: float, mt: Material, seg: int = 16) -> void:
		if at.y >= cut:
			return
		var hh := minf(h, cut - at.y)
		var c := CylinderMesh.new()
		c.top_radius = lerpf(r_bot, r_top, hh / h)
		c.bottom_radius = r_bot
		c.height = hh
		c.radial_segments = seg if not lite else maxi(6, seg / 2)
		c.rings = 1
		add(c, at + Vector3(0, hh * 0.5, 0), mt, Vector3.ZERO, Vector3.ONE, at.y)

	func ball(at: Vector3, r: float, mt: Material, sy: float = 1.0) -> void:
		var s := SphereMesh.new()
		s.radius = r
		s.height = r * 2.0
		s.radial_segments = 8 if lite else 14
		s.rings = 4 if lite else 7
		add(s, at, mt, Vector3.ZERO, Vector3(1, sy, 1))

	func ring(at: Vector3, r: float, th: float, mt: Material, rot: Vector3 = Vector3.ZERO, seg: int = 40) -> void:
		var t := TorusMesh.new()
		t.inner_radius = r - th * 0.5
		t.outer_radius = r + th * 0.5
		t.rings = seg if not lite else maxi(12, seg / 2)
		t.ring_segments = 6 if not lite else 4
		add(t, at, mt, rot)

# ---------------------------------------------------------------------------
static func top_of(btype: String) -> float:
	return float(CitySimulation.BUILDING_SPECS[btype]["base_h"])

static func build(B: BuildingBuilder, root: Node3D, b: Dictionary, lite: bool) -> void:
	var w: float = b["w"]
	var d: float = b["d"]
	var k := Kit.new()
	k.B = B
	k.root = root
	k.lite = lite
	var p := GrandProjects.progress(b)
	var top := top_of(b["type"])
	if p < 1.0:
		# ground works, then the frame goes up, then the skin follows from the bottom
		k.cut = lerpf(0.4, top + 1.0, clampf((p - 0.24) / 0.44, 0.0, 1.0)) if p > 0.24 else 0.35
		k.done = lerpf(0.4, top + 1.0, clampf((p - 0.60) / 0.38, 0.0, 1.0)) if p > 0.60 else 0.35
	B.spawn_box(root, Vector3(0, -3.0, 0), Vector3(w + 0.8, 6.5, d + 0.8), 0.0, B.mat_concrete)
	match str(b["type"]):
		"gp_wheel": _wheel(k, w, d, p)
		"gp_dome": _domes(k, w, d)
		"gp_palace": _palace(k, w, d)
		"gp_arena": _arena(k, w, d)
		"gp_tower": _tower(k, w, d)
		"gp_fusion": _fusion(k, w, d)
		"gp_space": _space(k, w, d, p)
	if p < 1.0:
		_site(k, w, d, p, top)

# Fence, cranes, spoil heaps and machines around the work
static func _site(k: Kit, w: float, d: float, p: float, top: float) -> void:
	var B := k.B
	var root := k.root
	if p < 0.66:
		B.spawn_box(root, Vector3(0, 0.30, 0), Vector3(w + 0.6, 0.12, d + 0.6), 0.0, B.mat_dirt)
	for s in [-1.0, 1.0]:
		B.spawn_box(root, Vector3(0, 1.3, s * d * 0.5), Vector3(w, 2.2, 0.16), 0.0, B.mat_scaffold)
		B.spawn_box(root, Vector3(s * w * 0.5, 1.3, 0), Vector3(0.16, 2.2, d), 0.0, B.mat_scaffold)
	if p < 0.30:   # the pit
		B.spawn_box(root, Vector3(0, 0.40, 0), Vector3(w * 0.62, 0.10, d * 0.60), 0.0, mat("raw"))
		for i in range(7):
			for j in range(4):
				B.spawn_box(root, Vector3(w * (-0.27 + 0.09 * float(i)), 1.0, d * (-0.24 + 0.16 * float(j))), Vector3(0.8, 1.6, 0.8), 0.0, mat("raw"))
	for e in [[-0.40, 0.36, 5.0], [0.36, 0.40, 3.6], [0.42, -0.30, 4.4]]:
		var heap := B.add_mesh_node(root, "Heap", BuildingBuilder.make_cone(float(e[2]), float(e[2]) * 0.7), B.mat_dirt)
		heap.position = Vector3(w * float(e[0]), 0.3 + float(e[2]) * 0.35, d * float(e[1]))
	for e in [[-0.20, 0.42, 0.4], [0.10, 0.43, -0.3], [-0.42, -0.10, 1.4]]:   # excavators and trucks
		var c := Vector3(w * float(e[0]), 0.3, d * float(e[1]))
		B.spawn_box(root, c + Vector3(0, 1.3, 0), Vector3(3.0, 2.0, 5.4), float(e[2]), B.mat_crane)
		B.spawn_box(root, c + Vector3(0, 2.9, 0.4), Vector3(2.2, 1.6, 2.2), float(e[2]), B.mat_car_glass)
		B.spawn_beam(root, c + Vector3(0, 2.4, 1.6), c + Vector3(2.0, 6.0, 5.4), 0.55, B.mat_crane)
	# tower cranes grow with the building
	var ch := clampf(minf(k.cut, top) + 20.0, 34.0, top + 26.0)
	var spots := [[-0.40, -0.40, 0.7], [0.40, 0.34, 3.6]]
	var foot := 0.3
	if top > 200.0 and k.cut > 60.0:      # on a tall tower the cranes climb with the core
		foot = minf(k.cut, 372.0) - 12.0
		ch = 34.0
		spots = [[-0.08, -0.03, 0.7], [0.08, 0.04, 3.9]]
	for e in spots:
		var m := Vector3(w * float(e[0]), foot, d * float(e[1]))
		B.spawn_box(root, m + Vector3(0, ch * 0.5, 0), Vector3(1.8, ch, 1.8), 0.0, B.mat_crane)
		var dir := Vector3(sin(float(e[2])), 0, cos(float(e[2])))
		var tip := m + Vector3(0, ch, 0)
		B.spawn_beam(root, tip - dir * 12.0, tip + dir * 38.0, 1.2, B.mat_crane)
		B.spawn_box(root, tip + Vector3(0, 2.6, 0), Vector3(2.2, 5.0, 2.2), 0.0, B.mat_crane)
		B.spawn_beam(root, tip + Vector3(0, 5.0, 0), tip + dir * 32.0, 0.25, B.mat_granite_dark)
		B.spawn_box(root, tip - dir * 11.0 - Vector3(0, 1.0, 0), Vector3(3.0, 3.0, 3.0), 0.0, B.mat_concrete)
		B.spawn_beam(root, tip + dir * 24.0, tip + dir * 24.0 - Vector3(0, ch * 0.4, 0), 0.12, B.mat_granite_dark)
		B.spawn_box(root, tip + Vector3(0, 5.6, 0), Vector3(0.8, 0.8, 0.8), 0.0, B.mat_beacon_red)

static func _tree(k: Kit, at: Vector3, s: float, pine: bool = false) -> void:
	if at.y >= k.cut or k.done < 6.0:      # planted last
		return
	k.cyl(at, 0.20 * s, 0.30 * s, 2.2 * s, k.B.mat_trunk, 6)
	if pine:
		for i in range(3):
			var c := BuildingBuilder.make_cone((2.6 - 0.6 * float(i)) * s, 2.6 * s)
			k.add(c, at + Vector3(0, (2.6 + 1.5 * float(i)) * s, 0), mat("jungle"))
	else:
		k.ball(at + Vector3(0, 3.6 * s, 0), 2.2 * s, mat("palm"), 0.9)
		if not k.lite:
			k.ball(at + Vector3(0.9 * s, 4.5 * s, 0.5 * s), 1.4 * s, mat("jungle"), 0.9)

static func _lamp(k: Kit, at: Vector3, h: float = 5.0) -> void:
	if k.done < 6.0:
		return
	k.box(at + Vector3(0, h * 0.5, 0), Vector3(0.16, h, 0.16), k.B.mat_granite_dark)
	k.box(at + Vector3(0, h, 0), Vector3(0.7, 0.35, 0.7), k.B.mat_lamp_glow)

# ---------------------------------------------------------------------------
# 대관람차
# ---------------------------------------------------------------------------
static func _wheel(k: Kit, w: float, d: float, p: float) -> void:
	var B := k.B
	k.box(Vector3(0, 0.30, 0), Vector3(w, 0.16, d), B.mat_paving)
	var hub := 54.0
	var r := 44.0
	# boarding hall: glass under a wing roof
	k.box(Vector3(0, 0.4 + 3.0, 0), Vector3(46, 6.0, 20), B.mat_glass_blue)
	k.box(Vector3(0, 6.9, 0), Vector3(52, 0.8, 25), mat("white"))
	k.box(Vector3(0, 7.5, 0), Vector3(30, 0.5, 9), mat("led_wheel"))
	for sx in [-1.0, 1.0]:
		k.box(Vector3(sx * 27.0, 0.4 + 1.5, 6.0), Vector3(8, 3.0, 6), mat("orange"))
		k.box(Vector3(sx * 27.0, 3.7, 6.0), Vector3(9, 0.4, 7.4), mat("white"))
	# legs: a pair of A-frames
	for sz in [-1.0, 1.0]:
		for sx in [-1.0, 1.0]:
			k.beam(Vector3(sx * 25.0, 0.4, sz * 13.0), Vector3(sx * 1.6, hub, sz * 4.6), 2.2, mat("white"))
			k.beam(Vector3(sx * 13.0, hub * 0.48, sz * 8.6), Vector3(0, hub * 0.48 + 8.0, sz * 7.6), 0.8, mat("white"))
		k.beam(Vector3(-13.4, hub * 0.48, sz * 8.8), Vector3(13.4, hub * 0.48, sz * 8.8), 1.0, mat("white"))
	k.cyl(Vector3(0, hub - 0.1, 0), 0.1, 0.1, 0.1, mat("steel"), 6)
	var axle := CylinderMesh.new()
	axle.top_radius = 2.4
	axle.bottom_radius = 2.4
	axle.height = 12.0
	axle.radial_segments = 16
	k.add(axle, Vector3(0, hub, 0), mat("steel"), Vector3(PI * 0.5, 0, 0))
	for i in range(5):
		_tree(k, Vector3(-w * 0.44 + float(i) * w * 0.22, 0.35, -d * 0.42), 1.0 + 0.12 * float(i % 3))
	for i in range(6):
		_lamp(k, Vector3(-w * 0.45 + float(i) * w * 0.18, 0.35, d * 0.44))
	B._sign_board(k.root, "강변 대관람차", Vector3(0, 8.6, 12.7), 15.0, B.mat_granite_dark, 120) if p >= 1.0 else null
	if k.cut < hub:
		return
	# the wheel itself is one moving piece
	var rotor := Node3D.new()
	rotor.name = "Rotor"
	k.root.add_child(rotor)
	rotor.position = Vector3(0, hub, 0)
	var q := Kit.new()
	q.B = B
	q.root = rotor
	q.lite = k.lite
	var skin := p > 0.72
	var n := 32 if not k.lite else 20
	for sz in [-3.2, 3.2]:
		q.ring(Vector3(0, 0, sz), r, 1.1, mat("led_wheel") if skin else mat("raw"), Vector3(PI * 0.5, 0, 0), 72)
		q.ring(Vector3(0, 0, sz), r * 0.80, 0.6, mat("white"), Vector3(PI * 0.5, 0, 0), 56)
		for i in range(n / 2):
			var a := TAU * float(i) / float(n / 2)
			q.beam(Vector3(cos(a) * 2.2, sin(a) * 2.2, sz * 0.8), Vector3(cos(a) * r, sin(a) * r, sz), 0.30, mat("white"))
	for i in range(n):
		var a := TAU * float(i) / float(n)
		var e := Vector3(cos(a), sin(a), 0)
		q.beam(e * r + Vector3(0, 0, -3.2), e * r + Vector3(0, 0, 3.2), 0.35, mat("white"))
		if skin:
			q.ball(e * (r + 2.4), 1.75, mat("warm") if i % 2 == 0 else mat("white"), 1.0)
			q.box(e * (r + 2.4), Vector3(2.6, 0.9, 3.9), B.mat_car_glass, 0.0)
	B.batch(rotor)
	rotor.set_meta("dyn", true)
	rotor.set_meta("spin", 0.07)
	if p >= 1.0:
		k.root.set_meta("rotor", rotor)

# ---------------------------------------------------------------------------
# 유리 온실 식물원
# ---------------------------------------------------------------------------
static func _domes(k: Kit, w: float, d: float) -> void:
	var B := k.B
	k.box(Vector3(0, 0.30, 0), Vector3(w, 0.16, d), B.mat_lawn)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	# garden paths and a long pool in front
	k.box(Vector3(0, 0.40, d * 0.34), Vector3(w * 0.92, 0.08, 5.0), B.mat_paving)
	k.box(Vector3(0, 0.40, d * 0.42), Vector3(6.0, 0.08, d * 0.16), B.mat_paving)
	k.box(Vector3(-w * 0.27, 0.42, d * 0.42), Vector3(26, 0.10, 7.0), mat("water"))
	k.box(Vector3(w * 0.27, 0.42, d * 0.42), Vector3(26, 0.10, 7.0), mat("water"))
	for dome in [[Vector3(0, 0.3, -5.0), 28.0], [Vector3(-34.0, 0.3, 4.0), 18.0], [Vector3(33.0, 0.3, 2.0), 20.0]]:
		_glass_dome(k, dome[0], dome[1], rng)
	k.box(Vector3(-20.0, 3.0, 2.0), Vector3(10, 5.4, 5.0), mat("glass"))
	k.box(Vector3(19.5, 3.0, 1.0), Vector3(9, 5.4, 5.0), mat("glass"))
	k.box(Vector3(0, 3.2, 24.0), Vector3(16, 5.6, 7.0), B.mat_glass_emerald)
	k.box(Vector3(0, 6.3, 24.4), Vector3(19, 0.6, 9.4), mat("white"))
	for i in range(14 if not k.lite else 7):
		var x := rng.randf_range(-0.47, 0.47) * w
		var z := -d * 0.46 + rng.randf_range(0.0, 5.0) if i % 2 == 0 else d * 0.47 - rng.randf_range(0.0, 3.0)
		_tree(k, Vector3(x, 0.3, z), rng.randf_range(0.9, 1.5), i % 3 == 0)
	for i in range(16 if not k.lite else 8):
		k.box(Vector3(-w * 0.44 + float(i) * w * 0.88 / 15.0, 0.7, d * 0.30), Vector3(3.6, 0.8, 1.6), mat("bloom") if i % 2 == 0 else mat("palm"))
	for i in range(8):
		_lamp(k, Vector3(-w * 0.44 + float(i) * w * 0.126, 0.3, d * 0.375), 4.2)

static func _glass_dome(k: Kit, c: Vector3, r: float, rng: RandomNumberGenerator) -> void:
	var hgt := r * 1.02
	k.cyl(c, r + 0.8, r + 1.2, 1.4, mat("granite"), 32)
	# the frame: ribs and hoops
	var ribs := 16 if not k.lite else 10
	var steps := 7 if not k.lite else 4
	var frame := mat("white")
	for i in range(ribs):
		var a := TAU * float(i) / float(ribs)
		var prev := c + Vector3(cos(a) * r, 1.2, sin(a) * r)
		for j in range(1, steps + 1):
			var e := PI * 0.5 * float(j) / float(steps)
			# every second rib runs diagonally: triangles, as in a geodesic roof
			var aa := a + (TAU / float(ribs)) * 0.5 * float(j % 2)
			var q := c + Vector3(cos(aa) * cos(e) * r, 1.2 + sin(e) * hgt, sin(aa) * cos(e) * r)
			k.beam(prev, q, 0.34, frame)
			if not k.lite and j < steps:
				var ab := aa - TAU / float(ribs)
				k.beam(q, c + Vector3(cos(ab) * cos(e) * r, 1.2 + sin(e) * hgt, sin(ab) * cos(e) * r), 0.24, frame)
			prev = q
	if k.done > c.y + hgt * 0.5:
		var s := SphereMesh.new()
		s.radius = r * 0.992
		s.height = hgt * 0.992
		s.is_hemisphere = true
		s.radial_segments = 32 if not k.lite else 16
		s.rings = 10 if not k.lite else 6
		k.add(s, c + Vector3(0, 1.2, 0), mat("glass"))
	# the jungle inside
	k.cyl(c + Vector3(0, 1.2, 0), r * 0.94, r * 0.94, 0.3, mat("jungle"), 24)
	if k.done < 6.0:
		return
	k.cyl(c + Vector3(r * 0.25, 1.4, r * 0.2), r * 0.24, r * 0.26, 0.3, mat("water"), 16)
	var n := int(r * (1.3 if not k.lite else 0.6))
	for i in range(n):
		var a := rng.randf() * TAU
		var q := sqrt(rng.randf()) * r * 0.78
		var at := c + Vector3(cos(a) * q, 1.4, sin(a) * q)
		var room := sqrt(maxf(1.0, r * r - q * q)) * 0.72
		var s := clampf(room / 7.0, 0.6, 2.4) * rng.randf_range(0.6, 1.0)
		match i % 4:
			0:   # palm
				k.cyl(at, 0.16 * s, 0.26 * s, 5.0 * s, B_trunk(k), 5)
				for j in range(5):
					var b := TAU * float(j) / 5.0 + a
					k.beam(at + Vector3(0, 5.0 * s, 0), at + Vector3(cos(b) * 2.6 * s, 4.3 * s, sin(b) * 2.6 * s), 0.5 * s, mat("palm"))
			3: k.ball(at + Vector3(0, 0.9 * s, 0), 1.3 * s, mat("bloom"), 0.7)
			_: _tree(k, at, s * 0.95, false)
	k.box(c + Vector3(0, 3.0, 0), Vector3(1.0, 0.5, 1.0), k.B.mat_lamp_glow)

static func B_trunk(k: Kit) -> Material:
	return k.B.mat_trunk

# ---------------------------------------------------------------------------
# 왕궁
# ---------------------------------------------------------------------------
# Curved hip roof: hollow slopes, corners that lift
static func curved_roof(ln: float, dp: float, rise: float, ridge: float, lift: float) -> ArrayMesh:
	var key := "%.1f|%.1f|%.1f|%.1f|%.1f" % [ln, dp, rise, ridge, lift]
	if _roofs.has(key):
		return _roofs[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nu := 14
	var nv := 7
	for side in range(4):
		var grid: Array = []
		for iu in range(nu + 1):
			var u := float(iu) / float(nu) * 2.0 - 1.0
			var col: Array = []
			for iv in range(nv + 1):
				var v := float(iv) / float(nv)
				var up := lift * pow(absf(u), 3.0) * pow(1.0 - v, 2.0)
				var e: Vector3
				var t: Vector3
				if side < 2:
					var s := 1.0 if side == 0 else -1.0
					e = Vector3(u * ln * 0.5 * s, 0, dp * 0.5 * s)
					t = Vector3(u * ridge * 0.5 * s, rise, 0)
				else:
					var s := 1.0 if side == 2 else -1.0
					e = Vector3(ln * 0.5 * s, 0, -u * dp * 0.5 * s)
					t = Vector3(ridge * 0.5 * s, rise, 0)
				var p := e.lerp(t, v)
				p.y = rise * pow(v, 1.45) + up
				var along: float = (u * 0.5 + 0.5) * (ln if side < 2 else dp)
				col.append([p, Vector2(along / 0.62, v * 9.0)])
			grid.append(col)
		for iu in range(nu):
			for iv in range(nv):
				var a: Array = grid[iu][iv]
				var b: Array = grid[iu + 1][iv]
				var c: Array = grid[iu + 1][iv + 1]
				var dd: Array = grid[iu][iv + 1]
				for tri in [[a, c, b], [a, dd, c]]:
					for x in tri:
						st.set_smooth_group(side)
						st.set_uv(x[1])
						st.add_vertex(x[0])
	st.generate_normals()
	var am := st.commit()
	_roofs[key] = am
	return am

static func _roof(k: Kit, c: Vector3, ln: float, dp: float, rise: float, ridge_share: float = 0.55) -> void:
	if c.y >= k.cut:
		return
	var ridge := ln * ridge_share
	k.box(c + Vector3(0, -0.35, 0), Vector3(ln * 0.90, 0.9, dp * 0.86), mat("teal"))      # painted eaves
	k.box(c + Vector3(0, -0.95, 0), Vector3(ln * 0.84, 0.5, dp * 0.78), mat("red"))
	k.add(curved_roof(ln, dp, rise, ridge, rise * 0.22), c, mat("tile"))
	k.box(c + Vector3(0, rise + 0.25, 0), Vector3(ridge + 0.6, 0.9, 0.8), mat("dark"))      # ridge with its white plaster line
	k.box(c + Vector3(0, rise + 0.72, 0), Vector3(ridge + 0.4, 0.14, 0.95), mat("cream"))
	for s in [-1.0, 1.0]:
		k.box(c + Vector3(s * (ridge * 0.5 + 0.2), rise + 1.0, 0), Vector3(0.9, 1.6, 0.9), mat("dark"))
		if not k.lite:
			for z in [-1.0, 1.0]:
				k.beam(c + Vector3(s * ridge * 0.5, rise + 0.1, 0), c + Vector3(s * ln * 0.47, rise * 0.30, z * dp * 0.47), 0.42, mat("dark"))

# A hall: stone plinth, red columns, painted walls, one or two tiers of roof
static func _hall(k: Kit, c: Vector3, ln: float, dp: float, h: float, rise: float, tiers: int = 1, yaw90: bool = false) -> void:
	var old := k.root
	var g := Node3D.new()
	k.root.add_child(g)
	g.position = Vector3(c.x, 0, c.z)
	if yaw90:
		g.rotation.y = PI * 0.5
	k.root = g
	var y := c.y
	k.box(Vector3(0, y + 0.5, 0), Vector3(ln + 3.0, 1.0, dp + 3.0), mat("granite"))
	y += 1.0
	k.box(Vector3(0, y + h * 0.5, 0), Vector3(ln - 1.2, h, dp - 1.2), mat("cream"))
	var nx := maxi(3, int(ln / 4.2))
	for i in range(nx + 1):
		var x := -ln * 0.5 + ln * float(i) / float(nx)
		for s in [-1.0, 1.0]:
			k.cyl(Vector3(x, y, s * dp * 0.5), 0.42, 0.46, h, mat("red"), 8)
			if i < nx:   # lattice doors, lit from inside at night
				k.box(Vector3(x + ln * 0.5 / float(nx), y + h * 0.40, s * (dp * 0.5 - 0.55)), Vector3(ln / float(nx) * 0.72, h * 0.70, 0.16), mat("warm"))
	y += h
	if tiers == 1:
		_roof(k, Vector3(0, y + 0.9, 0), ln * 1.26, dp * 1.42, rise)
	else:
		_roof(k, Vector3(0, y + 0.9, 0), ln * 1.26, dp * 1.42, rise * 0.62, 0.70)
		var y2 := y + 0.9 + rise * 0.42
		k.box(Vector3(0, y2 + h * 0.34, 0), Vector3(ln * 0.70, h * 0.68, dp * 0.66), mat("cream"))
		k.box(Vector3(0, y2 + h * 0.36, 0), Vector3(ln * 0.71, h * 0.30, dp * 0.67), mat("warm"))
		for i in range(6):
			for s in [-1.0, 1.0]:
				k.box(Vector3(ln * 0.70 * (float(i) / 5.0 - 0.5), y2 + h * 0.34, s * dp * 0.335), Vector3(0.6, h * 0.68, 0.6), mat("red"))
		_roof(k, Vector3(0, y2 + h * 0.68 + 0.8, 0), ln * 1.0, dp * 1.16, rise)
	k.root = old

static func _palace(k: Kit, w: float, d: float) -> void:
	var B := k.B
	k.box(Vector3(0, 0.30, 0), Vector3(w, 0.16, d), B.mat_lawn)
	var cz := 8.0
	k.box(Vector3(0, 0.42, cz), Vector3(66, 0.12, 62), mat("granite"))                      # courtyard
	k.box(Vector3(0, 0.55, cz + 14.0), Vector3(5.0, 0.18, 34.0), mat("stone"))              # the king's road
	for i in range(6 if not k.lite else 3):
		for s in [-1.0, 1.0]:
			k.box(Vector3(s * 5.5, 1.1, cz + 4.0 + float(i) * 4.4), Vector3(0.7, 1.4, 0.5), mat("stone"))
	# two terraces with balustrades, steps in front
	for t in [[46.0, 34.0, 1.5], [39.0, 27.0, 3.0]]:
		k.box(Vector3(0, float(t[2]) - 0.75 + 0.3, -9.0), Vector3(t[0], 1.6, t[1]), mat("granite"))
		var n := 14 if not k.lite else 7
		for i in range(n + 1):
			for s in [-1.0, 1.0]:
				k.box(Vector3(float(t[0]) * (float(i) / float(n) - 0.5), float(t[2]) + 0.9, -9.0 + s * float(t[1]) * 0.49), Vector3(0.34, 1.1, 0.34), mat("cream"))
		for s in [-1.0, 1.0]:
			k.box(Vector3(0, float(t[2]) + 1.25, -9.0 + s * float(t[1]) * 0.49), Vector3(t[0], 0.16, 0.2), mat("cream"))
			k.box(Vector3(s * float(t[0]) * 0.495, float(t[2]) + 1.25, -9.0), Vector3(0.2, 0.16, t[1]), mat("cream"))
	for i in range(5):
		k.box(Vector3(0, 0.6 + 0.55 * float(i), 11.4 - float(i) * 1.1), Vector3(9.0, 0.6, 1.6), mat("stone"))
	_hall(k, Vector3(0, 3.2, -9.0), 30.0, 19.0, 5.6, 7.4, 2)
	# corridors round the court
	for s in [-1.0, 1.0]:
		_corridor(k, Vector3(s * 35.0, 0.3, cz), 64.0, true)
		_corridor(k, Vector3(s * 23.0, 0.3, cz + 31.0), 25.0, false)
	_corridor(k, Vector3(0, 0.3, cz - 32.0), 70.0, false)
	_hall(k, Vector3(0, 0.3, cz + 31.0), 15.0, 9.0, 4.6, 4.6)                                  # inner gate
	# main gate: a stone base with three arches under a two-tiered pavilion
	var gz := d * 0.5 - 6.0
	k.box(Vector3(0, 3.6, gz), Vector3(28, 6.6, 9.0), mat("stone"))
	k.box(Vector3(0, 7.1, gz), Vector3(29, 0.6, 10.0), mat("granite"))
	for x in [-8.0, 0.0, 8.0]:
		var ah := 5.0 if x == 0.0 else 4.2
		k.box(Vector3(x, 0.4 + ah * 0.5, gz), Vector3(3.6, ah, 9.3), mat("dark"))
	_hall(k, Vector3(0, 7.2, gz), 20.0, 6.4, 3.4, 4.6, 2)
	# walls with a tiled coping
	for s in [-1.0, 1.0]:
		var ln := (w - 32.0) * 0.5
		k.box(Vector3(s * (14.0 + ln * 0.5), 2.0, gz), Vector3(ln, 3.4, 1.0), mat("stone"))
		k.box(Vector3(s * (14.0 + ln * 0.5), 3.9, gz), Vector3(ln, 0.5, 1.8), mat("dark"))
		k.box(Vector3(s * (w * 0.5 - 1.2), 2.0, -1.0), Vector3(1.0, 3.4, d - 10.0), mat("stone"))
		k.box(Vector3(s * (w * 0.5 - 1.2), 3.9, -1.0), Vector3(1.8, 0.5, d - 10.0), mat("dark"))
	k.box(Vector3(0, 2.0, -d * 0.5 + 1.2), Vector3(w - 2.0, 3.4, 1.0), mat("stone"))
	k.box(Vector3(0, 3.9, -d * 0.5 + 1.2), Vector3(w - 2.0, 0.5, 1.8), mat("dark"))
	# living quarters behind, the banquet pavilion on its pond
	_hall(k, Vector3(-14.0, 0.3, -36.0), 18.0, 8.0, 3.6, 4.2)
	_hall(k, Vector3(14.0, 0.3, -36.0), 18.0, 8.0, 3.6, 4.2)
	k.box(Vector3(-47.0, 0.42, -4.0), Vector3(17.0, 0.12, 34.0), mat("water"))
	for sx in [-1.0, 1.0]:
		for i in range(4):
			k.box(Vector3(-47.0 + sx * 3.8, 1.6, -11.0 + float(i) * 3.6), Vector3(0.7, 2.6, 0.7), mat("granite"))
	_hall(k, Vector3(-47.0, 2.4, -5.6), 14.0, 9.0, 3.6, 5.0, 1, true)
	_hall(k, Vector3(47.0, 0.3, -16.0), 14.0, 8.0, 3.4, 4.0, 1, true)
	for e in [[46, 14, 1.4], [51, 24, 1.1], [44, 30, 1.3], [-46, 24, 1.2], [-51, 33, 1.4], [-30, -42, 1.5], [30, -43, 1.3], [0, -43, 1.2], [50, -36, 1.5], [-50, -36, 1.6]]:
		_tree(k, Vector3(e[0], 0.35, e[1]), e[2], true)
	for i in range(5):
		for s in [-1.0, 1.0]:
			_lamp(k, Vector3(s * 9.0, 0.45, cz + 2.0 + float(i) * 6.0), 2.4)

static func _corridor(k: Kit, c: Vector3, ln: float, along_z: bool) -> void:
	var s := Vector3(4.4, 1, ln) if along_z else Vector3(ln, 1, 4.4)
	k.box(c + Vector3(0, 0.4, 0), Vector3(s.x + 1.0, 0.8, s.z + 1.0), mat("granite"))
	k.box(c + Vector3(0, 2.4, 0), Vector3(s.x * 0.5 if along_z else s.x, 3.2, s.z if along_z else s.z * 0.5), mat("cream"))
	var n := int(ln / (3.6 if not k.lite else 7.0))
	for i in range(n + 1):
		var t := ln * (float(i) / float(n) - 0.5)
		for q in [-1.9, 1.9]:
			k.box(c + (Vector3(q, 2.4, t) if along_z else Vector3(t, 2.4, q)), Vector3(0.42, 3.2, 0.42), mat("red"))
	k.box(c + Vector3(0, 4.2, 0), Vector3(s.x + 0.4, 0.5, s.z + 0.2), mat("teal"))
	if c.y + 4.4 >= k.cut:
		return
	k.add(curved_roof(ln + 1.6, 7.4, 2.3, ln + 0.6, 0.0), c + Vector3(0, 4.4, 0), mat("tile"), Vector3(0, PI * 0.5 if along_z else 0.0, 0))
	k.box(c + Vector3(0, 6.8, 0), Vector3(0.6 if along_z else ln + 0.8, 0.5, ln + 0.8 if along_z else 0.6), mat("dark"))

# ---------------------------------------------------------------------------
# 돔 아레나
# ---------------------------------------------------------------------------
static func _arena(k: Kit, w: float, d: float) -> void:
	var B := k.B
	k.box(Vector3(0, 0.30, 0), Vector3(w, 0.16, d), B.mat_paving)
	var r := 44.0
	k.cyl(Vector3(0, 0.3, 0), r + 5.0, r + 6.5, 2.4, mat("granite"), 48)
	if k.cut > 6.0:
		k.add(Architecture.oval(r * 2.0, r * 2.0, 0.0, 11.0, 48 if not k.lite else 28), Vector3(0, 2.6, 0), B.mat_glass_dark)
	for i in range(24 if not k.lite else 12):   # leaning fins
		var a := TAU * (float(i) + 0.5) / float(24 if not k.lite else 12)
		var e := Vector3(sin(a), 0, cos(a))
		k.beam(e * (r + 3.4) + Vector3(0, 2.6, 0), e * (r + 5.0) + Vector3(0, 14.4, 0), 1.0, mat("white"))
	k.cyl(Vector3(0, 13.6, 0), r + 6.4, r + 5.0, 5.4, mat("led_arena"), 64)      # the light band
	k.cyl(Vector3(0, 19.0, 0), r + 4.6, r + 6.4, 1.0, mat("white"), 64)
	# shell: rows of panels between ribs
	if k.cut > 24.0:
		var hh := clampf((k.cut - 20.0) / 21.0, 0.0, 1.0)
		var s := SphereMesh.new()
		s.radius = r + 3.6
		s.height = 21.0
		s.is_hemisphere = true
		s.radial_segments = 56 if not k.lite else 28
		s.rings = 10 if not k.lite else 6
		if hh >= 0.6:
			k.add(s, Vector3(0, 19.6, 0), mat("white"))
		var ribs := 20 if not k.lite else 10
		for i in range(ribs):
			var a := TAU * float(i) / float(ribs)
			var prev := Vector3(sin(a) * (r + 3.8), 19.8, cos(a) * (r + 3.8))
			for j in range(1, 7):
				var e := PI * 0.5 * float(j) / 6.5
				var q := Vector3(sin(a) * cos(e) * (r + 3.9), 19.8 + sin(e) * 21.2, cos(a) * cos(e) * (r + 3.9))
				k.beam(prev, q, 0.7, mat("steel"))
				prev = q
		k.ring(Vector3(0, 39.6, 0), 9.0, 1.6, mat("led_arena"), Vector3.ZERO, 32)
		k.cyl(Vector3(0, 39.4, 0), 8.2, 8.2, 0.9, B.mat_glass_blue, 28)
	# entrance: canopy, steps, screens
	k.box(Vector3(0, 9.2, r + 7.0), Vector3(34, 1.2, 12), mat("white"))
	for sx in [-1.0, 1.0]:
		k.box(Vector3(sx * 15.0, 4.8, r + 11.0), Vector3(1.0, 8.6, 1.0), mat("steel"))
		k.box(Vector3(sx * 34.0, 7.5, r + 5.6), Vector3(13, 8.0, 0.8), mat("led_arena"), -sx * 0.62)
	for i in range(4):
		k.box(Vector3(0, 0.5 + 0.5 * float(i), r + 9.5 - float(i) * 1.4), Vector3(38 - i * 2, 0.5, 2.0), mat("granite"))
	if k.done > 12.0:
		B._sign_board(k.root, "한빛 돔 아레나", Vector3(0, 11.2, r + 13.0), 17.0, B.mat_granite_dark, 130)
	for e in [[-1, -1], [1, -1], [-1, 1], [1, 1]]:
		for j in range(3):
			_tree(k, Vector3(float(e[0]) * (w * 0.46 - float(j) * 5.0), 0.35, float(e[1]) * (d * 0.47 - float(2 - j) * 3.4)), 1.2)
		_lamp(k, Vector3(float(e[0]) * w * 0.38, 0.35, float(e[1]) * d * 0.40), 8.0)

# ---------------------------------------------------------------------------
# 하늘기둥 타워
# ---------------------------------------------------------------------------
# Half width of the shaft at height share t
static func _tower_half(t: float) -> float:
	return lerpf(18.5, 8.0, pow(t, 0.85)) + 1.6 * sin(t * PI)

static func _tower_ring(t: float) -> PackedVector2Array:
	var hw := _tower_half(t)
	var c := hw * 0.42
	var base := Architecture.chamfered(hw * 2.0, hw * 2.0, c)
	var a := t * PI * 0.62
	var out := PackedVector2Array()
	for v in base:
		out.append(v.rotated(a))
	return out

static func _tower(k: Kit, w: float, d: float) -> void:
	var B := k.B
	k.box(Vector3(0, 0.30, 0), Vector3(w, 0.16, d), B.mat_paving)
	# podium: three glazed storeys with a planted roof
	k.add(Architecture.prism(Architecture.chamfered(58, 58, 10), 0.0, 13.0, "gp_podium"), Vector3(0, 0.3, 0), B.mat_glass_blue, Vector3.ZERO, Vector3.ONE, 2.0)
	if k.cut > 13.0:
		k.box(Vector3(0, 13.7, 0), Vector3(54, 0.8, 54), mat("palm"))
		for i in range(12 if not k.lite else 6):
			var a := TAU * float(i) / float(12 if not k.lite else 6)
			_tree(k, Vector3(cos(a) * 24.0, 14.0, sin(a) * 24.0), 0.8)
	k.box(Vector3(0, 8.0, 30.5), Vector3(20, 0.8, 8), mat("white"))
	var y0 := 13.6
	var y1 := 372.0
	var n := 48 if not k.lite else 24
	var made := mini(n, int(ceil(float(n) * clampf((minf(k.cut, y1) - y0) / (y1 - y0), 0.0, 1.0))))
	var skin := mini(made, int(ceil(float(n) * clampf((minf(k.done, y1) - y0) / (y1 - y0), 0.0, 1.0))))
	for part in [[0, skin, true], [skin, made, false]]:
		var i0: int = part[0]
		var i1: int = part[1]
		if i1 <= i0:
			continue
		var key := "gp_tower|%d|%d|%d|%s" % [n, i0, i1, part[2]]
		k.add(_loft(key, i0, i1, n, y0, y1), Vector3.ZERO, B.mat_glass_dark if part[2] else mat("raw"), Vector3.ZERO, Vector3.ONE, 0.0)
		if not bool(part[2]):
			for i in range(i0, i1, 2):
				var hw := _tower_half(float(i) / float(n))
				B.spawn_box(k.root, Vector3(0, lerpf(y0, y1, float(i) / float(n)), 0), Vector3(hw * 2.05, 0.7, hw * 2.05), float(i) / float(n) * PI * -0.62, mat("raw"))
	# light lines that climb the twisting corners
	for c in range(4):
		var prev := Vector3.ZERO
		for i in range(0, skin + 1, 2):
			var t := float(i) / float(n)
			var rg := _tower_ring(t)
			var v := (rg[c * 2 + 1] + rg[(c * 2 + 2) % 8]) * 0.5 * 1.02
			var q := Vector3(v.x, lerpf(y0, y1, t), v.y)
			if i > 0:
				B.spawn_beam(k.root, prev, q, 1.1, mat("led_tower"))
			prev = q
	if k.cut < 372.0:
		return
	# lookout and crown
	k.cyl(Vector3(0, 340.0, 0), 13.5, 11.0, 5.0, mat("white"), 32)
	k.cyl(Vector3(0, 345.0, 0), 14.2, 14.2, 5.0, B.mat_sky_lobby, 32)
	k.cyl(Vector3(0, 350.0, 0), 10.0, 14.6, 4.0, mat("white"), 32)
	k.cyl(Vector3(0, 372.0, 0), 6.6, 8.6, 14.0, mat("led_tower"), 16)
	k.cyl(Vector3(0, 386.0, 0), 0.4, 2.4, 34.0, mat("steel"), 10)
	k.box(Vector3(0, 420.4, 0), Vector3(1.2, 1.2, 1.2), B.mat_beacon_red)

# Twisting, tapering glass shaft (facade coordinates run on, so the floors line up)
static func _loft(key: String, i0: int, i1: int, n: int, y0: float, y1: float) -> ArrayMesh:
	if _roofs.has(key):
		return _roofs[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hgt := y1 - y0
	for i in range(i0, i1):
		var ta := float(i) / float(n)
		var tb := float(i + 1) / float(n)
		var a := _tower_ring(ta)
		var b := _tower_ring(tb)
		var ya := lerpf(y0, y1, ta)
		var yb := lerpf(y0, y1, tb)
		for j in range(a.size()):
			var j2 := (j + 1) % a.size()
			var p0 := Vector3(a[j].x, ya, a[j].y)
			var p1 := Vector3(a[j2].x, ya, a[j2].y)
			var p2 := Vector3(b[j2].x, yb, b[j2].y)
			var p3 := Vector3(b[j].x, yb, b[j].y)
			var nm := (p1 - p0).cross(p3 - p0).normalized()
			var wd := a[j].distance_to(a[j2])
			var dim := Vector2(wd, -hgt)
			var va := (ya - y0) / hgt
			var vb := (yb - y0) / hgt
			for v in [[p0, Vector2(0, va)], [p2, Vector2(1, vb)], [p1, Vector2(1, va)], [p0, Vector2(0, va)], [p3, Vector2(0, vb)], [p2, Vector2(1, vb)]]:
				st.set_normal(nm)
				st.set_uv(v[1])
				st.set_uv2(dim)
				st.add_vertex(v[0])
	var am := st.commit()
	am.set_meta("facade", true)
	_roofs[key] = am
	return am

# ---------------------------------------------------------------------------
# 핵융합 발전소
# ---------------------------------------------------------------------------
static func _fusion(k: Kit, w: float, d: float) -> void:
	var B := k.B
	k.box(Vector3(0, 0.30, 0), Vector3(w, 0.16, d), B.mat_asphalt_lot)
	var c := Vector3(-18.0, 0.3, -6.0)
	# reactor hall: a glass drum around the glowing ring
	k.cyl(c, 33.0, 34.0, 3.0, mat("granite"), 48)
	k.cyl(c + Vector3(0, 3.0, 0), 9.0, 11.0, 24.0, mat("steel"), 24)
	if k.done > 16.0:
		k.ring(c + Vector3(0, 15.0, 0), 19.0, 10.0, mat("plasma"), Vector3.ZERO, 48)
	for i in range(16 if not k.lite else 8):    # field coils
		var a := TAU * float(i) / float(16 if not k.lite else 8)
		k.ring(c + Vector3(cos(a) * 19.0, 15.0, sin(a) * 19.0), 7.6, 1.8, mat("steel"), Vector3(PI * 0.5, 0, 0) + Vector3(0, -a + PI * 0.5 * 0.0, 0), 18)
	if k.done > 26.0:
		k.cyl(c + Vector3(0, 3.0, 0), 31.0, 31.0, 25.0, mat("glass"), 48)
	for i in range(12):
		var a := TAU * float(i) / 12.0
		k.beam(c + Vector3(cos(a) * 31.6, 3.0, sin(a) * 31.6), c + Vector3(cos(a) * 31.6, 28.4, sin(a) * 31.6), 1.3, mat("white"))
	k.ring(c + Vector3(0, 28.6, 0), 31.6, 3.0, mat("white"), Vector3.ZERO, 56)
	k.cyl(c + Vector3(0, 28.4, 0), 14.0, 31.0, 8.0, mat("white"), 48)
	k.cyl(c + Vector3(0, 36.4, 0), 12.0, 14.0, 4.0, mat("led_tower"), 32)
	k.cyl(c + Vector3(0, 40.4, 0), 1.0, 11.0, 8.0, mat("steel"), 32)
	# turbine hall with a vaulted roof
	k.box(Vector3(38.0, 9.3, -18.0), Vector3(44, 18, 34), B.mat_glass_emerald)
	for i in range(5):
		k.beam(Vector3(17.0 + float(i) * 10.5, 18.3, -35.0), Vector3(17.0 + float(i) * 10.5, 25.0, -18.0), 1.0, mat("white"))
		k.beam(Vector3(17.0 + float(i) * 10.5, 25.0, -18.0), Vector3(17.0 + float(i) * 10.5, 18.3, -1.0), 1.0, mat("white"))
	k.box(Vector3(38.0, 21.6, -26.5), Vector3(46, 0.6, 18.4), mat("white"))
	k.box(Vector3(38.0, 21.6, -9.5), Vector3(46, 0.6, 18.4), mat("white"))
	# coolers, pipes, transformers, office
	for i in range(6):
		var x := 18.0 + float(i) * 8.0
		k.box(Vector3(x, 3.4, 12.0), Vector3(6.4, 6.2, 9.0), mat("steel"))
		k.cyl(Vector3(x, 6.5, 12.0), 2.6, 2.6, 1.0, mat("dark"), 14)
	for i in range(3):
		k.beam(c + Vector3(30.0, 5.0 + float(i) * 2.4, 6.0), Vector3(18.0, 5.0 + float(i) * 2.4, -6.0 + float(i) * 2.0), 1.1, mat("orange"))
	for i in range(5):
		var x := 16.0 + float(i) * 9.0
		k.box(Vector3(x, 2.4, 27.0), Vector3(5.0, 4.0, 4.0), B.mat_granite_dark)
		for q in [-1.4, 0.0, 1.4]:
			k.box(Vector3(x + q, 5.4, 27.0), Vector3(0.35, 2.4, 0.35), mat("cream"))
	for sx in [16.0, 34.0, 52.0]:
		k.box(Vector3(sx, 7.5, 34.0), Vector3(0.7, 14.5, 0.7), mat("steel"))
	k.beam(Vector3(16.0, 14.4, 34.0), Vector3(52.0, 14.4, 34.0), 0.7, mat("steel"))
	k.add(Architecture.oval(30, 15, 0.0, 16.0, 28), Vector3(-34.0, 0.3, 37.0), B.mat_glass_blue, Vector3.ZERO, Vector3.ONE, 4.0)
	k.box(Vector3(-34.0, 17.0, 37.0), Vector3(16, 1.0, 8), mat("palm"))
	for i in range(8):
		_tree(k, Vector3(-60.0 + float(i) * 7.0, 0.35, 45.5), 1.1)
	for i in range(6):
		_lamp(k, Vector3(-55.0 + float(i) * 22.0, 0.35, 41.0), 7.0)

# ---------------------------------------------------------------------------
# 우주센터
# ---------------------------------------------------------------------------
const PAD := Vector3(42.0, 0.3, -18.0)     # where the rocket stands

static func _space(k: Kit, w: float, d: float, p: float) -> void:
	var B := k.B
	k.box(Vector3(0, 0.30, 0), Vector3(w, 0.16, d), B.mat_lawn)
	# assembly hall
	k.box(Vector3(-46.0, 30.3, -26.0), Vector3(42, 60, 44), mat("white"))
	k.box(Vector3(-46.0, 61.4, -26.0), Vector3(43, 2.4, 45), mat("steel"))
	k.box(Vector3(-46.0, 26.0, -3.6), Vector3(16, 51, 0.8), mat("dark"))
	for i in range(9 if not k.lite else 4):
		k.box(Vector3(-46.0, 3.0 + float(i) * (5.6 if not k.lite else 12.6), -3.1), Vector3(15.6, 0.3, 0.4), mat("steel"))
	k.box(Vector3(-31.0, 44.0, -3.5), Vector3(9.0, 13.0, 0.6), B.mat_blue_accent)
	k.box(Vector3(-61.0, 44.0, -3.5), Vector3(9.0, 13.0, 0.6), mat("orange"))
	k.box(Vector3(-46.0, 6.3, -52.0), Vector3(36, 12, 7), mat("steel"))
	# crawler way from the hall to the pad
	k.box(Vector3(-46.0, 0.44, 8.0), Vector3(16, 0.12, 24), B.mat_paving)
	k.box(Vector3(-2.0, 0.44, 13.0), Vector3(104, 0.12, 14), B.mat_paving)
	k.box(Vector3(PAD.x, 0.44, 0.0), Vector3(16, 0.12, 30), B.mat_paving)
	# pad, flame trench, service tower
	k.cyl(PAD, 21.0, 24.0, 3.0, B.mat_concrete, 32)
	k.box(PAD + Vector3(0, 3.1, 0), Vector3(9.0, 0.4, 30.0), mat("dark"))
	var tw := PAD + Vector3(-12.5, 3.0, 0)
	for sx in [-3.0, 3.0]:
		for sz in [-3.0, 3.0]:
			k.box(tw + Vector3(sx, 34.0, sz), Vector3(0.9, 68.0, 0.9), mat("orange"))
	for i in range(11 if not k.lite else 6):
		var y := 3.0 + float(i) * (6.4 if not k.lite else 12.8)
		k.box(tw + Vector3(0, y, 0), Vector3(7.0, 0.5, 7.0), mat("steel"))
		if not k.lite:
			k.beam(tw + Vector3(-3.0, y, 3.0), tw + Vector3(3.0, y + 6.0, 3.0), 0.35, mat("orange"))
			k.beam(tw + Vector3(3.0, y, -3.0), tw + Vector3(-3.0, y + 6.0, -3.0), 0.35, mat("orange"))
	for y in [22.0, 40.0, 54.0]:
		k.box(tw + Vector3(6.2, y, 0), Vector3(6.4, 1.4, 1.8), mat("steel"))
	k.box(tw + Vector3(0, 70.0, 0), Vector3(1.0, 6.0, 1.0), B.mat_beacon_red)
	for e in [[-20.0, -20.0], [20.0, -20.0], [20.0, 20.0]]:   # lightning masts
		k.beam(PAD + Vector3(e[0], 0, e[1]), PAD + Vector3(float(e[0]) * 0.96, 74.0, float(e[1]) * 0.96), 0.7, mat("white"))
	# tanks
	for i in range(3):
		k.ball(Vector3(14.0 + float(i) * 0.0, 6.0, -44.0 + float(i) * 13.0), 5.2, mat("white"))
		k.cyl(Vector3(14.0, 0.3, -44.0 + float(i) * 13.0), 2.0, 2.4, 3.0, mat("steel"), 10)
	# mission control and dishes
	k.add(Architecture.lens(46, 18, 6.0, 0.0, 15.0), Vector3(-20.0, 0.3, 36.0), B.mat_glass_blue, Vector3.ZERO, Vector3.ONE, 4.0)
	k.box(Vector3(-20.0, 15.9, 36.0), Vector3(20, 1.2, 8), mat("white"))
	for e in [[28.0, 38.0, 6.0], [46.0, 34.0, 8.0], [60.0, 42.0, 5.0]]:
		var at := Vector3(e[0], 0.3, e[1])
		k.cyl(at, 0.8, 1.6, float(e[2]), mat("steel"), 10)
		var dish := SphereMesh.new()
		dish.radius = float(e[2])
		dish.height = float(e[2]) * 0.55
		dish.is_hemisphere = true
		dish.radial_segments = 20
		dish.rings = 5
		k.add(dish, at + Vector3(0, float(e[2]) + 1.0, 0), mat("white"), Vector3(PI + 0.75, 0.4, 0))
	for i in range(9):
		_tree(k, Vector3(-68.0 + float(i) * 6.0, 0.35, 51.0), 1.2, i % 2 == 0)
	for i in range(7):
		_lamp(k, Vector3(-60.0 + float(i) * 20.0, 0.35, 21.5), 7.0)
	if p >= 1.0:
		var rk := rocket(B, k.lite)
		rk.name = "Rocket"
		rk.position = PAD + Vector3(0, 3.4, 0)
		k.root.add_child(rk)
		k.root.set_meta("rocket", rk)

# The rocket (foot at the origin), one merged node of its own
static func rocket(B: BuildingBuilder, lite: bool = false) -> Node3D:
	var r := Node3D.new()
	var q := Kit.new()
	q.B = B
	q.root = r
	q.lite = lite
	q.cyl(Vector3(0, 2.0, 0), 3.0, 3.0, 36.0, mat("white"), 20)
	q.cyl(Vector3(0, 38.0, 0), 2.5, 3.0, 2.0, mat("dark"), 20)
	q.cyl(Vector3(0, 40.0, 0), 2.5, 2.5, 12.0, mat("white"), 20)
	q.cyl(Vector3(0, 52.0, 0), 0.2, 2.9, 8.0, mat("orange"), 20)
	q.cyl(Vector3(0, 14.0, 0), 3.04, 3.04, 2.2, B.mat_blue_accent, 20)
	q.cyl(Vector3(0, 30.0, 0), 3.04, 3.04, 1.2, mat("orange"), 20)
	for i in range(4):
		var a := TAU * float(i) / 4.0 + PI * 0.25
		var e := Vector3(cos(a), 0, sin(a))
		q.cyl(e * 4.3 + Vector3(0, 1.4, 0), 1.35, 1.35, 20.0, mat("white"), 12)
		q.cyl(e * 4.3 + Vector3(0, 21.4, 0), 0.1, 1.35, 4.0, mat("dark"), 12)
		q.cyl(e * 4.3, 0.8, 1.2, 1.6, mat("dark"), 12)
	q.cyl(Vector3.ZERO, 1.6, 2.4, 2.2, mat("dark"), 16)
	B.batch(r)
	r.set_meta("dyn", true)
	return r
