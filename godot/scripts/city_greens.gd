class_name CityGreens
extends Node3D

# What fills the space between the buildings: courtyard trees, hedges and rows of parked cars. Made tile by tile
# around the camera from the buildings, roads and zoned lots there, a little per frame, so it costs the same in a
# village and in a metropolis. Everything is derived from positions, so a tile that is made again looks the same.

const TILE := 160.0
const CELL := 5.0
const N := 32
const EDGE := 45.0            # the outskirts: a few trees beyond the last gardens
const YARD := 1
const PAVED := 2
const FRINGE := 3

var radius := 900.0
var density := 1.0
var cars := true
var lite := false             # phones: fewer, simpler plants
var budget_usec := 1500
var _sim: CitySimulation
var _b: BuildingBuilder
var _car_mat: Material
var _index := {}              # tile -> {building id: building}
var _tile_of := {}            # building id -> tile
var _tiles := {}              # tile -> Node3D (null: looked at, nothing there)
var _stale := {}              # tiles made before something changed on them
var _focus := Vector2i(1 << 20, 0)
var _wanted: Array = []       # tiles to make, nearest last
var _job := {}
var _set := {}                # species -> [[mesh, material, offset, tinted], ...]

func setup(sim: CitySimulation, builder: BuildingBuilder, car_mat: Material) -> void:
	_sim = sim
	_b = builder
	_car_mat = car_mat

static func _key(p: Vector3) -> Vector2i:
	return Vector2i(int(floor(p.x / TILE)), int(floor(p.z / TILE)))

# A different city, or another quality level
func reset() -> void:
	for n in get_children():
		n.queue_free()
	_tiles.clear()
	_stale.clear()
	_wanted.clear()
	_index.clear()
	_tile_of.clear()
	_job = {}
	_set = {}
	_focus = Vector2i(1 << 20, 0)
	if _sim == null:
		return
	for b in _sim.buildings:
		_enter(b)

func _enter(b: Dictionary) -> void:
	var k := _key(b["pos"])
	if not _index.has(k):
		_index[k] = {}
	_index[k][b["id"]] = b
	_tile_of[b["id"]] = k

func add_building(b: Dictionary) -> void:
	_enter(b)
	_touch(_tile_of[b["id"]])

func remove_building(bid: int) -> void:
	if not _tile_of.has(bid):
		return
	var k: Vector2i = _tile_of[bid]
	_tile_of.erase(bid)
	(_index[k] as Dictionary).erase(bid)
	_touch(k)

func _touch(k: Vector2i) -> void:
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var q := k + Vector2i(dx, dz)
			if _tiles.has(q):
				_stale[q] = true
	_focus = Vector2i(1 << 20, 0)

func roads_changed() -> void:
	for k in _tiles.keys():
		_stale[k] = true
	_focus = Vector2i(1 << 20, 0)

func pending() -> bool:
	return not _wanted.is_empty() or not _job.is_empty()

func update(at: Vector3) -> void:
	if radius <= 0.0 or _sim == null:
		return
	var k := _key(at)
	if k != _focus:
		_focus = k
		_plan(at)
	if _job.is_empty():
		if _wanted.is_empty():
			return
		_begin(_wanted.pop_back())
	var t0 := Time.get_ticks_usec()
	while not _job.is_empty() and Time.get_ticks_usec() - t0 < budget_usec:
		_step()

func flush(at: Vector3, max_tiles: int = 40) -> void:
	_focus = _key(at)
	_plan(at)
	for i in range(max_tiles):
		if _job.is_empty():
			if _wanted.is_empty():
				return
			_begin(_wanted.pop_back())
		while not _job.is_empty():
			_step()

func _plan(at: Vector3) -> void:
	_wanted.clear()
	var r := int(ceil(radius / TILE))
	var todo: Array = []
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var k := _focus + Vector2i(dx, dz)
			var d := Vector2((float(k.x) + 0.5) * TILE - at.x, (float(k.y) + 0.5) * TILE - at.z).length()
			if d > radius or (_tiles.has(k) and not _stale.has(k)):
				continue
			todo.append([d, k])
	todo.sort_custom(func(a, b): return a[0] > b[0])
	for t in todo:
		_wanted.append(t[1])
	for k in _tiles.keys():
		if Vector2((float(k.x) + 0.5) * TILE - at.x, (float(k.y) + 0.5) * TILE - at.z).length() > radius + TILE * 2.0:
			_drop(k)

func _drop(k: Vector2i) -> void:
	if _tiles.get(k) != null:
		(_tiles[k] as Node).queue_free()
	_tiles.erase(k)
	_stale.erase(k)

# ---------------------------------------------------------------------------
# One tile: mark what is taken, then plant what is left
# ---------------------------------------------------------------------------
func _begin(k: Vector2i) -> void:
	_stale.erase(k)
	var near: Array = []
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var d: Dictionary = _index.get(k + Vector2i(dx, dz), {})
			near.append_array(d.values())
	if near.is_empty():
		_drop(k)
		_tiles[k] = null
		return
	var taken := PackedByteArray()
	taken.resize(N * N)
	var use := PackedByteArray()
	use.resize(N * N)
	_job = {"k": k, "stage": 0, "near": near, "taken": taken, "use": use, "i": 0}

# Cells of the tile inside a turned rectangle
func _cells(k: Vector2i, px: float, pz: float, yaw: float, hw: float, hd: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var c := cos(yaw)
	var s := sin(yaw)
	var lx := px - float(k.x) * TILE
	var lz := pz - float(k.y) * TILE
	var ex := absf(c) * hw + absf(s) * hd
	var ez := absf(s) * hw + absf(c) * hd
	var x0 := maxi(0, int(floor((lx - ex) / CELL)))
	var x1 := mini(N - 1, int(floor((lx + ex) / CELL)))
	var z0 := maxi(0, int(floor((lz - ez) / CELL)))
	var z1 := mini(N - 1, int(floor((lz + ez) / CELL)))
	for iz in range(z0, z1 + 1):
		var dz := (float(iz) + 0.5) * CELL - lz
		for ix in range(x0, x1 + 1):
			var dx := (float(ix) + 0.5) * CELL - lx
			if absf(dx * c - dz * s) <= hw and absf(dx * s + dz * c) <= hd:
				out.append(iz * N + ix)
	return out

func _step() -> void:
	var k: Vector2i = _job["k"]
	match int(_job["stage"]):
		0:
			# buildings: their own footprint is taken, a margin around them is garden or yard
			var near: Array = _job["near"]
			var i: int = _job["i"]
			if i < near.size():
				var b: Dictionary = near[i]
				_job["i"] = i + 1
				var kind: Array = CityGround.KINDS.get(b["type"], CityGround.CIVIC)
				var p: Vector3 = b["pos"]
				var hw := float(b["w"]) * 0.5
				var hd := float(b["d"]) * 0.5
				var yaw: float = b["yaw"]
				var use: PackedByteArray = _job["use"]
				for c in _cells(k, p.x, p.z, yaw, hw + EDGE, hd + EDGE):
					if use[c] == 0:
						use[c] = FRINGE
				var mark := PAVED if float(kind[0]) > float(kind[1]) else YARD
				for c in _cells(k, p.x, p.z, yaw, hw + float(kind[3]) + 4.0, hd + float(kind[3]) + 4.0):
					if use[c] != YARD:
						use[c] = mark
				_job["use"] = use
				var taken: PackedByteArray = _job["taken"]
				for c in _cells(k, p.x, p.z, yaw, hw + 1.6, hd + 1.6):
					taken[c] = 1
				_job["taken"] = taken
				return
			_job["segs"] = _sim.roads.segments_near(Rect2(Vector2(k) * TILE, Vector2(TILE, TILE)).grow(16.0))
			_job["i"] = 0
			_job["stage"] = 1
		1:
			var segs: Array = _job["segs"]
			var i: int = _job["i"]
			if i < segs.size():
				_job["i"] = i + 1
				_take_road(k, segs[i])
				return
			_job["i"] = 0
			_job["stage"] = 2
		2:
			_plant(k)
			_job["stage"] = 3
		3:
			_finish(k)
			_job = {}

func _take_road(k: Vector2i, seg: Dictionary) -> void:
	if not _sim.roads.segments.has(seg["id"]):
		return
	var taken: PackedByteArray = _job["taken"]
	if int(seg.get("elev", 0)) >= 0:
		var poly: PackedVector3Array = seg["poly"]
		var hw := RoadNetwork.half_total_width(seg["type"]) + 2.4
		var n := poly.size() - 1
		var step := n if absf(poly[n / 2].x * 2.0 - poly[0].x - poly[n].x) + absf(poly[n / 2].z * 2.0 - poly[0].z - poly[n].z) < 1.0 else 2
		for i in range(0, n, step):
			var a := poly[i]
			var z := poly[mini(n, i + step)]
			for c in _cells(k, (a.x + z.x) * 0.5, (a.z + z.z) * 0.5, atan2(z.x - a.x, z.z - a.z), hw, Vector2(z.x - a.x, z.z - a.z).length() * 0.5 + 3.0):
				taken[c] = 1
	# lots waiting for a building stay open
	for cid in _sim.zones.seg_cells.get(seg["id"], []):
		var zc: Dictionary = _sim.zones.cells.get(cid, {})
		if zc.is_empty() or int(zc["zone"]) == 0:
			continue
		var p: Vector3 = zc["pos"]
		var ix := int(floor((p.x - float(k.x) * TILE) / CELL))
		var iz := int(floor((p.z - float(k.y) * TILE) / CELL))
		if ix >= 0 and iz >= 0 and ix < N and iz < N:
			taken[iz * N + ix] = 1
	_job["taken"] = taken

static func _h(x: int, z: int, salt: int) -> float:
	return float(hash(Vector3i(x, z, salt)) & 0xffff) / 65535.0

func _free(k: Vector2i, x: float, z: float, claim: bool) -> bool:
	var ix := int(floor((x - float(k.x) * TILE) / CELL))
	var iz := int(floor((z - float(k.y) * TILE) / CELL))
	if ix < 0 or iz < 0 or ix >= N or iz >= N:
		return false
	var taken: PackedByteArray = _job["taken"]
	if taken[iz * N + ix] != 0:
		return false
	if claim:
		taken[iz * N + ix] = 1
		_job["taken"] = taken
	return true

func _add(species: String, x: float, z: float, yaw: float, sc: float, col: Color) -> void:
	var y := TerrainField.sample_height(x, z)
	if y < TerrainField.WATER_LEVEL + 0.8:
		return
	if not (_job["out"] as Dictionary).has(species):
		_job["out"][species] = []
	_job["out"][species].append([Vector3(x, y, z), yaw, sc, col])

func _plant(k: Vector2i) -> void:
	_job["out"] = {}
	# rows behind the buildings: parked cars at shops, offices and works, trees at homes
	for b in (_index.get(k, {}) as Dictionary).values():
		var kind: Array = CityGround.KINDS.get(b["type"], CityGround.CIVIC)
		if str(b["type"]) in ["park", "wind", "solar", "airport", "seaport", "apt_complex"] or b["status"] == "building":
			continue
		var p: Vector3 = b["pos"]
		var yaw: float = b["yaw"]
		var r := Vector2(cos(yaw), -sin(yaw))
		var f := Vector2(sin(yaw), cos(yaw))
		var hw := float(b["w"]) * 0.5
		var hd := float(b["d"]) * 0.5
		var bid: int = b["id"]
		if float(kind[0]) > float(kind[1]):
			if not cars:
				continue
			var n := int((hw * 2.0 - 1.0) / 2.75)
			for i in range(n):
				var q := Vector2(p.x, p.z) + r * ((float(i) - float(n - 1) * 0.5) * 2.75) - f * (hd + 4.6)
				if _h(bid, i, 3) < 0.66 and _free(k, q.x, q.y, false):
					var ci := int(_h(bid, i, 5) * 8.99)
					_add("car", q.x, q.y, yaw + (PI if _h(bid, i, 7) < 0.5 else 0.0), 1.0, CityRenderer.CAR_PALETTE[ci])
		else:
			var n := maxi(1, int(hw * 2.0 / 8.0))
			for i in range(n):
				var q := Vector2(p.x, p.z) + r * ((float(i) - float(n - 1) * 0.5) * 8.0 + (_h(bid, i, 11) - 0.5) * 2.0) - f * (hd + 3.6 + _h(bid, i, 12) * 1.5)
				if _h(bid, i, 13) < 0.72 * density and _free(k, q.x, q.y, true):
					_tree(q.x, q.y, bid, i)
	var use: PackedByteArray = _job["use"]
	var x0 := k.x * N
	var z0 := k.y * N
	for iz in range(N):
		for ix in range(N):
			var u := use[iz * N + ix]
			if u == 0:
				continue
			var gx := x0 + ix
			var gz := z0 + iz
			var h := _h(gx, gz, 1)
			var p_tree := (0.17 if u == YARD else (0.035 if u == PAVED else 0.03)) * density
			var p_bush := 0.0 if lite else (0.13 if u == YARD else 0.02) * density
			if h > p_tree + p_bush:
				continue
			var x := (float(gx) + 0.2 + 0.6 * _h(gx, gz, 2)) * CELL
			var z := (float(gz) + 0.2 + 0.6 * _h(gx, gz, 4)) * CELL
			if not _free(k, x, z, true):
				continue
			if h < p_tree:
				_tree(x, z, gx, gz)
			else:
				_add("bush", x, z, h * 90.0, 0.55 + 0.6 * _h(gx, gz, 6), CityRenderer.BUSH_PALETTE[int(_h(gx, gz, 8) * 0.999 * CityRenderer.BUSH_PALETTE.size())])

func _tree(x: float, z: float, a: int, b: int) -> void:
	var pick := _h(a, b, 21)
	var sc := 0.62 + 0.5 * _h(a, b, 22)
	var yaw := _h(a, b, 23) * TAU
	if pick < 0.24:
		_add("pine", x, z, yaw, sc * 0.85, CityRenderer.PINE_PALETTE[int(_h(a, b, 24) * 4.99)])
	else:
		_add("round", x, z, yaw, sc, CityRenderer.OAK_PALETTE[int(_h(a, b, 24) * 5.99)])

func _models() -> void:
	var trunk := BuildingBuilder.make_cyl(0.20, 0.34, 4.6)
	trunk.radial_segments = 5
	trunk.rings = 1
	if _b.leaf_cards:
		_set = {
			"round": [[DetailMeshes.crown("round", 3.4, 5.6), _b.mat_leaf, 5.7, true], [trunk, _b.mat_trunk, 2.1, false]],
			"pine": [[DetailMeshes.crown("cone", 3.0, 9.0), _b.mat_leaf_pine, 6.0, true], [trunk, _b.mat_trunk, 1.6, false]],
			"bush": [[DetailMeshes.crown("bush", 1.4, 2.0), _b.mat_leaf, 0.6, true]],
		}
	else:
		var ball := SphereMesh.new()
		ball.radius = 3.0; ball.height = 5.2
		ball.radial_segments = 6 if lite else 12; ball.rings = 4 if lite else 7
		var cone := BuildingBuilder.make_cone(2.8, 8.4)
		cone.radial_segments = 5 if lite else 9
		var shrub := SphereMesh.new()
		shrub.radius = 1.3; shrub.height = 1.9; shrub.radial_segments = 8; shrub.rings = 5
		_set = {"round": [[ball, _b.mat_oak, 5.6, true]], "pine": [[cone, _b.mat_pine, 5.6, true]], "bush": [[shrub, _b.mat_oak, 0.55, true]]}
		if not lite:
			_set["round"].append([trunk, _b.mat_trunk, 2.1, false])
			_set["pine"].append([trunk, _b.mat_trunk, 1.4, false])
	_set["car"] = [[DetailMeshes.vehicle("sedan"), _car_mat, 0.06, true]]

func _finish(k: Vector2i) -> void:
	if _set.is_empty():
		_models()
	var root: Node3D = null
	var org := Vector3((float(k.x) + 0.5) * TILE, 0.0, (float(k.y) + 0.5) * TILE)
	var out: Dictionary = _job["out"]
	for sp in out.keys():
		var list: Array = out[sp]
		for layer in _set[sp]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = bool(layer[3])
			mm.use_custom_data = sp == "car"
			mm.mesh = layer[0]
			mm.instance_count = list.size()
			for i in range(list.size()):
				var e: Array = list[i]
				var sc: float = e[2]
				mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, e[1]).scaled(Vector3(sc, sc, sc)), (e[0] as Vector3) - org + Vector3(0, float(layer[2]) * sc, 0)))
				if sp == "car":
					mm.set_instance_color(i, Color.WHITE)
					mm.set_instance_custom_data(i, e[3])
				elif layer[3]:
					mm.set_instance_color(i, e[3])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = layer[1]
			var small: bool = sp == "bush" or sp == "car" or not bool(layer[3])
			mmi.visibility_range_end = radius * (0.7 if small else 1.4)
			if lite or sp == "bush" or not bool(layer[3]):
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if root == null:
				root = Node3D.new()
				root.position = org
				add_child(root)
			root.add_child(mmi)
	if _tiles.get(k) != null:
		(_tiles[k] as Node).queue_free()
	_tiles[k] = root
