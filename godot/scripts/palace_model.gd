class_name PalaceModel
extends RefCounted

# 왕궁 복원 모형: a Joseon royal palace after the example of Gyeongbokgung. On the axis from the street: 광화문 with its stone
# platform and the two haetae, 흥례문, the stream and its bridge, 근정문, the court with the rank stones, 근정전 on two terraces,
# then 사정전 and the quarters of king and queen. 경회루 stands on its pond in the west, 향원정 on its island in the north-east,
# the crown prince's halls in the east; walls with corner towers and three more gates close it off.
# Everything goes through the Kit of GrandModels, so the palace rises stage by stage like the other projects.

const G := 0.44                              # ground inside the walls
const RED := Color(0.46, 0.15, 0.11)         # 석간주: columns and frames
const GREEN := Color(0.17, 0.42, 0.34)       # 뇌록: the ground colour of the painted beams
const BLUE := Color(0.17, 0.31, 0.53)
const CORAL := Color(0.86, 0.45, 0.25)
const PALE := Color(0.90, 0.88, 0.80)
const PAPER := Color(0.88, 0.81, 0.66)

static var _mats := {}
static var _shapes := {}                     # meshes and roofs by their measures
static var _night := 0.0

# ---------------------------------------------------------------------------
# Surfaces: small pictures made of a few rectangles each. By night they are floodlit, and the paper doors glow
# ---------------------------------------------------------------------------
const LIGHT := {"door": 1.7, "window": 1.7, "painted": 0.62, "rafters": 0.40, "corridor": 0.30, "red": 0.20, "lime": 0.10, "ashlar": 0.15, "granite": 0.12, "wall": 0.10, "flags": 0.05, "road": 0.10, "white": 0.16}

static func mat(k: String) -> Material:
	if _mats.has(k):
		return _mats[k]
	var m := BuildingBuilder.std_mat(Color.WHITE, 0.88, 0.0)
	var picture: Image
	var glow: Image
	match k:
		"red": m.albedo_color = RED
		"lime": m.albedo_color = Color(0.80, 0.79, 0.75)
		"white": m.albedo_color = Color(0.86, 0.86, 0.83)
		"dark": m.albedo_color = Color(0.19, 0.20, 0.23)
		"granite": m.albedo_color = Color(0.68, 0.66, 0.62)
		"road": m.albedo_color = Color(0.76, 0.74, 0.69)
		"earth": m.albedo_color = Color(0.66, 0.58, 0.45)
		"bark": m.albedo_color = Color(0.43, 0.27, 0.19)
		"folk":                    # people and banners: the colours are in the vertices
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = true
		"brick": m.albedo_color = Color(0.58, 0.32, 0.22)
		"gold":
			m.albedo_color = Color(0.93, 0.73, 0.32)
			m.metallic = 0.6
			m.roughness = 0.35
		"pond":
			m.albedo_color = Color(0.10, 0.24, 0.19)
			m.metallic = 0.1
			m.roughness = 0.07
		"tile":
			m.albedo_color = Color(0.44, 0.45, 0.47)
			m.roughness = 0.72
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			picture = _tiles()
		"door":
			picture = _door(false)
			glow = _door(true)
		"window":
			picture = _window(false)
			glow = _window(true)
		"painted": picture = _painted()
		"rafters": picture = _rafters()
		"corridor": picture = _corridor_wall()
		"ashlar": picture = _masonry(Color(0.67, 0.65, 0.61), Color(0.46, 0.45, 0.42), 4, 16, 30, 0.07, 3)
		"wall": picture = _masonry(Color(0.62, 0.57, 0.52), Color(0.78, 0.77, 0.73), 8, 7, 11, 0.12, 5)
		"flags": picture = _masonry(Color(0.65, 0.63, 0.57), Color(0.49, 0.47, 0.42), 8, 8, 17, 0.09, 8)
		_: m.albedo_color = Color.MAGENTA
	if picture != null:
		m.albedo_texture = _texture(picture)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if LIGHT.has(k):
		m.emission_enabled = true
		m.emission = Color(1.0, 0.72, 0.42) if k != "white" else Color(0.75, 0.86, 1.0)
		if m.albedo_texture != null:
			m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			m.emission_texture = _texture(glow) if glow != null else m.albedo_texture
		else:
			m.emission = m.emission * m.albedo_color
		m.emission_energy_multiplier = float(LIGHT[k]) * _night
	_mats[k] = m
	return m

static func set_night(n: float) -> void:
	_night = n
	for k in _mats.keys():
		if LIGHT.has(k):
			(_mats[k] as StandardMaterial3D).emission_energy_multiplier = float(LIGHT[k]) * n

static func _texture(im: Image) -> ImageTexture:
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

static func _canvas(w: int, h: int, c: Color) -> Image:
	var im := Image.create(w, h, false, Image.FORMAT_RGB8)
	im.fill(c)
	return im

# One bay between two columns: four lattice doors under a transom. glow: only the paper, for the light behind it
static func _door(glow: bool) -> Image:
	var wood := Color.BLACK if glow else RED
	var rail := Color.BLACK if glow else Color(0.25, 0.41, 0.34)
	var paper := Color.WHITE if glow else PAPER
	var im := _canvas(64, 64, wood)
	im.fill_rect(Rect2i(4, 4, 56, 8), paper)
	for x in range(4, 60, 4):
		im.fill_rect(Rect2i(x, 4, 1, 8), rail)
	for i in range(4):
		var x0 := 4 + i * 14
		im.fill_rect(Rect2i(x0, 16, 13, 44), rail)
		im.fill_rect(Rect2i(x0 + 1, 17, 11, 29), paper)
		for j in range(1, 4):
			im.fill_rect(Rect2i(x0 + j * 3, 17, 1, 29), rail)
		for y in [20, 23, 30, 33, 40, 43]:
			im.fill_rect(Rect2i(x0 + 1, y, 11, 1), rail)
		im.fill_rect(Rect2i(x0 + 2, 48, 9, 10), wood)
	return im

# One bay of an upper storey: a row of lattice windows over a painted board
static func _window(glow: bool) -> Image:
	var rail := Color.BLACK if glow else Color(0.25, 0.41, 0.34)
	var im := _canvas(64, 32, Color.BLACK if glow else RED)
	for i in range(3):
		var x0 := 5 + i * 19
		im.fill_rect(Rect2i(x0, 3, 17, 17), Color.WHITE if glow else PAPER)
		for x in range(x0, x0 + 17, 4):
			im.fill_rect(Rect2i(x, 3, 1, 17), rail)
		for y in [3, 8, 14, 19]:
			im.fill_rect(Rect2i(x0, y, 17, 1), rail)
		im.fill_rect(Rect2i(x0, 23, 17, 6), Color.BLACK if glow else GREEN)
	return im

# 단청: the beam with flowers and stripes at its ends, above it the bracket clusters that carry the eaves
static func _painted() -> Image:
	var im := _canvas(128, 64, Color(0.40, 0.13, 0.10))
	for i in range(4):
		var c := 16 + i * 32
		im.fill_rect(Rect2i(c + 11, 4, 10, 34), Color(0.74, 0.66, 0.50))       # plaster between the clusters, a flower on it
		im.fill_rect(Rect2i(c + 14, 18, 4, 5), CORAL)
		for s in range(4):          # the arms get longer towards the eaves
			var hw := 4 + s * 3
			var y := 32 - s * 9
			im.fill_rect(Rect2i(c - hw, y, hw * 2, 6), GREEN if s % 2 == 0 else BLUE)
			im.fill_rect(Rect2i(c - hw, y, hw * 2, 1), PALE)
			im.fill_rect(Rect2i(c - hw, y + 1, 2, 5), CORAL)
			im.fill_rect(Rect2i(c + hw - 2, y + 1, 2, 5), CORAL)
			im.fill_rect(Rect2i(c - 2, y + 6, 4, 3), PALE)
	im.fill_rect(Rect2i(0, 42, 128, 22), GREEN)
	im.fill_rect(Rect2i(0, 41, 128, 1), PALE)
	im.fill_rect(Rect2i(0, 50, 128, 1), Color(0.08, 0.20, 0.17))
	var stripes := [CORAL, PALE, BLUE, PALE, CORAL, Color(0.88, 0.66, 0.60), PALE]
	for e in range(2):
		for s in range(stripes.size()):
			var x := 3 + s * 3
			im.fill_rect(Rect2i(x if e == 0 else 125 - x, 43, 3, 20), stripes[s])
	for x in [40, 64, 88]:
		im.fill_rect(Rect2i(x - 4, 53, 8, 8), BLUE)
		im.fill_rect(Rect2i(x - 3, 54, 6, 6), CORAL)
		im.fill_rect(Rect2i(x - 1, 56, 2, 2), PALE)
	return im

# Roof tiles: rows of round tiles running down the slope, dark channels between them, a faint line where they overlap
static func _tiles() -> Image:
	var im := _canvas(32, 32, Color.WHITE)
	for x in range(32):
		var u := fposmod(float(x), 16.0) + 0.5
		var v := 0.74 + 0.26 * sin(PI * u / 9.0) if u < 9.0 else 0.40 + 0.10 * absf(u - 12.5) / 3.5
		for y in range(32):
			var lap := 0.80 if y % 16 == (0 if u < 9.0 else 8) else 1.0
			im.set_pixel(x, y, Color(v, v, v) * lap)
	return im

# Under the eaves: green rafters with painted ends
static func _rafters() -> Image:
	var im := _canvas(32, 32, Color(0.30, 0.11, 0.09))
	for x in [2, 18]:
		im.fill_rect(Rect2i(x, 0, 11, 32), GREEN)
		im.fill_rect(Rect2i(x + 2, 0, 3, 32), GREEN.lightened(0.18))
		im.fill_rect(Rect2i(x, 0, 11, 2), PALE)
		im.fill_rect(Rect2i(x, 2, 11, 3), CORAL)
		im.fill_rect(Rect2i(x, 5, 11, 2), BLUE)
		im.fill_rect(Rect2i(x, 7, 11, 1), PALE)
	return im

# Outer wall of a corridor, one bay: dressed stones below, plaster between red posts above, a small lattice window
static func _corridor_wall() -> Image:
	var im := _canvas(48, 48, Color(0.80, 0.78, 0.72))
	for r in range(3):
		for c in range(5):
			im.fill_rect(Rect2i(c * 10 - (r % 2) * 5, 30 + r * 6, 9, 5), Color(0.60, 0.56, 0.51).lightened(0.05 * float((r + c * 2) % 3)))
	im.fill_rect(Rect2i(0, 0, 48, 5), GREEN)
	im.fill_rect(Rect2i(0, 5, 48, 1), PALE)
	im.fill_rect(Rect2i(0, 27, 48, 3), RED)
	im.fill_rect(Rect2i(0, 6, 4, 42), RED)
	im.fill_rect(Rect2i(16, 10, 16, 12), Color(0.24, 0.40, 0.33))
	for x in range(18, 31, 3):
		im.fill_rect(Rect2i(x, 11, 1, 10), PAPER)
	return im

# Dressed stone that repeats without a seam
static func _masonry(base: Color, joint: Color, rows: int, wmin: int, wmax: int, vary: float, rnd: int) -> Image:
	var im := _canvas(64, 64, joint)
	var rng := RandomNumberGenerator.new()
	rng.seed = rnd
	var h := 64 / rows
	for r in range(rows):
		var x := rng.randi_range(0, wmax)
		var left := 64
		while left > 0:
			var w := mini(left, rng.randi_range(wmin, wmax))
			if left - w < wmin:
				w = left
			var f := 1.0 + rng.randf_range(-vary, vary)
			var c := Color(base.r * f, base.g * f, base.b * f * (1.0 - 0.3 * vary * rng.randf()))
			for o in [0, 64]:
				im.fill_rect(Rect2i(x - o, r * h, w - 1, h - 1), c)
			x += w
			left -= w
	return im

# ---------------------------------------------------------------------------
# Shapes
# ---------------------------------------------------------------------------
class Shape:
	var st := SurfaceTool.new()

	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	func tri(a: Vector3, b: Vector3, c: Vector3, out: Vector3, ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO) -> void:
		var n := (c - a).cross(b - a)
		if n.length_squared() < 1e-10:
			return
		var flip := n.dot(out) < 0.0
		n = (-n if flip else n).normalized()
		for e in ([[a, ua], [c, uc], [b, ub]] if flip else [[a, ua], [b, ub], [c, uc]]):
			st.set_normal(n)
			st.set_uv(e[1])
			st.add_vertex(e[0])

	# Corners in order round the face; the side that `out` points to is the visible one
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO, ud := Vector2.ZERO) -> void:
		tri(a, b, c, out, ua, ub, uc)
		tri(a, c, d, out, ua, uc, ud)

	# A bar of rectangular section along a line of points
	func bar(pts: PackedVector3Array, w: float, h: float, caps: bool = true) -> void:
		var up := Vector3(0, h, 0)
		for i in range(pts.size() - 1):
			var p := pts[i]
			var r := pts[i + 1]
			var s := (r - p).cross(Vector3.UP).normalized() * w * 0.5
			quad(p - s, r - s, r - s + up, p - s + up, -s)
			quad(p + s, r + s, r + s + up, p + s + up, s)
			quad(p - s + up, r - s + up, r + s + up, p + s + up, Vector3.UP)
			if i == 0 and caps:
				quad(p - s, p + s, p + s + up, p - s + up, p - r)
			if i == pts.size() - 2 and caps:
				quad(r - s, r + s, r + s + up, r - s + up, r - p)

	func box(c: Vector3, s: Vector3) -> void:
		var e := Vector3(s.x * 0.5, 0, 0)
		bar(PackedVector3Array([c - e - Vector3(0, s.y * 0.5, 0), c + e - Vector3(0, s.y * 0.5, 0)]), s.z, s.y)

	# An upright post with n sides, open below
	func tube(at: Vector3, r0: float, r1: float, h: float, n: int, cap: bool = false) -> void:
		var up := Vector3(0, h, 0)
		var turn := 0.0 if n > 4 else PI * 0.25
		for i in range(n):
			var a0 := turn + TAU * float(i) / float(n)
			var a1 := turn + TAU * float(i + 1) / float(n)
			var e0 := Vector3(sin(a0), 0, cos(a0))
			var e1 := Vector3(sin(a1), 0, cos(a1))
			var flat := (e0 + e1).normalized()
			var n0 := e0 if n > 4 else flat
			var n1 := e1 if n > 4 else flat
			for v in [[e0 * r0, n0], [e1 * r1 + up, n1], [e1 * r0, n1], [e0 * r0, n0], [e0 * r1 + up, n0], [e1 * r1 + up, n1]]:
				st.set_normal(v[1])
				st.set_uv(Vector2.ZERO)
				st.add_vertex(at + v[0])
			if cap and r1 > 0.01:
				tri(at + up, at + e0 * r1 + up, at + e1 * r1 + up, Vector3.UP)

	# A rounded lump: n sides, m bands
	func ball(c: Vector3, r: Vector3, n: int, m: int) -> void:
		var at := func(i: int, j: int) -> Vector3:
			var a := TAU * float(i) / float(n)
			var b := PI * float(j) / float(m) - PI * 0.5
			return Vector3(sin(a) * cos(b), sin(b), cos(a) * cos(b))
		for j in range(m):
			for i in range(n):
				var q := [at.call(i, j), at.call(i + 1, j), at.call(i + 1, j + 1), at.call(i, j + 1)]
				for o in ([0, 2, 1] if j == 0 else []) + ([0, 3, 1] if j == m - 1 else []) + ([0, 2, 1, 0, 3, 2] if j > 0 and j < m - 1 else []):
					var d: Vector3 = q[o]
					st.set_normal((d / r).normalized())
					st.set_uv(Vector2.ZERO)
					st.add_vertex(c + d * r)

	func done() -> ArrayMesh:
		return st.commit()

static func _keep(key: String, v: Variant) -> Variant:
	if _shapes.size() > 400:
		_shapes.clear()
	_shapes[key] = v
	return v

# A block of masonry standing on its origin, `per` metres to one repeat of the picture
static func block(s: Vector3, per: float) -> ArrayMesh:
	var key := "b%.2f|%.2f|%.2f|%.1f" % [s.x, s.y, s.z, per]
	if _shapes.has(key):
		return _shapes[key]
	var q := Shape.new()
	var x := s.x * 0.5
	var z := s.z * 0.5
	var up := Vector3(0, s.y, 0)
	var v := s.y / per
	for e in [[Vector3(-x, 0, z), Vector3(x, 0, z), Vector3.BACK, s.x], [Vector3(x, 0, -z), Vector3(-x, 0, -z), Vector3.FORWARD, s.x],
			[Vector3(x, 0, z), Vector3(x, 0, -z), Vector3.RIGHT, s.z], [Vector3(-x, 0, -z), Vector3(-x, 0, z), Vector3.LEFT, s.z]]:
		var u: float = float(e[3]) / per
		q.quad(e[0], e[1], e[1] + up, e[0] + up, e[2], Vector2(0, v), Vector2(u, v), Vector2(u, 0), Vector2.ZERO)
	q.quad(Vector3(-x, s.y, z), Vector3(x, s.y, z), Vector3(x, s.y, -z), Vector3(-x, s.y, -z), Vector3.UP,
		Vector2(0, s.z / per), Vector2(s.x / per, s.z / per), Vector2(s.x / per, 0), Vector2.ZERO)
	return _keep(key, q.done())

# The four sides of a storey, one picture per bay; `out` makes the top wider (the bracket clusters under the eaves)
static func ring(ln: float, dp: float, h: float, out: float, nx: int, nz: int) -> ArrayMesh:
	var key := "s%.2f|%.2f|%.2f|%.2f|%d|%d" % [ln, dp, h, out, nx, nz]
	if _shapes.has(key):
		return _shapes[key]
	var q := Shape.new()
	var x := ln * 0.5
	var z := dp * 0.5
	var tx := x + out
	var tz := z + out
	for e in [[Vector3(-x, 0, z), Vector3(x, 0, z), Vector3(tx, h, tz), Vector3(-tx, h, tz), Vector3.BACK, nx],
			[Vector3(x, 0, -z), Vector3(-x, 0, -z), Vector3(-tx, h, -tz), Vector3(tx, h, -tz), Vector3.FORWARD, nx],
			[Vector3(x, 0, z), Vector3(x, 0, -z), Vector3(tx, h, -tz), Vector3(tx, h, tz), Vector3.RIGHT, nz],
			[Vector3(-x, 0, -z), Vector3(-x, 0, z), Vector3(-tx, h, tz), Vector3(-tx, h, -tz), Vector3.LEFT, nz]]:
		var n := float(e[5])
		q.quad(e[0], e[1], e[2], e[3], e[4], Vector2(0, 1), Vector2(n, 1), Vector2(n, 0), Vector2.ZERO)
	return _keep(key, q.done())

# A stone gate base with vaulted passages: arches = [[centre, half width, height of the straight part], ...] from left to
# right. Returns [the base, the lighter arch stones]
static func gate_base(w: float, h: float, d: float, arches: Array, lite: bool) -> Array:
	var key := "g%.1f|%.1f|%.1f|%s|%s" % [w, h, d, arches, lite]
	if _shapes.has(key):
		return _shapes[key]
	var q := Shape.new()
	var trim := Shape.new()
	var n := 5 if lite else 12
	const PER := 4.0
	var at := func(p: Vector2, s: float, off: float = 0.0) -> Vector3:   # the faces lean in a little
		var f := 1.0 - 0.04 * p.y / h
		return Vector3(p.x * f, p.y, s * (d * 0.5 * f + off))
	var line := PackedVector2Array([Vector2(-w * 0.5, 0)])
	for a in arches:
		var c: float = a[0]
		var r: float = a[1]
		var y0: float = a[2]
		var edge := PackedVector2Array([Vector2(c - r, 0)])
		for i in range(n + 1):
			var t := PI - PI * float(i) / float(n)
			edge.append(Vector2(c + cos(t) * r, y0 + sin(t) * r))
		edge.append(Vector2(c + r, 0))
		line.append_array(edge)
		var mid := Vector3(c, y0 * 0.7, 0)
		for i in range(edge.size() - 1):
			var e0: Vector3 = at.call(edge[i], 1.0)
			var e1: Vector3 = at.call(edge[i + 1], 1.0)
			var b0: Vector3 = at.call(edge[i], -1.0)
			var b1: Vector3 = at.call(edge[i + 1], -1.0)
			var inward := mid - (e0 + b1) * 0.5
			var run := float(i) * 0.4
			q.quad(e0, e1, b1, b0, inward, Vector2(0, run), Vector2(0, run + 0.4), Vector2(d / PER, run + 0.4), Vector2(d / PER, run))
			for s in [1.0, -1.0]:
				var o0 := Vector2(c, y0) + (edge[i] - Vector2(c, y0)) * Vector2(1.0 + 0.5 / r, 1.0 + 0.5 / r) if edge[i].y >= y0 - 0.01 else edge[i] + Vector2(0.5 * signf(edge[i].x - c), 0)
				var o1 := Vector2(c, y0) + (edge[i + 1] - Vector2(c, y0)) * Vector2(1.0 + 0.5 / r, 1.0 + 0.5 / r) if edge[i + 1].y >= y0 - 0.01 else edge[i + 1] + Vector2(0.5 * signf(edge[i + 1].x - c), 0)
				trim.quad(at.call(edge[i], s, 0.08), at.call(edge[i + 1], s, 0.08), at.call(o1, s, 0.08), at.call(o0, s, 0.08), Vector3(0, 0, s))
	line.append_array(PackedVector2Array([Vector2(w * 0.5, 0), Vector2(w * 0.5, h), Vector2(-w * 0.5, h)]))
	var ids := Geometry2D.triangulate_polygon(line)
	for s in [1.0, -1.0]:
		for i in range(0, ids.size(), 3):
			var p0 := line[ids[i]]
			var p1 := line[ids[i + 1]]
			var p2 := line[ids[i + 2]]
			q.tri(at.call(p0, s), at.call(p1, s), at.call(p2, s), Vector3(0, 0, s), Vector2(p0.x, -p0.y) / PER, Vector2(p1.x, -p1.y) / PER, Vector2(p2.x, -p2.y) / PER)
		var x: float = s * w * 0.5
		q.quad(at.call(Vector2(x, 0), 1.0), at.call(Vector2(x, 0), -1.0), at.call(Vector2(x, h), -1.0), at.call(Vector2(x, h), 1.0), Vector3(s, 0, 0),
			Vector2(0, h / PER), Vector2(d / PER, h / PER), Vector2(d / PER, 0), Vector2.ZERO)
	q.quad(at.call(Vector2(-w * 0.5, h), 1.0), at.call(Vector2(w * 0.5, h), 1.0), at.call(Vector2(w * 0.5, h), -1.0), at.call(Vector2(-w * 0.5, h), -1.0), Vector3.UP,
		Vector2(0, d / PER), Vector2(w / PER, d / PER), Vector2(w / PER, 0), Vector2.ZERO)
	return _keep(key, [q.done(), trim.done()])

# Do the two triangles 0 1 2, 0 2 3 of a piece of a slope face down? (Both of them: at the peak one has no area)
static func _upside_down(p: Array) -> bool:
	var a: Vector3 = p[1] - p[0]
	var b: Vector3 = p[2] - p[0]
	var c: Vector3 = p[3] - p[0]
	return (b.cross(a) + c.cross(b)).y < 0.0

# 기와지붕 with hollow slopes, corners that lift and swing out. kind 0: 맞배 (gabled), 1: 팔작 (hip and gable), 2: 우진각 (hipped),
# 3: the skirt round an upper storey of the size `top`. `wall`: what it rests on. Returns its meshes (slopes, ridges, painted
# underside ...) and "in": how high above the eaves it meets the wall. fine: 0 for phones and copings, 1, 2 for the great halls
static func roof(ln: float, dp: float, rise: float, kind: int, wall: Vector2, top: Vector2, fine: int) -> Dictionary:
	var key := "r%.2f|%.2f|%.2f|%d|%.1f|%.1f|%.1f|%d" % [ln, dp, rise, kind, wall.x, wall.y, top.x, fine]
	if _shapes.has(key):
		return _shapes[key]
	var a := ln * 0.5
	var d := dp * 0.5
	var sz := clampf(dp / 24.0, 0.34, 1.0)                          # how heavy ridges and eaves are
	var tg: float = [0.0, 0.42, 1.0, 1.0][kind]                     # the hips end here, the gable begins
	var rx: float = [0.0, d, a * 0.52, a - top.x * 0.5][kind]       # how far the slopes at the ends reach in
	var rz: float = d - top.y * 0.5 if kind == 3 else d
	var g := a - rx * tg
	var over := 0.0 if kind != 1 else 0.7 * sz
	var lift := 0.0 if kind == 0 else 0.45 + minf(ln, 40.0) * 0.022
	var swing := 0.0 if kind == 0 else 0.55 * sz
	var th := 0.36 * sz
	var bend := 0.28 if kind == 3 else 0.46
	var high := func(t: float) -> float:
		return rise * t * (1.0 - bend + bend * t)
	var put := func(x: float, z: float, t: float) -> Vector3:
		var f := pow(minf(absf(x) / a, 1.0), 3.2) * pow(minf(absf(z) / d, 1.0), 2.4)
		return Vector3(x + signf(x) * swing * f, float(high.call(t)) + lift * f, z + signf(z) * swing * f)
	var lite := fine == 0
	var n1: int = [2, 3, 4][fine]
	var nu: int = 1 if kind == 0 else [5, 8, 12][fine]
	var nw: int = [3, 5, 8][fine]
	var bow := func(i: int, n: int) -> float:       # -1 to 1, closer together towards the corners, where the eaves turn up
		var v := 2.0 * float(i) / float(n) - 1.0
		return signf(v) * (1.0 - pow(1.0 - absf(v), 1.5))
	var rows: Array = []              # [t, half length]
	if tg > 0.0:
		for i in range(n1 + 1):
			var t := tg * float(i) / float(n1)
			rows.append([t, a - rx * t])
	if tg < 1.0:
		for i in range(n1 + 1):
			rows.append([lerpf(tg, 1.0, float(i) / float(n1)), g + over])
	# --- the tiled slopes ---
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var face := func(p: Array, uv: Array) -> void:
		var o := [0, 1, 2, 0, 2, 3]
		if _upside_down(p):
			o = [0, 2, 1, 0, 3, 2]
		for i in o:
			st.set_uv(uv[i])
			st.add_vertex(p[i])
	for sg in [1.0, -1.0]:
		st.set_smooth_group(1 if sg > 0.0 else 2)
		for r in range(rows.size() - 1):
			var t0: float = rows[r][0]
			var t1: float = rows[r + 1][0]
			if is_equal_approx(t0, t1):
				continue
			for i in range(nu):
				var u0: float = bow.call(i, nu)
				var u1: float = bow.call(i + 1, nu)
				var x := [u0 * float(rows[r][1]), u0 * float(rows[r + 1][1]), u1 * float(rows[r + 1][1]), u1 * float(rows[r][1])]
				var z0: float = sg * (d - rz * t0)
				var z1: float = sg * (d - rz * t1)
				face.call([put.call(x[0], z0, t0), put.call(x[1], z1, t1), put.call(x[2], z1, t1), put.call(x[3], z0, t0)],
					[Vector2(x[0] / 1.6, t0 * rz * 0.6), Vector2(x[1] / 1.6, t1 * rz * 0.6), Vector2(x[2] / 1.6, t1 * rz * 0.6), Vector2(x[3] / 1.6, t0 * rz * 0.6)])
		if kind == 0:
			continue
		st.set_smooth_group(3 if sg > 0.0 else 4)
		for r in range(n1):
			var t0: float = rows[r][0]
			var t1: float = rows[r + 1][0]
			var w0 := d - rz * t0
			var w1 := d - rz * t1
			for i in range(nw):
				var u0: float = bow.call(i, nw)
				var u1: float = bow.call(i + 1, nw)
				var x0: float = sg * (a - rx * t0)
				var x1: float = sg * (a - rx * t1)
				face.call([put.call(x0, u0 * w0, t0), put.call(x1, u0 * w1, t1), put.call(x1, u1 * w1, t1), put.call(x0, u1 * w0, t0)],
					[Vector2(u0 * w0 / 1.6, t0 * rx * 0.6), Vector2(u0 * w1 / 1.6, t1 * rx * 0.6), Vector2(u1 * w1 / 1.6, t1 * rx * 0.6), Vector2(u1 * w0 / 1.6, t0 * rx * 0.6)])
	st.generate_normals()
	var out := {"tile": st.commit(), "in": float(high.call((d - wall.y * 0.5) / rz)) - 0.55 * sz - 0.05}
	# --- the edge of the eaves, and below it the rafters ---
	var edge := Shape.new()
	var under := Shape.new()
	var down := Vector3(0, -th, 0)
	for sg in [1.0, -1.0]:
		for i in range(nu):
			var u0: float = bow.call(i, nu)
			var u1: float = bow.call(i + 1, nu)
			var p0: Vector3 = put.call(u0 * a, sg * d, 0.0)
			var p1: Vector3 = put.call(u1 * a, sg * d, 0.0)
			edge.quad(p0, p1, p1 + down, p0 + down, Vector3(0, 0, sg))
			if not lite:
				under.quad(p0 + down, p1 + down, Vector3(u1 * wall.x * 0.5, out["in"], sg * wall.y * 0.5), Vector3(u0 * wall.x * 0.5, out["in"], sg * wall.y * 0.5),
					Vector3.DOWN, Vector2(p0.x / 1.3, 0), Vector2(p1.x / 1.3, 0), Vector2(p1.x / 1.3, 1), Vector2(p0.x / 1.3, 1))
		if kind == 0:
			for r in range(rows.size() - 1):
				var q0: Vector3 = put.call(sg * a, d - rz * float(rows[r][0]), rows[r][0])
				var q1: Vector3 = put.call(sg * a, d - rz * float(rows[r + 1][0]), rows[r + 1][0])
				for m in [Vector3(1, 1, 1), Vector3(1, 1, -1)]:
					edge.quad(q0 * m, q1 * m, q1 * m + down, q0 * m + down, Vector3(sg, 0, 0))
			continue
		for i in range(nw):
			var u0: float = bow.call(i, nw)
			var u1: float = bow.call(i + 1, nw)
			var p0: Vector3 = put.call(sg * a, u0 * d, 0.0)
			var p1: Vector3 = put.call(sg * a, u1 * d, 0.0)
			edge.quad(p0, p1, p1 + down, p0 + down, Vector3(sg, 0, 0))
			if not lite:
				under.quad(p0 + down, p1 + down, Vector3(sg * wall.x * 0.5, out["in"], u1 * wall.y * 0.5), Vector3(sg * wall.x * 0.5, out["in"], u0 * wall.y * 0.5),
					Vector3.DOWN, Vector2(p0.z / 1.3, 0), Vector2(p1.z / 1.3, 0), Vector2(p1.z / 1.3, 1), Vector2(p0.z / 1.3, 1))
	if not lite:
		out["under"] = under.done()
	# --- ridges (white plaster on the great halls) and their ornaments ---
	var hips := Shape.new()
	var sink := Vector3(0, -0.12, 0)
	var m2: int = [2, 3, 5][fine]
	if kind != 0:
		for sx in [1.0, -1.0]:
			for sg in [1.0, -1.0]:
				var pts := PackedVector3Array()
				for i in range(m2 + 1):
					var t := lerpf(tg, 0.015, float(i) / float(m2))
					pts.append((put.call(sx * (a - rx * t), sg * (d - rz * t), t) as Vector3) + sink)
				hips.bar(pts, 0.50 * sz, 0.62 * sz, not lite)
				if fine == 2:         # 잡상: the little guardians near the corners
					for j in range(5):
						var t := 0.05 + 0.052 * float(j) * tg / 0.42 * (0.55 if kind >= 2 else 1.0)
						edge.tube((put.call(sx * (a - rx * t), sg * (d - rz * t), t) as Vector3) + Vector3(0, 0.46 * sz, 0), 0.24 * sz, 0.10 * sz, 0.75 * sz, 4)
	if kind < 2 and not (kind == 0 and lite):
		for sx in [1.0, -1.0]:
			for sg in [1.0, -1.0]:
				var pts := PackedVector3Array()
				for i in range(m2 + 1):
					var t := lerpf(0.98, tg + 0.02, float(i) / float(m2))
					pts.append((put.call(sx * (g + over * 0.35 - (0.2 if kind == 0 else 0.0)), sg * (d - rz * t), t) as Vector3) + sink)
				hips.bar(pts, 0.55 * sz, 0.72 * sz, not lite)
				if kind == 1 and not lite:
					edge.box(pts[-1] + Vector3(0, 0.75 * sz, 0), Vector3(0.75, 1.3, 0.75) * sz)
	if kind != 0 or not lite:
		out["hips"] = hips.done()
	if kind != 3:
		var main := Shape.new()
		var hr := g + over * 0.6
		var pts := PackedVector3Array()
		var mr := m2 if kind != 0 else 1
		for i in range(mr * 2 + 1):
			var u := float(i) / float(mr) - 1.0
			pts.append(Vector3(u * hr, rise - 0.15 + (0.5 * sz * u * u if kind != 0 else 0.0), 0))
		main.bar(pts, 0.66 * sz, 1.15 * sz)
		out["main"] = main.done()
		if kind != 0 and (not lite or ln > 20.0):     # 취두: dragon heads biting the ends of the ridge
			var heads := Shape.new()
			for sx in [1.0, -1.0]:
				var foot := Vector3(sx * (hr - 0.2 * sz), rise + 0.3 * sz, 0)
				var o := PackedVector2Array([Vector2(-1.0, 0.2), Vector2(0.7, -0.6), Vector2(1.0, 1.1), Vector2(0.75, 2.1), Vector2(1.15, 2.7), Vector2(0.4, 2.9), Vector2(-0.1, 2.2), Vector2(0.0, 1.5), Vector2(-0.9, 1.3)])
				var ids := Geometry2D.triangulate_polygon(o)
				var z := Vector3(0, 0, 0.42 * sz)
				for i in range(0, ids.size(), 3):
					for s2 in [1.0, -1.0]:
						heads.tri(foot + Vector3(o[ids[i]].x * sx, o[ids[i]].y, 0) * sz + z * s2, foot + Vector3(o[ids[i + 1]].x * sx, o[ids[i + 1]].y, 0) * sz + z * s2,
							foot + Vector3(o[ids[i + 2]].x * sx, o[ids[i + 2]].y, 0) * sz + z * s2, z * s2)
				var mid := foot + Vector3(0.2 * sx, 1.1, 0) * sz
				for i in range(o.size()):
					var p := foot + Vector3(o[i].x * sx, o[i].y, 0) * sz
					var r := foot + Vector3(o[(i + 1) % o.size()].x * sx, o[(i + 1) % o.size()].y, 0) * sz
					heads.quad(p - z, r - z, r + z, p + z, (p + r) * 0.5 - mid)
			out["heads"] = heads.done()
	out["edge"] = edge.done()
	# --- the gable fields ---
	if kind < 2:
		var gable := Shape.new()
		var y0: float = float(high.call(tg)) - 0.25
		for sx in [1.0, -1.0]:
			var x: float = sx * (g + (over - 0.62 * sz if kind == 1 else -0.35))
			for i in range(n1):
				var t0 := lerpf(tg, 1.0, float(i) / float(n1))
				var t1 := lerpf(tg, 1.0, float(i + 1) / float(n1))
				for sg in [1.0, -1.0]:
					gable.quad(Vector3(x, y0, sg * d * (1.0 - t0)), Vector3(x, y0, sg * d * (1.0 - t1)), Vector3(x, float(high.call(t1)) - 0.05, sg * d * (1.0 - t1)),
						Vector3(x, float(high.call(t0)) - 0.05, sg * d * (1.0 - t0)), Vector3(sx, 0, 0))
		out["gable"] = gable.done()
	return _keep(key, out)

# Pointed roof of a square or hexagonal pavilion (사모 · 육모지붕): [slopes, edge and corner ridges]
static func point_roof(r: float, rise: float, n: int, lite: bool) -> Array:
	var key := "p%.2f|%.2f|%d|%s" % [r, rise, n, lite]
	if _shapes.has(key):
		return _shapes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trim := Shape.new()
	var nt := 3 if lite else 6
	var nu := 4 if lite else 8
	for s in range(n):
		var a0 := TAU * (float(s) + 0.5) / float(n)
		var a1 := TAU * (float(s) + 1.5) / float(n)
		var c0 := Vector3(sin(a0), 0, cos(a0)) * r
		var c1 := Vector3(sin(a1), 0, cos(a1)) * r
		var put := func(u: float, t: float) -> Vector3:
			var f := pow(absf(u), 3.0) * (1.0 - t) * (1.0 - t)
			var p := c0.lerp(c1, u * 0.5 + 0.5) * (1.0 - t) * (1.0 + 0.05 * f)
			return Vector3(p.x, rise * t * (0.5 + 0.5 * t) + r * 0.10 * f, p.z)
		st.set_smooth_group(s + 1)
		var ln := c0.distance_to(c1)
		for i in range(nt):
			var t0 := float(i) / float(nt)
			var t1 := float(i + 1) / float(nt)
			for j in range(nu):
				var u0 := 2.0 * float(j) / float(nu) - 1.0
				var u1 := 2.0 * float(j + 1) / float(nu) - 1.0
				var p := [put.call(u0, t0), put.call(u0, t1), put.call(u1, t1), put.call(u1, t0)]
				var uv := [Vector2(u0 * ln * 0.5 * (1.0 - t0) / 1.6, t0 * r * 0.6), Vector2(u0 * ln * 0.5 * (1.0 - t1) / 1.6, t1 * r * 0.6), Vector2(u1 * ln * 0.5 * (1.0 - t1) / 1.6, t1 * r * 0.6), Vector2(u1 * ln * 0.5 * (1.0 - t0) / 1.6, t0 * r * 0.6)]
				var o := [0, 1, 2, 0, 2, 3]
				if _upside_down(p):
					o = [0, 2, 1, 0, 3, 2]
				for k in o:
					st.set_uv(uv[k])
					st.add_vertex(p[k])
		for j in range(nu):
			var e0: Vector3 = put.call(2.0 * float(j) / float(nu) - 1.0, 0.0)
			var e1: Vector3 = put.call(2.0 * float(j + 1) / float(nu) - 1.0, 0.0)
			trim.quad(e0, e1, e1 - Vector3(0, 0.2, 0), e0 - Vector3(0, 0.2, 0), c0 + c1)
		var pts := PackedVector3Array()
		for i in range(nt + 1):
			pts.append((put.call(-1.0, lerpf(0.97, 0.01, float(i) / float(nt))) as Vector3) - Vector3(0, 0.06, 0))
		trim.bar(pts, 0.26, 0.32)
	st.generate_normals()
	return _keep(key, [st.commit(), trim.done()])

# ---------------------------------------------------------------------------
# Buildings
# ---------------------------------------------------------------------------
static func _cover(k: GrandModels.Kit, at: Vector3, r: Dictionary, white: bool, ridge: bool = true, gable: String = "red") -> void:
	k.add(r["tile"], at, mat("tile"))
	k.add(r["edge"], at, mat("dark"))
	if r.has("hips"):
		k.add(r["hips"], at, mat("lime" if white else "dark"))
	if r.has("main") and ridge:
		k.add(r["main"], at, mat("lime" if white else "dark"))
		if r.has("heads"):
			k.add(r["heads"], at, mat("dark"))
	if r.has("under"):
		k.add(r["under"], at, mat("rafters"))
	if r.has("gable"):
		k.add(r["gable"], at, mat(gable))

# Columns at a set of points, in one piece
static func columns(pts: PackedVector3Array, h: float, r: float, n: int) -> ArrayMesh:
	var key := "c%d|%.2f|%.2f|%d" % [hash(pts), h, r, n]
	if _shapes.has(key):
		return _shapes[key]
	var q := Shape.new()
	for p in pts:
		q.tube(p, r, r * (0.92 if n > 4 else 1.0), h, n)
	return _keep(key, q.done())

static func _stand(k: GrandModels.Kit, pts: PackedVector3Array, y: float, h: float, r: float, mt: Material, n: int = 8) -> void:
	if y >= k.cut:
		return
	if k.lite:
		n = 4
	k.add(columns(pts, h, r if n > 4 else r * 1.25, n), Vector3(0, y, 0), mt, Vector3.ZERO, Vector3(1, clampf((k.cut - y) / h, 0.05, 1.0), 1))

static func _posts(k: GrandModels.Kit, ln: float, dp: float, y: float, h: float, nx: int, nz: int, r: float, mt: Material) -> void:
	var pts := PackedVector3Array()
	for i in range(nx + 1):
		for s in [-0.5, 0.5]:
			pts.append(Vector3(ln * (float(i) / float(nx) - 0.5), 0, s * dp))
	for i in range(1, nz):
		for s in [-0.5, 0.5]:
			pts.append(Vector3(s * ln, 0, dp * (float(i) / float(nz) - 0.5)))
	_stand(k, pts, y, h, r, mt, 8 if r > 0.3 else 6)

# Puts what follows into its own turned frame; returns the old one
static func _frame(k: GrandModels.Kit, at: Vector3, yaw: float) -> Node3D:
	var old := k.root
	var g := Node3D.new()
	old.add_child(g)
	g.position = Vector3(at.x, 0, at.z)
	g.rotation.y = yaw
	k.root = g
	return old

# A timber building. o: nx, nz bays; h height of the columns; eave overhang; kind and rise of the roof; up: [length, depth, height]
# of an upper storey; plinth; open: no walls; white: plastered ridges; ridge: false on the quarters of king and queen;
# sign: the name board
static func _hall(k: GrandModels.Kit, c: Vector3, ln: float, dp: float, o: Dictionary, yaw: float = 0.0) -> void:
	var old := _frame(k, c, yaw)
	var h: float = o["h"]
	var nx: int = o["nx"]
	var nz: int = o["nz"]
	var ov: float = o.get("eave", 2.5)
	var ph: float = o.get("plinth", 0.9)
	var white: bool = o.get("white", false)
	var sc := clampf(h / 6.0, 0.55, 1.0)
	var y := c.y
	var fine := 0 if k.lite else (2 if dp > 7.5 and bool(o.get("sign", "") != "") else 1)
	if ph > 0.0:
		k.add(block(Vector3(ln + 2.6, ph, dp + 2.6), 4.0), Vector3(0, y, 0), mat("ashlar"))
		if ph > 0.6 and not (k.lite and yaw != 0.0):
			for s in range(2):
				k.box(Vector3(0, y + ph * (0.17 + 0.33 * float(s)), dp * 0.5 + 2.2 - 0.5 * float(s)), Vector3(ln / float(nx) * 1.4, ph * 0.33, 0.6), mat("granite"))
	y += ph
	if not k.lite or o.has("sign"):      # the pictures of the doors have their own frames
		_posts(k, ln, dp, y, h, nx, nz, 0.40 * sc, mat("red"))
	if not bool(o.get("open", false)):
		k.add(ring(ln - 0.3, dp - 0.3, h, 0.0, nx, nz), Vector3(0, y, 0), mat("door"), Vector3.ZERO, Vector3.ONE, y + h * 0.4)
	y += h
	var size := Vector2(ln, dp)
	var bh := 1.5 * sc
	var ot := 1.1 * sc
	k.add(ring(ln + 0.3, dp + 0.3, bh, ot, nx, nz), Vector3(0, y - 0.25, 0), mat("painted"))
	y += bh - 0.25
	if o.has("up"):
		var u: Array = o["up"]
		var top := Vector2(u[0], u[1])
		var r := roof(ln + ov * 2.0, dp + ov * 2.0, o["skirt"], 3, size + Vector2.ONE * (0.3 + ot * 2.0), top - Vector2.ONE * 0.2, fine)
		y -= float(r["in"])
		_cover(k, Vector3(0, y, 0), r, white)
		y += float(o["skirt"]) - 0.25
		_posts(k, top.x, top.y, y, u[2], nx, nz, 0.30 * sc, mat("red"))
		k.add(ring(top.x - 0.2, top.y - 0.2, u[2], 0.0, nx, nz), Vector3(0, y, 0), mat("window"), Vector3.ZERO, Vector3.ONE, y + float(u[2]) * 0.4)
		if o.has("sign"):
			_sign(k, o["sign"], Vector3(0, y + 0.85 * sc, top.y * 0.5 + ov * 0.52), sc)
		y += float(u[2])
		size = top
		k.add(ring(top.x + 0.3, top.y + 0.3, bh, ot, nx, nz), Vector3(0, y - 0.2, 0), mat("painted"))
		y += bh - 0.2
	elif o.has("sign"):
		_sign(k, o["sign"], Vector3(0, y - bh - 0.35 * sc, dp * 0.5 + ov * 0.60), sc)
	var ov2: float = ov * (0.92 if o.has("up") else 1.0)
	var r2 := roof(size.x + ov2 * 2.0, size.y + ov2 * 2.0, o["rise"], o["kind"] if not (k.lite and o.has("aside")) else 0, size + Vector2.ONE * (0.3 + ot * 2.0), Vector2.ZERO, fine)
	_cover(k, Vector3(0, y - float(r2["in"]), 0), r2, white, o.get("ridge", true))
	k.root = old

# Name board: gold on black
static func _sign(k: GrandModels.Kit, text: String, at: Vector3, sc: float) -> void:
	if at.y > k.done:
		return
	var w := 1.15 * float(text.length()) * sc + 0.7
	var tilt := Vector3(0.14, 0, 0)
	k.add(BuildingBuilder.unit_box(), at, mat("red"), tilt, Vector3(w + 0.4, 1.45 * sc + 0.3, 0.16))
	k.add(BuildingBuilder.unit_box(), at + Vector3(0, 0, 0.08), mat("dark"), tilt, Vector3(w, 1.45 * sc, 0.16))
	if k.B.no_labels:
		return
	var lb := Label3D.new()
	lb.text = text
	lb.font_size = 96
	lb.pixel_size = 0.0112 * sc
	lb.modulate = Color(1.0, 0.80, 0.36)
	lb.outline_size = 0
	lb.position = at + Vector3(0, 0, 0.20)
	lb.rotation = tilt
	lb.visibility_range_end = 420.0
	k.root.add_child(lb)

# 회랑 from a to b, open towards its left hand side: plinth, outer wall, columns, a long gabled roof
static func _corridor(k: GrandModels.Kit, a: Vector3, b: Vector3) -> void:
	var ln := a.distance_to(b)
	var dir := (b - a) / ln
	var old := _frame(k, (a + b) * 0.5, atan2(-dir.z, dir.x) + PI)
	var n := maxi(2, int(round(ln / (3.7 if not k.lite else 7.4))))
	k.add(block(Vector3(ln, 0.7, 6.8), 4.0), Vector3(0, a.y, 0), mat("ashlar"))
	var y := a.y + 0.7
	var q := ring(ln, 0.36, 3.7, 0.0, int(round(ln / 3.7)), 1)
	k.add(q, Vector3(0, y, -2.7), mat("corridor"), Vector3.ZERO, Vector3.ONE, y + 1.5)
	var pts := PackedVector3Array()
	for i in range(n + 1):
		for z in ([2.6, -0.1] if not k.lite else [2.6]):
			pts.append(Vector3(ln * (float(i) / float(n) - 0.5), 0, z))
	_stand(k, pts, y, 3.7, 0.24, mat("red"), 4)
	k.add(ring(ln, 0.36, 0.95, 0.0, int(round(ln / 3.7)), 1), Vector3(0, y + 3.0, 2.6), mat("painted"))
	var r := roof(ln + 0.6, 9.2, 3.3, 0, Vector2(ln, 6.0), Vector2.ZERO, 0 if k.lite else 1)
	_cover(k, Vector3(0, y + 3.6, 0), r, false, true, "lime")
	k.root = old

# 담장: dressed stone under a tiled coping, along x or z
static func _wall(k: GrandModels.Kit, a: Vector3, b: Vector3, h: float, th: float) -> void:
	var ln := a.distance_to(b)
	if ln < 0.5:
		return
	var old := _frame(k, (a + b) * 0.5, 0.0 if absf(b.x - a.x) > absf(b.z - a.z) else PI * 0.5)
	k.add(block(Vector3(ln, h, th), 3.2), Vector3(0, a.y, 0), mat("wall"))
	var r := roof(ln, th + 1.1, 0.62, 0, Vector2(ln, th), Vector2.ZERO, 0)
	k.add(r["tile"], Vector3(0, a.y + h, 0), mat("tile"))
	k.add(r["edge"], Vector3(0, a.y + h, 0), mat("dark"))
	k.add(r["main"], Vector3(0, a.y + h, 0), mat("dark"))
	k.root = old

# Stone balustrade from a to b
static func balustrade(ln: float, h: float, lite: bool) -> ArrayMesh:
	var key := "l%.2f|%.2f|%s" % [ln, h, lite]
	if _shapes.has(key):
		return _shapes[key]
	var q := Shape.new()
	var n := maxi(1, int(round(ln / (2.3 if not lite else 6.0))))
	for i in range(n + 1):
		q.tube(Vector3(ln * (float(i) / float(n) - 0.5), 0, 0), 0.19, 0.19, h * 1.12, 4, not lite)
	for e in ([[0.76, 0.20], [0.23, 0.14]] if not lite else [[0.72, 0.24]]):
		q.bar(PackedVector3Array([Vector3(-ln * 0.5, h * e[0], 0), Vector3(ln * 0.5, h * e[0], 0)]), e[1], e[1], false)
	return _keep(key, q.done())

static func _rail(k: GrandModels.Kit, a: Vector3, b: Vector3, h: float = 1.0, mt: Material = null) -> void:
	var ln := a.distance_to(b)
	if ln < 0.6:
		return
	k.add(balustrade(ln, h, k.lite), (a + b) * 0.5, mt if mt != null else mat("granite"), Vector3(0, atan2(-(b.z - a.z), b.x - a.x), 0))

# Steps from the foot `at` up along dir
static func _stairs(k: GrandModels.Kit, at: Vector3, dir: Vector3, width: float, h: float) -> void:
	var n := maxi(2, int(h / 0.34)) if not k.lite else 3
	for i in range(n):
		var y := h * float(i + 1) / float(n)
		var c := at + dir * (0.42 * float(n - 1 - i) * -1.0)
		k.box(Vector3(c.x, at.y + y * 0.5, c.z), Vector3(width if absf(dir.z) > 0.5 else 0.6, y, 0.6 if absf(dir.z) > 0.5 else width), mat("granite"))

# A terrace with its balustrade, stairs on all sides (the wide one to the south)
static func _terrace(k: GrandModels.Kit, c: Vector3, s: Vector3, front: float) -> void:
	k.add(block(s, 4.0), c, mat("ashlar"))
	var y := c.y + s.y
	k.box(Vector3(c.x, y + 0.02, c.z), Vector3(s.x + 0.5, 0.22, s.z + 0.5), mat("granite"))
	y += 0.12
	var x := s.x * 0.5 - 0.1
	var z := s.z * 0.5 - 0.1
	for sx in [-1.0, 1.0]:
		_rail(k, Vector3(sx * front * 0.5, y, c.z + z), Vector3(sx * x, y, c.z + z))
		_rail(k, Vector3(sx * 2.2, y, c.z - z), Vector3(sx * x, y, c.z - z))
		for q in [-1.0, 1.0]:
			_rail(k, Vector3(sx * x, y, c.z + q * 2.2), Vector3(sx * x, y, c.z + q * z))
		_stairs(k, Vector3(sx * (x + 0.5), c.y, c.z), Vector3(-sx, 0, 0), 4.0, s.y)
	_stairs(k, Vector3(0, c.y, c.z + z + 0.5), Vector3(0, 0, -1), front - 0.6, s.y)
	_stairs(k, Vector3(0, c.y, c.z - z - 0.5), Vector3(0, 0, 1), 4.0, s.y)
	# 답도: the carved ramp the king was carried over
	k.beam(Vector3(0, c.y + 0.25, c.z + z + 0.6 + s.y * 1.25), Vector3(0, y + 0.05, c.z + z + 0.3), 0.5, mat("road"))
	if not k.lite:
		for sx in [-1.0, 1.0]:
			k.beam(Vector3(sx * 0.5, c.y + 0.25, c.z + z + 0.6 + s.y * 1.25), Vector3(sx * 0.5, y + 0.05, c.z + z + 0.3), 0.5, mat("road"))
			for e in [Vector3(sx * front * 0.5, y, c.z + z), Vector3(sx * x, y, c.z + z), Vector3(sx * x, y, c.z - z)]:
				_beast(k, e + Vector3(0, 1.1, 0), 0.42)       # guardian animals on the corner posts

# 해태 and the smaller guardian animals: sitting, chest out, looking along +z
static func beast(fine: bool) -> ArrayMesh:
	var key := "beast%s" % fine
	if _shapes.has(key):
		return _shapes[key]
	var q := Shape.new()
	var n := 10 if fine else 6
	var m := 6 if fine else 4
	q.ball(Vector3(0, 0.80, -0.50), Vector3(0.86, 0.85, 0.95), n, m)          # haunches, chest, head
	q.ball(Vector3(0, 1.40, 0.12), Vector3(0.70, 0.95, 0.70), n, m)
	q.ball(Vector3(0, 2.38, 0.42), Vector3(0.74, 0.62, 0.68), n, m)
	if fine:
		q.box(Vector3(0, 2.14, 1.00), Vector3(0.86, 0.34, 0.50))              # wide jaws, nose, bulging eyes
		q.box(Vector3(0, 2.42, 1.02), Vector3(0.70, 0.18, 0.40))
		q.ball(Vector3(0, 1.45, -1.25), Vector3(0.30, 0.55, 0.30), 6, 4)      # tail
		for s in [-1.0, 1.0]:
			q.tube(Vector3(s * 0.40, 0, 0.62), 0.27, 0.22, 1.45, 7)
			q.box(Vector3(s * 0.42, 0.14, 0.84), Vector3(0.50, 0.28, 0.60))
			q.box(Vector3(s * 0.72, 0.16, 0.10), Vector3(0.46, 0.32, 0.95))
			q.ball(Vector3(s * 0.33, 2.70, 0.92), Vector3(0.17, 0.17, 0.17), 6, 4)
			q.ball(Vector3(s * 0.62, 2.86, 0.30), Vector3(0.20, 0.26, 0.20), 6, 4)
			for i in range(3):                                                # curls of the mane
				q.ball(Vector3(s * (0.66 - 0.10 * float(i)), 2.42 - 0.42 * float(i), -0.06), Vector3(0.26, 0.26, 0.26), 6, 4)
	return _keep(key, q.done())

static func _beast(k: GrandModels.Kit, at: Vector3, s: float) -> void:
	if at.y < k.done:
		k.add(beast(s > 0.7 and not k.lite), at, mat("granite"), Vector3.ZERO, Vector3.ONE * s)

# ---------------------------------------------------------------------------
# Trees and people
# ---------------------------------------------------------------------------
static func _leaves(k: GrandModels.Kit, kind: String) -> Material:
	if not k.B.leaf_cards:
		return GrandModels.mat("jungle") if kind == "pine" else (k.B.mat_cherry if kind == "cherry" else k.B.mat_street_tree_fol)
	if kind == "leafy":
		return k.B.mat_leaf_street
	if not _mats.has("leaf_" + kind):
		_mats["leaf_" + kind] = BuildingBuilder._leaf_mat(Color(0.30, 0.45, 0.22), true, false) if kind == "pine" else BuildingBuilder._leaf_mat(Color(0.96, 0.72, 0.79), false, true)
	return _mats["leaf_" + kind]

static func _crown(k: GrandModels.Kit, at: Vector3, r: float, h: float, kind: String) -> void:
	if k.B.leaf_cards:
		k.add(DetailMeshes.crown("bush" if kind == "pine" else "round", 1.0, 1.7), at, _leaves(k, kind), Vector3(0, at.x * 1.7 + at.z, 0), Vector3(r, h / 1.7, r))
	else:
		var key := "crown%s" % k.lite
		if not _shapes.has(key):
			var q := Shape.new()
			q.ball(Vector3.ZERO, Vector3.ONE, 6 if k.lite else 9, 4 if k.lite else 6)
			_keep(key, q.done())
		k.add(_shapes[key], at, _leaves(k, kind), Vector3.ZERO, Vector3(r, h * 0.5, r))

# 소나무: a leaning red trunk under flat clouds of needles
static func _pine(k: GrandModels.Kit, at: Vector3, s: float) -> void:
	if k.done < 8.0:
		return
	var a := at.x * 0.7 + at.z * 1.3
	var lean := Vector3(cos(a), 0, sin(a)) * 0.9 * s
	var knee := at + Vector3(0, 3.0 * s, 0) + lean
	var tip := at + Vector3(0, 6.2 * s, 0) + lean * 0.5
	var bark: Material = k.B.mat_trunk if k.lite else mat("bark")
	k.beam(at, knee, 0.46 * s, bark)
	_crown(k, tip + Vector3(0, 0.5 * s, 0), 2.5 * s, 2.3 * s, "pine")
	if k.lite:
		return
	k.beam(knee, tip, 0.32 * s, bark)
	_crown(k, knee + Vector3(0, 1.5 * s, 0) + lean * 1.5, 1.9 * s, 1.5 * s, "pine")
	_crown(k, knee + Vector3(0, 2.3 * s, 0) - lean * 1.7, 1.7 * s, 1.4 * s, "pine")

static func _tree(k: GrandModels.Kit, at: Vector3, s: float, kind: String) -> void:
	if k.done < 8.0:
		return
	k.beam(at, at + Vector3(0, 3.0 * s, 0), 0.40 * s, k.B.mat_trunk)
	_crown(k, at + Vector3(0, 4.4 * s, 0), 2.7 * s, 4.2 * s, kind)

# Someone standing there: a guard in robe and brimmed hat (hat = 1) or a visitor in hanbok
static func _person(q: Shape, at: Vector3, robe: Color, top: Color, hat: int) -> void:
	q.st.set_color(robe)
	q.tube(at, 0.44 if hat == 0 else 0.34, 0.17, 1.12, 8)
	q.st.set_color(top)
	q.tube(at + Vector3(0, 1.04, 0), 0.20, 0.15, 0.44, 6, true)
	q.box(at + Vector3(0, 1.22, 0.06), Vector3(0.66, 0.17, 0.22))
	q.st.set_color(Color(0.86, 0.70, 0.58))
	q.ball(at + Vector3(0, 1.62, 0), Vector3(0.14, 0.16, 0.14), 6, 4)
	q.st.set_color(Color(0.10, 0.09, 0.09))
	if hat == 1:
		q.tube(at + Vector3(0, 1.72, 0), 0.38, 0.34, 0.05, 8, true)
		q.tube(at + Vector3(0, 1.76, 0), 0.16, 0.12, 0.20, 6, true)
	else:
		q.ball(at + Vector3(0, 1.68, -0.05), Vector3(0.15, 0.13, 0.15), 6, 4)

# 수문장: the banners of the five directions and the guard at the gate
static func guard() -> ArrayMesh:
	if _shapes.has("guard"):
		return _shapes["guard"]
	var q := Shape.new()
	var cols := [Color(0.16, 0.34, 0.62), Color(0.90, 0.72, 0.22), Color(0.88, 0.87, 0.84), Color(0.70, 0.14, 0.11), Color(0.13, 0.13, 0.16)]
	for i in range(5):
		for s in [-1.0, 1.0]:
			var at := Vector3(s * (20.0 + 3.4 * float(i)), G, 83.0)
			q.st.set_color(Color(0.20, 0.13, 0.10))
			q.tube(at, 0.08, 0.06, 7.2, 5)
			q.st.set_color(Color(0.93, 0.73, 0.32))
			q.tube(at + Vector3(0, 7.2, 0), 0.14, 0.0, 0.5, 5)
			q.st.set_color(cols[i])
			q.box(at + Vector3(0.78, 5.6, 0), Vector3(1.4, 2.5, 0.05))
			q.st.set_color(cols[(i + 3) % 5])
			q.box(at + Vector3(1.55, 5.6, 0), Vector3(0.18, 2.5, 0.06))
	for e in [[-11.0, 82.0, 0], [11.0, 82.0, 0], [-5.2, 81.6, 0], [5.2, 81.6, 0], [-19.0, 85.5, 1], [-22.0, 85.5, 1], [-25.0, 85.5, 1], [19.0, 85.5, 1], [22.0, 85.5, 1], [25.0, 85.5, 1]]:
		_person(q, Vector3(e[0], G + (0.8 if absf(e[0]) < 9.0 else 0.0), e[1]), Color(0.62, 0.12, 0.10) if e[2] == 0 else Color(0.15, 0.27, 0.52), Color(0.16, 0.20, 0.34) if e[2] == 0 else Color(0.55, 0.14, 0.12), 1)
	return _keep("guard", q.done())

# Visitors, many of them in hired hanbok
static func visitors() -> ArrayMesh:
	if _shapes.has("visitors"):
		return _shapes["visitors"]
	var q := Shape.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var skirts := [Color(0.85, 0.32, 0.42), Color(0.30, 0.42, 0.74), Color(0.93, 0.80, 0.48), Color(0.42, 0.66, 0.58), Color(0.66, 0.46, 0.74), Color(0.90, 0.56, 0.44), Color(0.24, 0.30, 0.46)]
	var tops := [Color(0.95, 0.94, 0.90), Color(0.96, 0.86, 0.62), Color(0.88, 0.62, 0.68), Color(0.62, 0.78, 0.82)]
	# where they stroll: centre, half width, half depth, how many
	for e in [[0.0, 88.0, 7.0, 3.0, 7], [0.0, 68.0, 9.0, 3.0, 5], [0.0, 10.0, 24.0, 9.0, 14], [-27.0, -20.0, 1.6, 14.0, 4], [27.0, -20.0, 1.6, 14.0, 4], [-53.0, 4.5, 14.0, 2.0, 6], [48.0, -48.0, 9.0, 2.0, 5]]:
		for i in range(int(e[4])):
			var at := Vector3(float(e[0]) + rng.randf_range(-1.0, 1.0) * float(e[2]), G + (0.86 if e[1] == 88.0 else 0.06), float(e[1]) + rng.randf_range(-1.0, 1.0) * float(e[3]))
			for j in range(rng.randi_range(1, 2)):
				_person(q, at + Vector3(0.95 * float(j), 0, 0.2 * float(j)), skirts[rng.randi() % skirts.size()], tops[rng.randi() % tops.size()], 0)
	return _keep("visitors", q.done())

static func _lantern(k: GrandModels.Kit, at: Vector3) -> void:
	if k.done < 8.0:
		return
	k.box(at + Vector3(0, 0.9, 0), Vector3(0.10, 1.8, 0.10), mat("dark"))
	k.box(at + Vector3(0, 1.75, 0), Vector3(0.44, 0.62, 0.44), GrandModels.mat("warm"))
	k.box(at + Vector3(0, 2.12, 0), Vector3(0.56, 0.12, 0.56), mat("red"))

# ---------------------------------------------------------------------------
# The palace: lot 150 x 190, the street in front (+z)
# ---------------------------------------------------------------------------
static func build(k: GrandModels.Kit, w: float, d: float) -> void:
	k.raw = "timber"
	for m in ["ashlar", "granite", "wall", "flags", "road", "earth", "pond"]:
		k.ready[mat(m)] = true
	k.ready[k.B.mat_paving] = true
	k.box(Vector3(0, 0.27, 0), Vector3(w, 0.16, d), k.B.mat_lawn)
	_grounds(k)
	_front_gate(k)
	_axis(k)
	_throne_hall(k)
	_quarters(k)
	_banquet_pavilion(k)
	_garden_pavilion(k)
	_east_and_west(k)
	_outer_walls(k)
	_planting(k)

static func _grounds(k: GrandModels.Kit) -> void:
	k.box(Vector3(0, 0.40, 87.4), Vector3(150, 0.10, 14.8), k.B.mat_paving)                    # the square in front
	k.box(Vector3(0, 0.36, -10.0), Vector3(145, 0.14, 168), mat("earth"))
	for e in [[-53.0, 53.0, 33.0, 32.0], [53.0, 53.0, 33.0, 32.0], [53.0, 21.0, 33.0, 26.0], [-53.0, -72.0, 34.0, 38.0], [54.0, -68.0, 37.0, 48.0], [-54.0, -26.0, 40.0, 50.0]]:
		k.box(Vector3(e[0], 0.46, e[1]), Vector3(e[2], 0.20, e[3]), k.B.mat_lawn if k.done > 8.0 else mat("earth"))
	k.add(block(Vector3(60, 0.16, 63), 10.0), Vector3(0, G - 0.04, -10.5), mat("flags"))        # 조정, paved with rough slabs
	k.add(block(Vector3(60, 0.16, 18), 10.0), Vector3(0, G - 0.04, 38.0), mat("flags"))
	k.add(block(Vector3(20, 0.16, 27), 10.0), Vector3(0, G - 0.04, 67.4), mat("flags"))
	# 삼도: the king's road, higher in the middle
	for e in [[62.0, 11.0], [38.0, 16.0], [8.0, 25.0]]:
		k.box(Vector3(0, G + 0.10, e[0]), Vector3(7.4, 0.14, e[1]), mat("granite"))
		k.box(Vector3(0, G + 0.17, e[0]), Vector3(2.6, 0.24, e[1]), mat("road"))
	# 품계석: where the officials stood by rank
	var n := 9 if not k.lite else 5
	for i in range(n):
		for s in [-1.0, 1.0]:
			k.box(Vector3(s * 6.4, G + 0.55, 17.0 - 17.0 * float(i) / float(n - 1)), Vector3(0.45, 1.1, 0.30), mat("granite"))

static func _front_gate(k: GrandModels.Kit) -> void:
	# 월대 in front of the gate
	k.add(block(Vector3(19, 0.8, 11.6), 4.0), Vector3(0, G, 86.4), mat("ashlar"))
	k.box(Vector3(0, G + 0.86, 86.4), Vector3(5.4, 0.16, 11.4), mat("road"))
	for s in [-1.0, 1.0]:
		_rail(k, Vector3(s * 9.3, G + 0.8, 80.8), Vector3(s * 9.3, G + 0.8, 92.0))
		k.box(Vector3(s * 15.0, G + 0.9, 88.5), Vector3(2.8, 1.8, 3.8), mat("granite"))
		_beast(k, Vector3(s * 15.0, G + 1.8, 88.3), 1.15)
	_stairs(k, Vector3(0, G, 92.6), Vector3(0, 0, -1), 17.0, 0.8)
	var b := gate_base(35.0, 8.2, 13.0, [[-9.2, 2.0, 2.7], [0.0, 2.6, 3.3], [9.2, 2.0, 2.7]], k.lite)
	k.add(b[0], Vector3(0, G, 74.0), mat("ashlar"))
	k.add(b[1], Vector3(0, G, 74.0), mat("granite"))
	var y := G + 8.2
	k.box(Vector3(0, y + 0.15, 74.0), Vector3(34.6, 0.45, 13.4), mat("granite"))
	for s in [-1.0, 1.0]:          # 여장
		k.add(block(Vector3(34.0, 1.15, 0.5), 3.0), Vector3(0, y + 0.35, 74.0 + s * 6.3), mat("wall"))
		k.add(block(Vector3(0.5, 1.15, 12.4), 3.0), Vector3(s * 16.8, y + 0.35, 74.0), mat("wall"))
	_hall(k, Vector3(0, y + 0.35, 74.0), 24.0, 7.6, {"nx": 5, "nz": 2, "h": 3.4, "eave": 2.9, "plinth": 0.3, "skirt": 2.2, "up": [19.0, 4.6, 1.9], "kind": 2, "rise": 4.4, "white": true, "sign": "광화문"})
	if not k.lite and k.done > 12.0:
		k.add(guard(), Vector3.ZERO, mat("folk"), Vector3.ZERO, Vector3.ONE, 0.0)
	if not k.lite and k.done == INF:
		k.add(visitors(), Vector3.ZERO, mat("folk"), Vector3.ZERO, Vector3.ONE, 0.0)

static func _axis(k: GrandModels.Kit) -> void:
	_hall(k, Vector3(0, G, 50.0), 21.0, 8.0, {"nx": 3, "nz": 2, "h": 4.6, "eave": 2.9, "plinth": 1.0, "skirt": 2.2, "up": [16.4, 4.8, 1.9], "kind": 2, "rise": 4.2, "white": true, "sign": "흥례문"})
	_hall(k, Vector3(0, G, 26.0), 17.4, 7.8, {"nx": 3, "nz": 2, "h": 4.4, "eave": 2.9, "plinth": 1.2, "skirt": 2.1, "up": [13.0, 4.6, 1.8], "kind": 2, "rise": 4.0, "white": true, "sign": "근정문"})
	for s in [-1.0, 1.0]:
		if s > 0.0:                # every corridor opens to the court on its left
			_corridor(k, Vector3(11.8, G, 50.0), Vector3(36.0, G, 50.0))
			_corridor(k, Vector3(36.0, G, 26.0), Vector3(10.0, G, 26.0))
			_corridor(k, Vector3(33.0, G, 47.0), Vector3(33.0, G, -48.0))
		else:
			_corridor(k, Vector3(-36.0, G, 50.0), Vector3(-11.8, G, 50.0))
			_corridor(k, Vector3(-10.0, G, 26.0), Vector3(-36.0, G, 26.0))
			_corridor(k, Vector3(-33.0, G, -48.0), Vector3(-33.0, G, 47.0))
	_corridor(k, Vector3(36.0, G, -48.0), Vector3(-36.0, G, -48.0))
	# 금천 and 영제교
	k.box(Vector3(0, G + 0.08, 38.0), Vector3(59.0, 0.10, 4.6), mat("pond"))
	for s in [-1.0, 1.0]:
		k.box(Vector3(0, G + 0.20, 38.0 + s * 2.6), Vector3(59.0, 0.44, 0.6), mat("granite"))
		_rail(k, Vector3(s * 4.0, G + 0.75, 34.6), Vector3(s * 4.0, G + 0.75, 41.4))
	k.box(Vector3(0, G + 0.55, 38.0), Vector3(8.4, 0.5, 7.4), mat("granite"))
	for s in [-1.0, 1.0]:
		k.box(Vector3(0, G + 0.35, 38.0 + s * 4.1), Vector3(8.4, 0.4, 0.9), mat("granite"))
		if not k.lite:
			for q in [-1.0, 1.0]:
				_beast(k, Vector3(q * 9.0, G + 0.40, 38.0 + s * 2.6), 0.5)

static func _throne_hall(k: GrandModels.Kit) -> void:
	var z := -22.0
	_terrace(k, Vector3(0, G + 0.04, z), Vector3(47, 1.6, 37), 12.0)
	_terrace(k, Vector3(0, G + 1.72, z), Vector3(39, 1.6, 29), 10.0)
	_hall(k, Vector3(0, G + 3.44, z), 29.0, 19.0, {"nx": 5, "nz": 5, "h": 6.2, "eave": 4.1, "plinth": 0.8, "skirt": 3.6, "up": [23.4, 13.4, 2.4], "kind": 1, "rise": 8.4, "white": true, "sign": "근정전"})
	for s in [-1.0, 1.0]:          # bronze incense burners
		k.cyl(Vector3(s * 16.6, G + 3.5, z + 12.4), 0.75, 0.5, 1.1, mat("dark"), 10)
		if not k.lite:
			for i in range(6):
				_lantern(k, Vector3(s * 4.6, G + 0.1, 17.0 - 3.4 * float(i)))

static func _quarters(k: GrandModels.Kit) -> void:
	_hall(k, Vector3(0, G, -57.5), 16.0, 9.0, {"nx": 5, "nz": 3, "h": 3.9, "eave": 2.6, "plinth": 1.0, "kind": 1, "rise": 4.8, "white": true, "sign": "사정전"})
	_hall(k, Vector3(0, G, -71.5), 25.0, 9.0, {"nx": 9, "nz": 3, "h": 3.5, "eave": 2.5, "plinth": 1.1, "kind": 1, "rise": 4.4, "ridge": false})
	_hall(k, Vector3(0, G, -84.0), 20.0, 7.4, {"nx": 7, "nz": 3, "h": 3.3, "eave": 2.3, "plinth": 0.9, "kind": 1, "rise": 3.8, "ridge": false})
	for s in [-1.0, 1.0]:
		_hall(k, Vector3(s * 19.5, G, -58.0), 9.4, 6.4, {"nx": 3, "nz": 2, "h": 3.1, "eave": 2.0, "plinth": 0.7, "kind": 1, "rise": 3.2, "aside": true})
		_hall(k, Vector3(s * 22.5, G, -73.0), 11.0, 6.2, {"nx": 4, "nz": 2, "h": 3.0, "eave": 2.0, "plinth": 0.7, "kind": 1, "rise": 3.1, "aside": true}, -s * PI * 0.5)
		_wall(k, Vector3(s * 31.0, G, -53.0), Vector3(s * 31.0, G, -91.0), 2.3, 0.7)
		_wall(k, Vector3(s * 6.0, G, -64.8), Vector3(s * 31.0, G, -64.8), 2.1, 0.6)
	# 아미산: flower terraces behind the queen's hall with hexagonal brick chimneys
	for i in range(2):
		k.box(Vector3(0, G + 0.35 + 0.6 * float(i), -90.6 - 0.9 * float(i)), Vector3(26.0, 0.7, 2.6), mat("granite"))
	for x in [-8.0, -2.7, 2.7, 8.0]:
		k.cyl(Vector3(x, G + 1.2, -91.2), 0.72, 0.78, 2.5, mat("brick"), 6)
		k.cyl(Vector3(x, G + 3.7, -91.2), 0.20, 1.10, 0.7, mat("dark"), 6)
		if not k.lite and k.done > 8.0:
			k.ball(Vector3(x + 2.6, G + 1.4, -91.0), 0.65, GrandModels.mat("bloom"), 0.7)

# 경회루: the banquet pavilion on 48 stone pillars in its square pond
static func _banquet_pavilion(k: GrandModels.Kit) -> void:
	var c := Vector3(-54.0, 0, -26.0)
	_basin(k, c, 36.0, 46.0)
	var p := Vector3(-51.4, 0, -26.0)
	k.add(block(Vector3(27.0, 1.5, 21.4), 4.0), Vector3(p.x, G, p.z), mat("ashlar"))
	k.box(Vector3(p.x, G + 1.56, p.z), Vector3(27.4, 0.2, 21.8), mat("granite"))
	for s in [-1.0, 1.0]:
		_rail(k, Vector3(p.x - 13.4, G + 1.6, p.z + s * 10.5), Vector3(p.x + 13.4, G + 1.6, p.z + s * 10.5))
	_rail(k, Vector3(p.x - 13.4, G + 1.6, p.z - 10.5), Vector3(p.x - 13.4, G + 1.6, p.z + 10.5))
	for z in [-7.2, 0.0, 7.2]:     # three bridges to the east bank
		k.box(Vector3(-36.6, G + 1.05, p.z + z), Vector3(4.6, 0.5, 3.4 if z != 0.0 else 4.6), mat("granite"))
		for s in [-1.0, 1.0]:
			_rail(k, Vector3(-38.6, G + 1.3, p.z + z + s * (1.5 if z != 0.0 else 2.1)), Vector3(-34.6, G + 1.3, p.z + z + s * (1.5 if z != 0.0 else 2.1)), 0.8)
	var ln := 22.4
	var dp := 16.4
	var y := G + 1.66
	var square := PackedVector3Array()          # square pillars outside, round ones inside
	var round_ones := PackedVector3Array()
	for i in range(8):
		for j in range(6):
			var at := Vector3(p.x + ln * (float(i) / 7.0 - 0.5), 0, p.z + dp * (float(j) / 5.0 - 0.5))
			if i in [0, 7] or j in [0, 5]:
				square.append(at)
			else:
				round_ones.append(at)
	_stand(k, square, y, 4.4, 0.50, mat("granite"), 4)
	if not k.lite:
		_stand(k, round_ones, y, 4.4, 0.42, mat("granite"), 8)
	y += 4.4
	k.add(ring(ln + 0.9, dp + 0.9, 0.9, 0.35, 7, 5), Vector3(p.x, y - 0.55, p.z), mat("painted"))
	k.box(Vector3(p.x, y + 0.45, p.z), Vector3(ln + 2.0, 0.30, dp + 2.0), mat("red"))
	y += 0.60
	for s in [-1.0, 1.0]:
		_rail(k, Vector3(p.x - ln * 0.5 - 0.7, y, p.z + s * (dp * 0.5 + 0.7)), Vector3(p.x + ln * 0.5 + 0.7, y, p.z + s * (dp * 0.5 + 0.7)), 0.95, mat("red"))
		_rail(k, Vector3(p.x + s * (ln * 0.5 + 0.7), y, p.z - dp * 0.5 - 0.7), Vector3(p.x + s * (ln * 0.5 + 0.7), y, p.z + dp * 0.5 + 0.7), 0.95, mat("red"))
	k.add(ring(ln * 0.60, dp * 0.52, 4.5, 0.0, 4, 3), Vector3(p.x, y, p.z), mat("door"), Vector3.ZERO, Vector3.ONE, y + 1.0)     # the inner rooms
	_hall(k, Vector3(p.x, y, p.z), ln, dp, {"nx": 7, "nz": 5, "h": 4.7, "eave": 3.3, "plinth": 0.0, "kind": 1, "rise": 7.2, "white": true, "open": true, "sign": "경회루"})
	for z in [-14.5, 14.5]:        # 만세산: two islands with pines
		k.add(block(Vector3(5.4, 1.1, 6.4), 4.0), Vector3(-68.6, G, c.z + z), mat("ashlar"))
		k.box(Vector3(-68.6, G + 1.12, c.z + z), Vector3(4.8, 0.2, 5.8), k.B.mat_lawn)
		_pine(k, Vector3(-68.0, G + 1.1, c.z + z - 1.3), 0.9)
		_pine(k, Vector3(-69.2, G + 1.1, c.z + z + 1.5), 0.75)

static func _basin(k: GrandModels.Kit, c: Vector3, w: float, d: float) -> void:
	k.box(Vector3(c.x, G + 0.16, c.z), Vector3(w, 0.20, d), mat("pond"))
	for s in [-1.0, 1.0]:
		k.box(Vector3(c.x, G + 0.32, c.z + s * d * 0.5), Vector3(w + 1.0, 0.66, 0.9), mat("granite"))
		k.box(Vector3(c.x + s * w * 0.5, G + 0.32, c.z), Vector3(0.9, 0.66, d + 1.0), mat("granite"))

# 향원정: a hexagonal pavilion of two storeys on a round island, reached over a white arched bridge
static func _garden_pavilion(k: GrandModels.Kit) -> void:
	var c := Vector3(54.0, 0, -70.0)
	_basin(k, c, 33.0, 33.0)
	var y := G
	k.cyl(Vector3(c.x, y, c.z), 6.6, 7.0, 0.95, mat("granite"), 24)
	k.cyl(Vector3(c.x, y + 0.9, c.z), 6.1, 6.2, 0.16, k.B.mat_lawn, 24)
	y += 1.0
	k.cyl(Vector3(c.x, y, c.z), 3.9, 4.0, 0.6, mat("granite"), 6)
	y += 0.6
	for st in range(2):
		var r := 3.0 - 0.15 * float(st)
		var h := 3.3 - 0.4 * float(st)
		var pts := PackedVector3Array()
		for i in range(6):
			var a := TAU * (float(i) + 0.5) / 6.0
			var b := TAU * float(i + 1) / 6.0
			pts.append(Vector3(c.x + sin(a) * r, 0, c.z + cos(a) * r))
			var f := Vector3(sin(b), 0, cos(b)) * r * 0.80
			k.add(ring(r * 0.96, 0.1, h, 0.0, 1, 1), Vector3(c.x, y, c.z) + f, mat("door" if st == 0 else "window"), Vector3(0, b, 0), Vector3.ONE, y + h * 0.4)
			k.add(ring(r * 1.04, 0.3, 0.7, 0.0, 1, 1), Vector3(c.x, y + h - 0.45, c.z) + f * 1.10, mat("painted"), Vector3(0, b, 0))
			if st == 1:
				_rail(k, Vector3(c.x + sin(a) * 3.8, y, c.z + cos(a) * 3.8), Vector3(c.x + sin(a + TAU / 6.0) * 3.8, y, c.z + cos(a + TAU / 6.0) * 3.8), 0.8, mat("red"))
		_stand(k, pts, y, h, 0.20, mat("red"), 6)
		y += h + 0.2
		if st == 0:
			k.cyl(Vector3(c.x, y - 0.2, c.z), 4.0, 3.6, 0.25, mat("red"), 6)
	var pr := point_roof(5.7, 3.7, 6, k.lite)
	k.add(pr[0], Vector3(c.x, y - 0.35, c.z), mat("tile"), Vector3(0, 0, 0))
	k.add(pr[1], Vector3(c.x, y - 0.35, c.z), mat("lime"))
	k.cyl(Vector3(c.x, y + 3.2, c.z), 0.10, 0.42, 1.5, mat("dark"), 8)
	k.ball(Vector3(c.x, y + 3.7, c.z), 0.42, mat("granite"))
	# 취향교
	var n := 5 if k.lite else 10
	var prev := Vector3.ZERO
	for i in range(n + 1):
		var t := float(i) / float(n)
		var q := Vector3(c.x, G + 0.75 + 2.0 * sin(PI * t), lerpf(c.z + 6.2, c.z + 17.4, t))
		if i > 0:
			for x in [-0.55, 0.0, 0.55]:
				k.beam(prev + Vector3(x, 0, 0), q + Vector3(x, 0, 0), 0.62, mat("white"))
			for x in [-0.95, 0.95]:
				k.beam(prev + Vector3(x, 1.0, 0), q + Vector3(x, 1.0, 0), 0.12, mat("white"))
		for x in [-0.95, 0.95]:
			k.box(q + Vector3(x, 0.55, 0), Vector3(0.12, 1.0, 0.12), mat("white"))
		prev = q

# 수정전 in the west; 자선당 and 비현각, the crown prince's halls, in the east
static func _east_and_west(k: GrandModels.Kit) -> void:
	_hall(k, Vector3(-54.0, G, 13.0), 25.0, 8.6, {"nx": 9, "nz": 3, "h": 3.7, "eave": 2.5, "plinth": 1.2, "kind": 1, "rise": 4.4})
	for z in [-4.0, -26.0]:
		_hall(k, Vector3(54.0, G, z), 17.0, 7.6, {"nx": 7, "nz": 3, "h": 3.4, "eave": 2.3, "plinth": 1.0, "kind": 1, "rise": 4.0})
		_hall(k, Vector3(54.0, G, z + 11.0), 7.0, 4.0, {"nx": 3, "nz": 1, "h": 2.8, "eave": 1.4, "plinth": 0.4, "kind": 0, "rise": 2.0})
		for s in [-1.0, 1.0]:
			_wall(k, Vector3(54.0 + s * 4.4, G, z + 11.0), Vector3(54.0 + s * 16.0, G, z + 11.0), 2.2, 0.6)
			_wall(k, Vector3(54.0 + s * 16.0, G, z + 11.0), Vector3(54.0 + s * 16.0, G, z - 9.0), 2.2, 0.6)
			_hall(k, Vector3(54.0 + s * 12.6, G, z + 2.5), 9.0, 4.4, {"nx": 4, "nz": 1, "h": 2.7, "eave": 1.5, "plinth": 0.4, "kind": 0, "rise": 2.1}, -s * PI * 0.5)
	_wall(k, Vector3(38.0, G, -35.0), Vector3(70.0, G, -35.0), 2.2, 0.6)

static func _outer_walls(k: GrandModels.Kit) -> void:
	var h := 4.3
	var gates := [[73.0, 8.0, PI * 0.5, "건춘문"], [-73.0, 34.0, -PI * 0.5, "영추문"], [-22.0, -93.6, PI, "신무문"]]
	for s in [-1.0, 1.0]:
		_wall(k, Vector3(s * 17.2, G, 74.0), Vector3(s * 71.0, G, 74.0), h, 1.3)
		var gz: float = gates[0 if s > 0.0 else 1][1]
		_wall(k, Vector3(s * 73.0, G, 74.0), Vector3(s * 73.0, G, gz + 6.4), h, 1.3)
		_wall(k, Vector3(s * 73.0, G, gz - 6.4), Vector3(s * 73.0, G, -94.0), h, 1.3)
		# 십자각: a watchtower on each front corner
		k.add(block(Vector3(8.0, 5.4, 8.0), 4.0), Vector3(s * 70.4, G, 73.6), mat("ashlar"))
		k.box(Vector3(s * 70.4, G + 5.45, 73.6), Vector3(8.5, 0.3, 8.5), mat("granite"))
		_rail(k, Vector3(s * 70.4 - 4.0, G + 5.6, 77.6), Vector3(s * 70.4 + 4.0, G + 5.6, 77.6), 0.9)
		var old := _frame(k, Vector3(s * 70.4, 0, 73.6), 0.0)
		_posts(k, 4.8, 4.8, G + 5.6, 2.9, 3, 3, 0.20, mat("red"))
		k.add(ring(4.5, 4.5, 2.9, 0.0, 2, 2), Vector3(0, G + 5.6, 0), mat("window"), Vector3.ZERO, Vector3.ONE, G + 6.8)
		k.add(ring(4.9, 4.9, 0.9, 0.6, 3, 3), Vector3(0, G + 8.3, 0), mat("painted"))
		var pr := point_roof(6.4, 3.4, 4, k.lite)
		k.add(pr[0], Vector3(0, G + 8.9, 0), mat("tile"))
		k.add(pr[1], Vector3(0, G + 8.9, 0), mat("lime"))
		k.cyl(Vector3(0, G + 12.0, 0), 0.12, 0.45, 1.3, mat("dark"), 8)
		k.root = old
	_wall(k, Vector3(-73.0, G, -93.6), Vector3(-28.4, G, -93.6), h, 1.3)
	_wall(k, Vector3(-15.6, G, -93.6), Vector3(73.0, G, -93.6), h, 1.3)
	for e in gates:
		var old := _frame(k, Vector3(e[0], 0, e[1]), e[2])
		var b := gate_base(13.0, 5.6, 6.0 if e[2] == PI else 7.0, [[0.0, 1.9, 2.3]], k.lite)
		k.add(b[0], Vector3(0, G, 0), mat("ashlar"))
		k.add(b[1], Vector3(0, G, 0), mat("granite"))
		k.box(Vector3(0, G + 5.7, 0), Vector3(12.9, 0.35, 6.2), mat("granite"))
		_hall(k, Vector3(0, G + 5.85, 0), 9.0, 3.6, {"nx": 3, "nz": 2, "h": 2.6, "eave": 1.5, "plinth": 0.0, "kind": 2, "rise": 2.7, "white": true, "sign": e[3]})
		k.root = old

static func _planting(k: GrandModels.Kit) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1395                # the year the palace was founded
	# groves in front of the inner courts and north of the pond: [centre x, z, half width, half depth, trees, kind]
	for e in [[-53.0, 53.0, 14.0, 13.0, 13, "pine"], [53.0, 53.0, 14.0, 13.0, 13, "pine"], [53.0, 21.0, 14.0, 5.0, 6, "leafy"], [-53.0, 30.0, 14.0, 5.0, 6, "leafy"],
			[-53.0, -73.0, 15.0, 15.0, 17, "pine"], [-44.0, -53.0, 7.0, 1.5, 3, "cherry"]]:
		var n: int = e[4] if not k.lite else int(ceil(float(e[4]) * 0.4))
		var put: Array = []
		var tries := 0
		while put.size() < n and tries < 200:
			tries += 1
			var p := Vector3(float(e[0]) + rng.randf_range(-1.0, 1.0) * float(e[2]), G, float(e[1]) + rng.randf_range(-1.0, 1.0) * float(e[3]))
			if put.any(func(q): return p.distance_to(q) < 5.4):
				continue
			put.append(p)
			if e[5] == "pine":
				_pine(k, p, rng.randf_range(0.85, 1.35))
			else:
				_tree(k, p, rng.randf_range(0.9, 1.3), e[5])
	# cherries and pines round the two ponds, a row of old trees along the outer walls
	for e in [[-73.0 + 2.6, -50.0, 1.0], [-61.0, -51.4, 1.1], [-49.0, -51.2, 0.95], [-66.0, -0.8, 1.05], [-55.0, -0.6, 0.95], [-44.0, -0.8, 1.1]]:
		_tree(k, Vector3(e[0], G, e[1]), e[2], "cherry")
	for e in [[36.6, -56.0, 1.1], [36.4, -68.0, 1.0], [36.4, -80.0, 1.2], [45.0, -89.6, 1.0], [57.0, -89.8, 1.1], [68.0, -89.6, 1.0]]:
		_pine(k, Vector3(e[0], G, e[1]), e[2])
	for e in [[42.0, -49.5, 1.0], [64.0, -49.5, 1.0], [69.6, -60.0, 0.8], [38.0, -62.0, 0.85]]:
		_tree(k, Vector3(e[0], G, e[1]), e[2], "cherry")
	for i in range(6 if not k.lite else 3):
		for s in [-1.0, 1.0]:
			_tree(k, Vector3(s * (30.0 + 7.0 * float(i) * (1.0 if not k.lite else 2.0)), G, 90.5), 0.95, "leafy")
			if i < 3:
				_tree(k, Vector3(s * (17.0 + 6.0 * float(i)), G, 62.0), 0.9, "cherry")
