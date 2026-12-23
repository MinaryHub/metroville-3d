class_name Architecture
extends RefCounted

# Building shapes beyond the box: round, chamfered, curved, sloped and stacked towers, terraces with gardens,
# three-winged apartment blocks. Every wall carries the facade shader's wall coordinates (UV 0..1 across and up,
# UV2 the wall's size in metres), so windows run around curves and stop cleanly at slopes. BuildingBuilder merges
# the pieces into one mesh per building as usual.

static var _cache := {}

static func _key(kind: String, a: Array) -> String:
	var s := kind
	for v in a:
		s += "|%.2f" % float(v)
	return s

static func _done(st: SurfaceTool, key: String) -> ArrayMesh:
	var am := st.commit()
	am.set_meta("facade", true)
	if _cache.size() > 3000:
		_cache.clear()
	_cache[key] = am
	return am

static func _vert(st: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2, uv2: Vector2) -> void:
	st.set_normal(n)
	st.set_uv(uv)
	st.set_uv2(uv2)
	st.add_vertex(p)

# a, b along the foot of the wall as seen from outside (left to right), ta / tb the heights above them
static func _wall(st: SurfaceTool, a: Vector2, b: Vector2, y0: float, ta: float, tb: float, na: Vector3, nb: Vector3, u0: float, u1: float, dim: Vector2) -> void:
	var hm := absf(dim.y)
	var p0 := Vector3(a.x, y0, a.y)
	var p1 := Vector3(b.x, y0, b.y)
	var p2 := Vector3(b.x, y0 + tb, b.y)
	var p3 := Vector3(a.x, y0 + ta, a.y)
	var q := [[p0, na, Vector2(u0, 0.0)], [p2, nb, Vector2(u1, tb / hm)], [p1, nb, Vector2(u1, 0.0)],
		[p0, na, Vector2(u0, 0.0)], [p3, na, Vector2(u0, ta / hm)], [p2, nb, Vector2(u1, tb / hm)]]
	for v in q:
		_vert(st, v[0], v[1], v[2], dim)

static func _cap(st: SurfaceTool, pts: PackedVector2Array, y: float) -> void:
	var c := Vector2.ZERO
	for p in pts:
		c += p
	c /= float(pts.size())
	for i in range(pts.size()):
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		for p in [c, b, a]:
			_vert(st, Vector3(p.x, y, p.y), Vector3.UP, Vector2(p.x, p.y) * 0.05, Vector2.ZERO)

static func _hgt(h: float, y0: float) -> float:
	return h if y0 < 1.2 else -h    # negative: the wall starts above the street (no shopfront there)

# Upright prism over a convex outline (points clockwise as seen from above: x right, z towards the viewer)
static func prism(pts: PackedVector2Array, y0: float, h: float, key: String) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	for i in range(n):
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var d := b - a
		var nm := Vector3(-d.y, 0.0, d.x).normalized()
		_wall(st, a, b, y0, h, h, nm, nm, 0.0, 1.0, Vector2(d.length(), _hgt(h, y0)))
	_cap(st, pts, y0 + h)
	return _done(st, key)

# Outlines ------------------------------------------------------------------

static func rect(w: float, d: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(-w, d) * 0.5, Vector2(w, d) * 0.5, Vector2(w, -d) * 0.5, Vector2(-w, -d) * 0.5])

static func chamfered(w: float, d: float, c: float) -> PackedVector2Array:
	var x := w * 0.5
	var z := d * 0.5
	return PackedVector2Array([Vector2(-x + c, z), Vector2(x - c, z), Vector2(x, z - c), Vector2(x, -z + c), Vector2(x - c, -z), Vector2(-x + c, -z), Vector2(-x, -z + c), Vector2(-x, z - c)])

# Round or oval tower: one continuous wall, so the window grid closes on itself
static func oval(w: float, d: float, y0: float, h: float, seg: int = 28) -> ArrayMesh:
	var key := _key("oval", [w, d, y0, h, seg])
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := PackedVector2Array()
	var per := 0.0
	for i in range(seg):
		var a := TAU * float(i) / float(seg)
		pts.append(Vector2(sin(a) * w * 0.5, cos(a) * d * 0.5))
	for i in range(seg):
		per += pts[i].distance_to(pts[(i + 1) % seg])
	var u := 0.0
	for i in range(seg):
		var a := pts[i]
		var b := pts[(i + 1) % seg]
		var na := Vector3(a.x / (w * w), 0.0, a.y / (d * d)).normalized()
		var nb := Vector3(b.x / (w * w), 0.0, b.y / (d * d)).normalized()
		var u1 := u + a.distance_to(b) / per
		_wall(st, a, b, y0, h, h, na, nb, u, u1, Vector2(per, _hgt(h, y0)))
		u = u1
	_cap(st, pts, y0 + h)
	return _done(st, key)

# Two bowed fronts meeting at sharp ends (or flat ends when cut > 0)
static func lens(w: float, d: float, bow: float, y0: float, h: float) -> ArrayMesh:
	var key := _key("lens", [w, d, bow, y0, h])
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 12
	var front := PackedVector2Array()
	for i in range(seg + 1):
		var t := float(i) / float(seg) * 2.0 - 1.0
		front.append(Vector2(t * w * 0.5, d * 0.5 - bow * t * t))
	var all := PackedVector2Array(front)
	var back := PackedVector2Array()
	for i in range(seg + 1):
		back.append(Vector2(-front[i].x, -front[i].y))
	all.append_array(back)
	for side in [front, back]:
		var ln := 0.0
		for i in range(seg):
			ln += side[i].distance_to(side[i + 1])
		var u := 0.0
		for i in range(seg):
			var a: Vector2 = side[i]
			var b: Vector2 = side[i + 1]
			var s := 1.0 if side == front else -1.0
			var na := Vector3(8.0 * bow * a.x / (w * w), 0.0, s).normalized()
			var nb := Vector3(8.0 * bow * b.x / (w * w), 0.0, s).normalized()
			var u1 := u + a.distance_to(b) / ln
			_wall(st, a, b, y0, h, h, na, nb, u, u1, Vector2(ln, _hgt(h, y0)))
			u = u1
	for e in [[front[seg], back[0]], [back[seg], front[0]]]:
		var a: Vector2 = e[0]
		var b: Vector2 = e[1]
		if a.distance_to(b) > 0.3:
			var dd := b - a
			var nm := Vector3(-dd.y, 0.0, dd.x).normalized()
			_wall(st, a, b, y0, h, h, nm, nm, 0.0, 1.0, Vector2(dd.length(), _hgt(h, y0)))
	_cap(st, all, y0 + h)
	return _done(st, key)

# Box whose top slopes from hb at the back to hf at the front
static func slanted(w: float, d: float, y0: float, hf: float, hb: float) -> ArrayMesh:
	var key := _key("slant", [w, d, y0, hf, hb])
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p := rect(w, d)
	var hs := [hf, hf, hb, hb]
	var hm := maxf(hf, hb)
	for i in range(4):
		var a := p[i]
		var b := p[(i + 1) % 4]
		var dd := b - a
		var nm := Vector3(-dd.y, 0.0, dd.x).normalized()
		_wall(st, a, b, y0, hs[i], hs[(i + 1) % 4], nm, nm, 0.0, 1.0, Vector2(dd.length(), _hgt(hm, y0)))
	var q: Array = []
	for i in range(4):
		q.append(Vector3(p[i].x, y0 + float(hs[i]), p[i].y))
	var up: Vector3 = (q[1] - q[0]).cross(q[3] - q[0]).normalized()
	if up.y < 0.0:
		up = -up
	# a glazed slope: wall coordinates across and along it
	var ln := Vector2(d, hb - hf).length()
	for i in [0, 2, 1, 0, 3, 2]:
		_vert(st, q[i], up, Vector2(q[i].x / w + 0.5, 0.0 if i < 2 else 1.0), Vector2(w, -ln))
	return _done(st, key)

# Placing the pieces ----------------------------------------------------------

static func _put(b: BuildingBuilder, root: Node3D, mesh: Mesh, mat: Material, at := Vector3.ZERO, yaw: float = 0.0) -> MeshInstance3D:
	var mi := b.add_mesh_node(root, "Shape", mesh, mat)
	mi.position = at
	mi.rotation.y = yaw
	return mi

# Roof terrace with planting
static func _garden(b: BuildingBuilder, root: Node3D, c: Vector3, w: float, d: float, rng: RandomNumberGenerator) -> void:
	b.spawn_box(root, c + Vector3(0, 0.10, 0), Vector3(w, 0.2, d), 0.0, b.mat_lawn)
	for sx in [-1.0, 1.0]:
		b.spawn_box(root, c + Vector3(sx * (w * 0.5 - 0.5), 0.5, 0), Vector3(0.7, 0.8, d * 0.9), 0.0, b.mat_hedge)
	if minf(w, d) > 3.4:
		for i in range(2 if maxf(w, d) < 14.0 else 3):
			var t := (float(i) + 0.5) / (2.0 if maxf(w, d) < 14.0 else 3.0) - 0.5
			var p := c + (Vector3(t * w * 0.8, 0.1, 0) if w > d else Vector3(0, 0.1, t * d * 0.8))
			b._yard_tree(root, p, rng.randf_range(0.55, 0.8), rng)

static func _podium(b: BuildingBuilder, root: Node3D, w: float, d: float, h: float, fmat: Material) -> float:
	var ph := clampf(h * 0.13, 5.2, 11.0)
	b.spawn_box(root, Vector3(0, ph * 0.5, 0), Vector3(w, ph, d), 0.0, fmat)
	b.spawn_box(root, Vector3(0, ph + 0.25, 0), Vector3(w + 0.8, 0.5, d + 0.8), 0.0, b.mat_concrete)
	b.spawn_box(root, Vector3(0, 4.3, d * 0.5 + 1.2), Vector3(w * 0.44, 0.28, 2.6), 0.0, b.mat_aluminum)
	return ph + 0.5

const TOWER_SHAPES := 11     # 0..3 are the original stepped, twin-wing, sloped-crown and banded towers

# High-rise offices, hotels and department stores (h >= 32 m). Returns false for the shapes BuildingBuilder keeps.
static func tower(b: BuildingBuilder, root: Node3D, shape: int, w: float, d: float, h: float, fmat: Material, rng: RandomNumberGenerator) -> bool:
	if shape < 4:
		return false
	var s := minf(w, d)
	match shape:
		4:
			# round tower with a recessed crown and a lit ring
			var y := _podium(b, root, w * 0.96, d * 0.96, h, fmat)
			var r := s * 0.80
			var top := h - y - 4.4
			_put(b, root, oval(r, r, y, top), fmat)
			var lip := BuildingBuilder.make_cyl(r * 0.53, r * 0.53, 0.7); lip.radial_segments = 28
			_put(b, root, lip, b.mat_aluminum, Vector3(0, y + top + 0.35, 0))
			_put(b, root, oval(r * 0.72, r * 0.72, y + top + 0.7, 3.4, 20), b.mat_glass_dark)
			var cap := BuildingBuilder.make_cyl(r * 0.40, r * 0.40, 0.5); cap.radial_segments = 24
			_put(b, root, cap, b.mat_concrete, Vector3(0, h - 0.1, 0))
			if h > 60.0:
				var mast := BuildingBuilder.make_cyl(0.12, 0.4, h * 0.14)
				_put(b, root, mast, b.mat_bridge_steel, Vector3(0, h + h * 0.07, 0))
				b.spawn_box(root, Vector3(0, h + h * 0.14 + 0.3, 0), Vector3(0.5, 0.5, 0.5), 0.0, b.mat_beacon_red)
		5:
			# chamfered shaft in two steps under a copper-green pyramid
			var y := _podium(b, root, w * 0.96, d * 0.96, h, fmat)
			var w1 := w * 0.84
			var d1 := d * 0.84
			var h1 := (h - y) * 0.68
			var c := s * 0.16
			_put(b, root, prism(chamfered(w1, d1, c), y, h1, _key("cham", [w1, d1, c, y, h1])), fmat)
			b.spawn_box(root, Vector3(0, y + h1 + 0.3, 0), Vector3(w1 * 0.92, 0.6, d1 * 0.92), 0.0, b.mat_concrete)
			var w2 := w1 * 0.74
			var d2 := d1 * 0.74
			var h2 := h - y - h1 - 0.6
			_put(b, root, prism(chamfered(w2, d2, c * 0.8), y + h1 + 0.6, h2, _key("cham", [w2, d2, c * 0.8, y + h1 + 0.6, h2])), fmat)
			var roof := BuildingBuilder.make_cone(minf(w2, d2) * 0.62, s * 0.42); roof.radial_segments = 8
			_put(b, root, roof, b.mat_roof_green, Vector3(0, h + s * 0.21, 0), PI / 8.0)
			_put(b, root, BuildingBuilder.make_cyl(0.05, 0.16, 5.0), b.mat_aluminum, Vector3(0, h + s * 0.42 + 2.4, 0))
		6:
			# bowed glass blade, taller core behind it
			var y := _podium(b, root, w * 0.96, d * 0.96, h, fmat)
			var bw := w * 0.92
			var bd := d * 0.62
			_put(b, root, lens(bw, bd, bd * 0.30, y, (h - y) * 0.92), fmat, Vector3(0, 0, d * 0.06))
			b.spawn_box(root, Vector3(0, y + (h - y) * 0.5, -d * 0.16), Vector3(w * 0.34, h - y, d * 0.46), 0.0, b.mat_stone_white)
			b.spawn_box(root, Vector3(0, h + 0.3, -d * 0.16), Vector3(w * 0.38, 0.6, d * 0.50), 0.0, b.mat_concrete)
			b._spawn_rooftop_hvac(root, w * 0.3, d * 0.3, h + 0.6)
		7:
			# boxes stacked slightly out of line, a shadow gap between them
			var y := _podium(b, root, w * 0.94, d * 0.94, h, fmat)
			var n := 3 if h < 60.0 else 4
			var each := (h - y) / float(n)
			var off := [Vector2(-0.07, 0.05), Vector2(0.08, -0.05), Vector2(-0.03, -0.07), Vector2(0.06, 0.06)]
			for i in range(n):
				var o: Vector2 = off[(i + rng.randi() % 2) % 4]
				var c := Vector3(o.x * w, 0, o.y * d)
				b.spawn_box(root, Vector3(0, y + 0.6, 0), Vector3(w * 0.62, 1.2, d * 0.62), 0.0, b.mat_granite_dark)
				b.spawn_box(root, c + Vector3(0, y + 1.2 + (each - 1.2) * 0.5, 0), Vector3(w * 0.80, each - 1.2, d * 0.80), 0.0, fmat if i % 2 == 0 else b.mat_glass_dark)
				b.spawn_box(root, c + Vector3(0, y + each + 0.05, 0), Vector3(w * 0.82, 0.3, d * 0.82), 0.0, b.mat_concrete)
				y += each
			_garden(b, root, Vector3(0, h + 0.2, 0), w * 0.55, d * 0.55, rng)
		8:
			# a wedge: the top falls towards the street in one glazed slope
			var y := _podium(b, root, w * 0.96, d * 0.96, h, fmat)
			_put(b, root, slanted(w * 0.82, d * 0.80, y, (h - y) * 0.70, h - y), fmat)
			b._spawn_corner_pilasters(root, w * 0.82, d * 0.80, y, (h - y) * 0.70, b.mat_aluminum)
		9:
			# terraces: every third of the height steps back behind a garden
			var y := _podium(b, root, w * 0.96, d * 0.96, h, fmat)
			var bd := d * 0.88
			var each := (h - y) / 3.0
			for i in range(3):
				var dd := bd * (1.0 - 0.24 * float(i))
				var z := -(bd - dd) * 0.5
				b.spawn_box(root, Vector3(0, y + each * 0.5, z), Vector3(w * 0.86, each, dd), 0.0, fmat)
				y += each
				b.spawn_box(root, Vector3(0, y + 0.15, z), Vector3(w * 0.88, 0.3, dd + 0.3), 0.0, b.mat_concrete)
				if i < 2:
					_garden(b, root, Vector3(0, y + 0.3, z + dd * 0.5 - bd * 0.12), w * 0.8, bd * 0.20, rng)
			b._spawn_rooftop_hvac(root, w * 0.6, bd * 0.4, h + 0.3)
		_:
			# slab with a bright frame wrapped over it and a sky lobby
			var y := _podium(b, root, w * 0.96, d * 0.96, h, fmat)
			var sw := w * 0.84
			var sd := d * 0.70
			var mid := y + (h - y) * 0.62
			b.spawn_box(root, Vector3(0, (y + mid) * 0.5, 0), Vector3(sw, mid - y, sd), 0.0, fmat)
			b.spawn_box(root, Vector3(0, mid + 1.6, 0), Vector3(sw * 0.86, 3.2, sd * 0.80), 0.0, b.mat_sky_lobby)
			b.spawn_box(root, Vector3(0, (mid + 3.2 + h) * 0.5, 0), Vector3(sw, h - mid - 3.2, sd), 0.0, fmat)
			for sx in [-0.5, 0.5]:
				b.spawn_box(root, Vector3(sx * (sw + 0.9), (y + h + 3.0) * 0.5, 0), Vector3(1.0, h + 3.0 - y, sd + 1.6), 0.0, b.mat_panel)
			b.spawn_box(root, Vector3(0, h + 3.0, 0), Vector3(sw + 1.9, 1.0, sd + 1.6), 0.0, b.mat_panel)
			b._spawn_rooftop_hvac(root, sw * 0.7, sd * 0.7, h)
	return true

# Mid-rise offices and stores (h < 32 m)
static func block(b: BuildingBuilder, root: Node3D, shape: int, w: float, d: float, h: float, fmat: Material, rng: RandomNumberGenerator) -> bool:
	match shape:
		1:
			# corner tower over a lower wing with a planted roof
			var lh := h * 0.62
			b.spawn_box(root, Vector3(0, lh * 0.5, 0), Vector3(w * 0.94, lh, d * 0.92), 0.0, fmat)
			b.spawn_box(root, Vector3(0, lh + 0.2, 0), Vector3(w * 0.97, 0.4, d * 0.95), 0.0, b.mat_concrete)
			var r := minf(w, d) * 0.46
			_put(b, root, oval(r, r, 0.0, h, 20), b.mat_glass_blue, Vector3(w * 0.47 - r * 0.45, 0, d * 0.46 - r * 0.45))
			var lip := BuildingBuilder.make_cyl(r * 0.54, r * 0.54, 0.5); lip.radial_segments = 20
			_put(b, root, lip, b.mat_aluminum, Vector3(w * 0.47 - r * 0.45, h + 0.25, d * 0.46 - r * 0.45))
			_garden(b, root, Vector3(-w * 0.14, lh + 0.4, -d * 0.10), w * 0.52, d * 0.5, rng)
		2:
			# terraced front
			b.spawn_box(root, Vector3(0, h * 0.25, 0), Vector3(w * 0.94, h * 0.5, d * 0.92), 0.0, fmat)
			b.spawn_box(root, Vector3(0, h * 0.5 + 0.15, 0), Vector3(w * 0.96, 0.3, d * 0.94), 0.0, b.mat_concrete)
			b.spawn_box(root, Vector3(0, h * 0.75, -d * 0.13), Vector3(w * 0.90, h * 0.5, d * 0.62), 0.0, fmat)
			b.spawn_box(root, Vector3(0, h + 0.3, -d * 0.13), Vector3(w * 0.94, 0.6, d * 0.66), 0.0, b.mat_concrete)
			_garden(b, root, Vector3(0, h * 0.5 + 0.3, d * 0.32), w * 0.86, d * 0.24, rng)
			b._spawn_rooftop_hvac(root, w * 0.6, d * 0.4, h + 0.6)
		3:
			# rounded corners, continuous glazing
			_put(b, root, prism(chamfered(w * 0.94, d * 0.92, minf(w, d) * 0.2), 0.0, h, _key("cham", [w * 0.94, d * 0.92, minf(w, d) * 0.2, 0.0, h])), fmat)
			_put(b, root, prism(chamfered(w * 0.98, d * 0.96, minf(w, d) * 0.2), h, 0.6, _key("cham", [w * 0.98, d * 0.96, minf(w, d) * 0.2, h, 0.6])), b.mat_stone_white)
			b.spawn_box(root, Vector3(-w * 0.12, h + 1.7, -d * 0.1), Vector3(w * 0.36, 2.6, d * 0.34), 0.0, b.mat_roof_dark)
			b._spawn_rooftop_hvac(root, w * 0.6, d * 0.6, h + 0.6)
		_:
			return false
	return true

const APT_SHAPES := 6        # 0..2 are the original slab and twin blocks

# Apartment towers. Returns false for the shapes BuildingBuilder keeps.
static func apartment(b: BuildingBuilder, root: Node3D, shape: int, w: float, d: float, h: float, fmat: Material, accent: Material, rng: RandomNumberGenerator) -> bool:
	var pod := 4.6
	var s := minf(w, d)
	match shape:
		3:
			# three wings around a core
			var ln := s * 0.46
			var wd := s * 0.34
			_put(b, root, oval(s * 0.86, s * 0.86, 0.0, pod, 20), b.mat_granite_dark)
			for i in range(3):
				var a := TAU * float(i) / 3.0 + PI / 6.0
				var c := Vector3(sin(a), 0, cos(a)) * ln * 0.52
				var hh := h - pod - (2.8 * float(i))
				b.spawn_box(root, c + Vector3(0, pod + hh * 0.5, 0), Vector3(wd, hh, ln), a, fmat)
				b.spawn_box(root, c + Vector3(0, pod + hh + 0.35, 0), Vector3(wd + 0.5, 0.7, ln + 0.5), a, b.mat_concrete)
				b.spawn_box(root, c * 1.97 + Vector3(0, pod + hh * 0.5, 0), Vector3(wd * 0.30, hh, 0.35), a, accent)
			b.spawn_box(root, Vector3(0, pod + (h - pod + 3.0) * 0.5, 0), Vector3(s * 0.24, h - pod + 3.0, s * 0.24), 0.0, b.mat_panel)
		4:
			# point block, chamfered corners, coloured stripes and an open crown
			var tw := w * 0.74
			var td := d * 0.70
			var c := s * 0.10
			b.spawn_box(root, Vector3(0, pod * 0.5, 0), Vector3(tw + 1.2, pod, td + 1.2), 0.0, b.mat_granite_dark)
			_put(b, root, prism(chamfered(tw, td, c), pod, h - pod, _key("cham", [tw, td, c, pod, h - pod])), fmat)
			for sx in [-1.0, 1.0]:
				b.spawn_box(root, Vector3(sx * tw * 0.5, (pod + h) * 0.5 + 1.6, 0), Vector3(0.5, h - pod + 3.2, td * 0.24), 0.0, accent)
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					b.spawn_box(root, Vector3(sx * tw * 0.36, h + 1.6, sz * td * 0.36), Vector3(0.6, 3.2, 0.6), 0.0, b.mat_panel)
			b.spawn_box(root, Vector3(0, h + 3.4, 0), Vector3(tw * 0.80, 0.5, td * 0.80), 0.0, b.mat_panel)
			b.spawn_box(root, Vector3(0, h + 1.3, 0), Vector3(tw * 0.36, 2.6, td * 0.34), 0.0, b.mat_roof_dark)
		5:
			# long slab stepping down at one end, roof gardens on the steps
			var tw := w * 0.86
			var td := minf(d * 0.52, 13.0)
			b.spawn_box(root, Vector3(0, pod * 0.5, 0), Vector3(tw + 0.8, pod, td + 1.4), 0.0, b.mat_granite_dark)
			var hs := [1.0, 0.86, 0.70]
			for i in range(3):
				var hh := (h - pod) * float(hs[i])
				var x := (float(i) - 1.0) * tw / 3.0
				b.spawn_box(root, Vector3(x, pod + hh * 0.5, 0), Vector3(tw / 3.0, hh, td), 0.0, fmat)
				b.spawn_box(root, Vector3(x, pod + hh + 0.3, 0), Vector3(tw / 3.0 + 0.2, 0.6, td + 0.4), 0.0, b.mat_concrete)
				if i > 0:
					_garden(b, root, Vector3(x, pod + hh + 0.6, 0), tw / 3.0 - 1.0, td * 0.7, rng)
			b.spawn_box(root, Vector3(-tw / 3.0, h + 1.8, 0), Vector3(tw * 0.14, 2.8, td * 0.5), 0.0, b.mat_roof_dark)
			b.spawn_box(root, Vector3(-tw * 0.5 - 0.1, (pod + h) * 0.5, 0), Vector3(0.3, h - pod, td * 0.36), 0.0, accent)
		_:
			return false
	return true
