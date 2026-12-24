class_name BlockModels extends RefCounted

# A town on a phone, seen from further off: a house is a box or two, but with the footprint, the colours and the roof of
# the real model that takes its place as the player comes near (NearView). All walls share two materials; the colour of
# the wall and the kind of roof travel on the vertices (BuildingBuilder paints them with `wall` and `green`).

static var wall := Color.WHITE       # facade colour of the building just made
static var green := false            # flat roof with green waterproofing instead of bare concrete
static var _colours: Dictionary = {}

static func colour_of(m: Material) -> Color:
	var id := m.get_instance_id()
	if not _colours.has(id):
		var c = (m as ShaderMaterial).get_shader_parameter("facade_color") if m is ShaderMaterial else (m as StandardMaterial3D).albedo_color
		_colours[id] = c if c is Color else Color.WHITE
	return _colours[id]

# The six bits that vary a facade (BuildingBuilder), moved on until the roof has the right colour; the windows stay
static func code(id: int) -> int:
	var c := (id * 37) % 64
	for i in range(16):
		if (fposmod(float(c) * 0.15625 * 1.7, 1.0) < 0.55) == green:
			break
		c = (c + 4) % 64
	return c

static func build(k: BuildingBuilder, root: Node3D, b: Dictionary, w: float, d: float, h: float, rng: RandomNumberGenerator) -> void:
	var fm: Material = k.pick_facade_mat(b)
	var st: int = b["style"]
	var pick := hash(int(b["id"]) * 31 + 5)
	match b["type"]:
		"res_low", "com_low" when b.get("hanok", false):
			_hanok(k, root, w, d, b["type"] == "com_low")
		"res_low", "res_mid" when BuildingBuilder.us_style():
			wall = colour_of([k.mat_brick_red, k.mat_terracotta, k.mat_house_wall][st % 3])
			_box(k, root, 0.0, 0.0, 0.0, w * 0.94, h, d * 0.90, fm)
		"res_low":
			_house(k, root, b, w, d, h, rng, fm)
		"res_mid":
			green = true
			_box(k, root, 0.0, 0.0, -d * 0.06, w * 0.86, h, d * 0.74, fm)
			_box(k, root, 0.0, h, -d * 0.27, w * 0.26, 2.8, d * 0.19, fm)
		"com_low":
			if BuildingBuilder.is_gas_station(b):
				_box(k, root, 0.0, 5.3, d * 0.12, w * 0.78, 0.9, d * 0.5, k.mat_white_mark)
				_box(k, root, 0.0, 0.0, d * 0.12, w * 0.3, 1.6, d * 0.1, k.mat_red_accent)
				_box(k, root, -w * 0.18, 0.0, -d * 0.32, w * 0.5, 3.7, d * 0.26, fm)
			else:
				_box(k, root, 0.0, 0.0, d * 0.19 - 1.2, w * 0.86, h + 0.9, d * 0.62, fm)
		"mixed":
			_box(k, root, 0.0, 0.0, 0.0, w * 0.92, 8.3, d * 0.86, fm)
			_box(k, root, 0.0, 8.3, -d * 0.086, w * 0.57, maxf(6.0, h - 8.3), d * 0.50, fm)
			_box(k, root, 0.0, maxf(14.3, h), -d * 0.086, w * 0.40, 2.4, d * 0.35, k.mat_concrete)
		"res_high":
			_flats(k, root, pick % Architecture.APT_SHAPES if h > 20.0 else 0, st, w, d, h, fm)
		"com_high", "office":
			var s := minf(w, d) * 0.92
			if h >= 32.0:
				_tower(k, root, pick % Architecture.TOWER_SHAPES, s, h, fm)
			else:
				_office(k, root, pick % 5, s, h, fm)
		"ind":
			_works(k, root, b, w, d, h, st, fm)
		_:
			_box(k, root, 0.0, 0.0, 0.0, w * 0.94, h, d * 0.90, fm)

# x, foot, z, width, height, depth
static func _box(k: BuildingBuilder, root: Node3D, x: float, y: float, z: float, w: float, h: float, d: float, m: Material, yaw: float = 0.0) -> void:
	k.spawn_box(root, Vector3(x, y + h * 0.5, z), Vector3(w, h, d), yaw, m)

static func _pipe(k: BuildingBuilder, root: Node3D, at: Vector3, r0: float, r1: float, h: float, m: Material, sides: int = 6) -> void:
	var c := BuildingBuilder.make_cyl(r1, r0, h)
	c.radial_segments = sides
	c.rings = 0
	k.add_mesh_node(root, "Pipe", c, m).position = at + Vector3(0, h * 0.5, 0)

# (the same dice as in BuildingBuilder._build_house, so roof and walls keep their colours and sizes)
static func _house(k: BuildingBuilder, root: Node3D, b: Dictionary, w: float, d: float, h: float, rng: RandomNumberGenerator, fm: Material) -> void:
	var st: int = b["style"]
	if st % 3 == 0 or int(b["level"]) >= 3 and st % 3 == 1:
		wall = colour_of([k.mat_brick_red, k.mat_house_wall, k.mat_terracotta][rng.randi_range(0, 2)])
		green = true
		_box(k, root, 0.0, 0.0, -d * 0.1, w * 0.72, clampf(h, 6.6, 10.5) + 0.7, d * 0.58, fm)
		return
	var roof: Material = k.mat_roofs[rng.randi_range(0, k.mat_roofs.size() - 1)]
	var hh := 4.0 if h < 8.0 else 7.3
	var bw := w * rng.randf_range(0.50, 0.60)
	var bd := d * rng.randf_range(0.40, 0.48)
	var x := -w * 0.08 if st % 2 == 0 else w * 0.08
	var z := -d * 0.08
	if st % 4 == 3:
		_box(k, root, x, 0.0, z, bw, 7.0, bd, fm)
		_box(k, root, x + bw * 0.08, 7.0, z, bw * 0.96, 0.4, bd * 1.08, k.mat_roof_dark)
		return
	_box(k, root, x, 0.0, z, bw, hh, bd, fm)
	var rise := 2.6 + bd * 0.12
	k._gable(root, Vector3(x, hh + rise * 0.5, z), bw + 0.9, bd + 1.0, rise, roof, true)

static func _hanok(k: BuildingBuilder, root: Node3D, w: float, d: float, shop: bool) -> void:
	var bw := w * (0.80 if shop else 0.62)
	var bd := d * (0.46 if shop else 0.38)
	var z := d * 0.5 - bd * 0.5 - (1.4 if shop else d * 0.22)
	_box(k, root, 0.0, 0.0, z, bw, 3.7, bd, k.mat_plaster)
	k._gable(root, Vector3(0, 4.7, z), bw + 1.6, bd + 2.0, 2.0 + bd * 0.08, k.mat_giwa, true)

static func _flats(k: BuildingBuilder, root: Node3D, shape: int, st: int, w: float, d: float, h: float, fm: Material) -> void:
	var s := minf(w, d)
	match shape:
		3:
			for i in range(3):
				var a := TAU * float(i) / 3.0 + PI / 6.0
				_box(k, root, sin(a) * s * 0.24, 0.0, cos(a) * s * 0.24, s * 0.34, h - 2.8 * float(i), s * 0.46, fm, a)
		4:
			_box(k, root, 0.0, 0.0, 0.0, w * 0.74, h, d * 0.70, fm)
			_box(k, root, 0.0, h, 0.0, w * 0.27, 2.6, d * 0.24, k.mat_roof_dark)
		5:
			for i in range(3):
				_box(k, root, (float(i) - 1.0) * w * 0.287, 0.0, 0.0, w * 0.287, 4.6 + (h - 4.6) * [1.0, 0.86, 0.70][i], minf(d * 0.52, 13.0), fm)
		_:
			var tw := w * 0.80
			var td := minf(d * 0.70, w * 1.1)
			var z := d * 0.5 - td * 0.5 - 2.5
			if st % 3 == 2 and tw > 16.0:
				_box(k, root, -tw * 0.28, 0.0, z, tw * 0.44, h + 0.6, td * 0.9, fm)
				_box(k, root, tw * 0.28, 0.0, z, tw * 0.44, h * 0.85, td * 0.9, fm)
			else:
				_box(k, root, 0.0, 0.0, z, tw * 0.92, h + 0.8, td * 0.92, fm)
				_box(k, root, -tw * 0.18, h + 0.8, z - td * 0.12, tw * 0.30, 2.6, td * 0.30, k.mat_roof_dark)

static func _tower(k: BuildingBuilder, root: Node3D, shape: int, s: float, h: float, fm: Material) -> void:
	var y := clampf(h * 0.13, 5.2, 11.0)
	_box(k, root, 0.0, 0.0, 0.0, s * 0.97, y, s * 0.97, fm)
	var up := h - y
	match shape:
		0:
			_box(k, root, 0.0, y, 0.0, s * 0.86, h * 0.48, s * 0.86, fm)
			_box(k, root, 0.0, y + h * 0.48, 0.0, s * 0.64, up - h * 0.48, s * 0.64, fm)
			_box(k, root, 0.0, h, 0.0, s * 0.38, 3.0, s * 0.38, k.mat_granite_dark)
		1:
			_box(k, root, -s * 0.10, y, -s * 0.06, s * 0.72, up, s * 0.76, fm)
			_box(k, root, s * 0.24, y, s * 0.14, s * 0.44, up * 0.72, s * 0.56, fm)
		4:
			var r := s * 0.80
			var top := up - 4.0
			Architecture._put(k, root, Architecture.prism(Architecture.chamfered(r, r, r * 0.29), y, top, Architecture._key("cham", [r, r, r * 0.29, y, top])), fm)
			_pipe(k, root, Vector3(0, y + top, 0), r * 0.36, r * 0.36, 4.0, k.mat_concrete, 8)
		5:
			_box(k, root, 0.0, y, 0.0, s * 0.82, up * 0.68, s * 0.82, fm)
			_box(k, root, 0.0, y + up * 0.68, 0.0, s * 0.60, up * 0.32, s * 0.60, fm)
			_pipe(k, root, Vector3(0, h, 0), s * 0.40, 0.05, s * 0.42, k.mat_roof_green, 8)
		6:
			_box(k, root, 0.0, y, s * 0.06, s * 0.90, up * 0.92, s * 0.62, fm)
			_box(k, root, 0.0, y, -s * 0.16, s * 0.34, up, s * 0.46, fm)
		8:
			Architecture._put(k, root, Architecture.slanted(s * 0.82, s * 0.80, y, up * 0.70, up), fm)
		9:
			for i in range(3):
				var dd := s * 0.88 * (1.0 - 0.24 * float(i))
				_box(k, root, 0.0, y + up * float(i) / 3.0, -(s * 0.88 - dd) * 0.5, s * 0.86, up / 3.0, dd, fm)
		10:
			_box(k, root, 0.0, y, 0.0, s * 0.88, up + 3.0, s * 0.72, fm)
		_:
			_box(k, root, 0.0, y, 0.0, s * 0.82, up, s * 0.82, fm)
			_box(k, root, 0.0, h, 0.0, s * 0.36, 2.4, s * 0.36, k.mat_concrete)

static func _office(k: BuildingBuilder, root: Node3D, shape: int, s: float, h: float, fm: Material) -> void:
	match shape:
		1:
			_box(k, root, 0.0, 0.0, 0.0, s * 0.94, h * 0.62, s * 0.92, fm)
			_box(k, root, s * 0.26, 0.0, s * 0.25, s * 0.42, h, s * 0.42, fm)
		2:
			_box(k, root, 0.0, 0.0, 0.0, s * 0.94, h * 0.5, s * 0.92, fm)
			_box(k, root, 0.0, h * 0.5, -s * 0.13, s * 0.90, h * 0.5, s * 0.62, fm)
		_:
			_box(k, root, 0.0, 0.0, 0.0, s * 0.94, h + 0.6, s * 0.93, fm)
			_box(k, root, -s * 0.12, h + 0.6, -s * 0.1, s * 0.34, 2.4, s * 0.32, k.mat_roof_dark)

static func _works(k: BuildingBuilder, root: Node3D, b: Dictionary, w: float, d: float, h: float, st: int, fm: Material) -> void:
	match str(b.get("dspec", "")):
		"agri":
			var n := clampi(int(w / 9.0), 2, 5)
			var gw := w * 0.86 / float(n)
			for i in range(n):
				_box(k, root, -w * 0.43 + gw * (float(i) + 0.5), 0.0, -d * 0.12, gw * 0.84, 4.2, d * 0.62, k.mat_greenhouse)
			_box(k, root, w * 0.32, 0.0, d * 0.34, w * 0.22, 4.4, d * 0.20, k.mat_white_mark)
		"logistics":
			var hh := clampf(h * 0.7, 7.0, 12.0)
			_box(k, root, 0.0, 0.0, -d * 0.16, w * 0.88, hh + 0.3, d * 0.50, k.mat_industrial)
			_box(k, root, 0.0, hh + 0.3, -d * 0.16, w * 0.90, 0.4, d * 0.52, k.mat_roof_dark)
			for i in range(3):
				_box(k, root, (float(i) - 1.0) * w * 0.26, 0.0, d * 0.36, w * 0.20, 2.6 + 2.6 * float((st + i) % 2), 5.6, k.mat_containers[(st + i) % k.mat_containers.size()])
		"hightech":
			wall = colour_of(k.mat_glass_blue)
			var bh := clampf(h, 9.0, 22.0)
			_box(k, root, -w * 0.18, 0.0, -d * 0.20, w * 0.56, bh, d * 0.42, fm)
			_box(k, root, w * 0.30, 0.0, -d * 0.05, w * 0.30, bh * 0.65, d * 0.62, fm)
		_:
			var ww := w * 0.92
			var dd := d * 0.86
			var hall := maxf(8.5, h * 0.78)
			_box(k, root, -ww * 0.08, 0.0, 0.0, ww * 0.76, hall, dd * 0.84, k.mat_industrial)
			for i in range(-1, 2):
				var saw := PrismMesh.new()
				saw.left_to_right = 0.18
				saw.size = Vector3(ww * 0.76, 2.6, dd * 0.26)
				k.add_mesh_node(root, "SawRoof", saw, k.mat_roof_dark).position = Vector3(-ww * 0.08, hall + 1.3, float(i) * dd * 0.27)
			var sh := hall + 15.0 + float(st % 3) * 3.0
			var at := Vector3(ww * 0.34, 0, -dd * 0.28)
			var clean: bool = b.get("filt", false)
			_pipe(k, root, at, 1.45, 0.85, sh, k.mat_concrete)
			_pipe(k, root, at + Vector3(0, sh - 4.4, 0), 1.15, 1.10, 2.4, k.mat_filter_green if clean else k.mat_red_accent)
			if clean:
				_pipe(k, root, at + Vector3(-0.6, 0, 4.9), 1.75, 1.75, hall + 5.5, k.mat_white_mark)
			_box(k, root, ww * 0.34, 0.0, dd * 0.19, 4.0, hall * 0.85, dd * 0.36, k.mat_aluminum)
