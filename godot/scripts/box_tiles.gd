class_name BoxTiles extends RefCounted

# Beams and blocks of the networks that cross the whole map (rails, wires, pipes), sorted into squares of the map, so that
# what is out of sight, or too far away to make out, is not drawn. On phones all plain colours of a square are one draw.

enum {BOX, STRIP, WIRE}                       # all six faces; top and sides (rails); three faces all round (wires)
const THIN := 2600.0                         # from here on a wire or a rail is narrower than a hair on the screen

static var _shapes: Array = []               # [corners, normals] of each shape: x across, y up, z along, one unit large
static var _order := PackedInt32Array()      # four corners a face -> two triangles

var size: float                              # of the squares
var reach: float                             # drawn up to this distance (0: always)
var _tiles: Dictionary = {}                  # Vector2i -> {material: [PackedVector3Array, PackedVector3Array]}

func _init(tile_size: float = 2048.0, draw_reach: float = 0.0) -> void:
	size = tile_size
	reach = draw_reach
	if _shapes.is_empty():
		var box := [PackedVector3Array(), PackedVector3Array()]
		for a in [[Vector3.BACK, Vector3.RIGHT], [Vector3.UP, Vector3.BACK], [Vector3.BACK, Vector3.UP],      # top, right, left,
				[Vector3.RIGHT, Vector3.BACK], [Vector3.RIGHT, Vector3.UP], [Vector3.UP, Vector3.RIGHT]]:     # underside, ends
			_face(box, a[0].cross(a[1]) * 0.5, a[0], a[1])
		var wire := [PackedVector3Array(), PackedVector3Array()]
		for k in range(3):
			var n := Vector3(sin((float(k) * 2.0 + 1.0) * PI / 3.0), cos((float(k) * 2.0 + 1.0) * PI / 3.0), 0.0)
			_face(wire, n * 0.29, Vector3.BACK, n.cross(Vector3.BACK))
		_shapes = [box, [box[0].slice(0, 12), box[1].slice(0, 12)], wire]

# (a x b points outwards)
static func _face(to: Array, mid: Vector3, a: Vector3, b: Vector3) -> void:
	to[0].append_array([mid - (a + b) * 0.5, mid - (a - b) * 0.5, mid + (a + b) * 0.5, mid + (a - b) * 0.5])
	var n := a.cross(b)
	to[1].append_array([n, n, n, n])

func beam(mat: Material, a: Vector3, b: Vector3, thick: float, shape: int = BOX) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.01:
		return
	var f := d / l
	var x := (Vector3.UP if absf(f.y) < 0.99 else Vector3.RIGHT).cross(f).normalized()
	_add(mat, shape, Basis(x, f.cross(x), f), Vector3(thick, thick, l), (a + b) * 0.5)

func cuboid(mat: Material, center: Vector3, dims: Vector3, yaw: float) -> void:
	_add(mat, BOX, Basis(Vector3.UP, yaw), dims, center)

# Sagging conductors between two towers' arm tips
func string_wires(mat: Material, a_tops: Array, b_tops: Array, sag: float, thick: float) -> void:
	for k in range(mini(a_tops.size(), b_tops.size())):
		hang(mat, a_tops[k], b_tops[k], sag * 4.0, thick, 6)

func hang(mat: Material, from: Vector3, to: Vector3, sag: float, thick: float, steps: int) -> void:
	var last := from
	for s in range(1, steps + 1):
		var u := float(s) / float(steps)
		var cur := from.lerp(to, u)
		cur.y -= sag * u * (1.0 - u)
		beam(mat, last, cur, thick, WIRE)
		last = cur

func _add(mat: Material, shape: int, turn: Basis, dims: Vector3, at: Vector3) -> void:
	var k := Vector2i(floori(at.x / size), floori(at.z / size))
	if not _tiles.has(k):
		_tiles[k] = {}
	var t: Dictionary = _tiles[k]
	if not t.has(mat):
		t[mat] = [PackedVector3Array(), PackedVector3Array()]
	var to: Array = t[mat]
	to[0].append_array(Transform3D(turn * Basis.from_scale(dims), at) * (_shapes[shape][0] as PackedVector3Array))
	to[1].append_array(Transform3D(turn, Vector3.ZERO) * (_shapes[shape][1] as PackedVector3Array))

func commit(root: Node3D, nm: String, shadows: bool = true) -> void:
	for k in _tiles:
		var t: Dictionary = _tiles[k]
		var am := ArrayMesh.new()
		var painted := []
		var runs: Array = []
		for mat in t:
			var tone := PlainPaint.tone(mat)
			if tone.a < 0.0:
				_surface(am, t[mat][0], t[mat][1], [], mat)
				continue
			if painted.is_empty():
				painted = [PackedVector3Array(), PackedVector3Array()]
			painted[0].append_array(t[mat][0])
			painted[1].append_array(t[mat][1])
			runs.append([t[mat][0].size(), tone])
		if not painted.is_empty():
			_surface(am, painted[0], painted[1], runs, PlainPaint.material())
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d_%d" % [nm, k.x, k.y]
		mi.mesh = am
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if reach > 0.0:
			mi.visibility_range_end = reach + size * 0.71      # (measured to the middle of the square)
		root.add_child(mi)
	_tiles.clear()

static func _surface(am: ArrayMesh, verts: PackedVector3Array, nrm: PackedVector3Array, runs: Array, mat: Material) -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrm
	if not runs.is_empty():
		PlainPaint.apply(arr, runs)
	var n := verts.size() / 4 * 6
	for f in range(_order.size() / 6, n / 6):
		_order.append_array([f * 4, f * 4 + 1, f * 4 + 2, f * 4, f * 4 + 2, f * 4 + 3])
	arr[Mesh.ARRAY_INDEX] = _order.slice(0, n)
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	am.surface_set_material(am.get_surface_count() - 1, mat)
