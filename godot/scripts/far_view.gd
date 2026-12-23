class_name FarView extends RefCounted

# Distant city on phones. The map is split into 1 km tiles; a tile further from the camera than `dist` hides its
# detailed buildings and roads and shows two merged stand-ins instead: one instanced draw of plain boxes (one or
# more per building, coloured like the real facades) and one flat road mesh. A metropolis seen from above then
# costs a couple of draw calls per square kilometre instead of dozens.

const TILE := 1024.0
const FROM_BUILDINGS := 1200     # smaller towns keep their full models at every distance
const STRIDE := 16               # floats per box: 3x4 transform + colour
const ROADS_AHEAD := 400.0        # full roads are prepared this much before a tile comes near
const REBUILD_GAP_MS := 400      # roads stream in area by area: collect a few before merging again

var on := false                  # set when the world is built
var dist := 900.0                # metres from the camera to the nearest edge of a tile
var buildings_root: Node3D
var roads_root: Node3D
var tiles: Dictionary = {}       # Vector2i -> {near, rnear, boxes, road: nodes; far: bool; bids, areas: {}; msec}
var parts: Dictionary = {}       # bid -> PackedFloat32Array of boxes, relative to the tile
var road_parts: Dictionary = {}  # road area -> {"v": PackedVector3Array, "uv": PackedVector2Array, "box": PackedFloat32Array}
var _dirty: Dictionary = {}      # tile -> true
var _tile_of: Dictionary = {}    # bid -> tile
var _box_mat: ShaderMaterial
var _road_mat: ShaderMaterial
var _box: ArrayMesh
var _wait := 0.0
var _lite_tile: Dictionary = {}    # road area made as a stand-in only -> its tile
var _cam := Vector3.ZERO

static func tile_at(p: Vector3) -> Vector2i:
	return Vector2i(int(floor(p.x / TILE)), int(floor(p.z / TILE)))

static func origin_of(k: Vector2i) -> Vector3:
	return Vector3((float(k.x) + 0.5) * TILE, 0.0, (float(k.y) + 0.5) * TILE)

func clear() -> void:
	tiles.clear()
	parts.clear()
	road_parts.clear()
	_dirty.clear()
	_tile_of.clear()
	_lite_tile.clear()

# The road nodes were cleared by the caller: forget them
func clear_roads() -> void:
	road_parts.clear()
	for k in tiles.keys():
		var t: Dictionary = tiles[k]
		t["rnear"] = null
		t["road"] = null
		t["areas"] = {}
		t["lite"] = {}
		_dirty[k] = true
	_lite_tile.clear()

func _tile(k: Vector2i) -> Dictionary:
	if not tiles.has(k):
		tiles[k] = {"near": null, "rnear": null, "boxes": null, "road": null, "far": false, "bids": {}, "areas": {}, "lite": {}, "msec": 0}
	return tiles[k]

func _group(k: Vector2i, slot: String, root: Node3D) -> Node3D:
	var t := _tile(k)
	if t[slot] == null:
		var n := Node3D.new()
		n.name = "Tile_%d_%d" % [k.x, k.y]
		n.visible = not t["far"]
		root.add_child(n)
		t[slot] = n
	return t[slot]

# Parents for the detailed nodes
func buildings_near(k: Vector2i) -> Node3D:
	return _group(k, "near", buildings_root)

func roads_near(k: Vector2i) -> Node3D:
	return _group(k, "rnear", roads_root)

func set_building(bid: int, k: Vector2i, boxes: PackedFloat32Array) -> void:
	if _tile_of.has(bid) and _tile_of[bid] != k:
		drop_building(bid)
	parts[bid] = boxes
	_tile_of[bid] = k
	_tile(k)["bids"][bid] = true
	_dirty[k] = true

func drop_building(bid: int) -> void:
	if not _tile_of.has(bid):
		return
	var k: Vector2i = _tile_of[bid]
	_tile_of.erase(bid)
	parts.erase(bid)
	(tiles[k]["bids"] as Dictionary).erase(bid)
	_dirty[k] = true

func _area(area: Vector2i, k: Vector2i) -> Dictionary:
	if not road_parts.has(area):
		road_parts[area] = {"v": PackedVector3Array(), "uv": PackedVector2Array(), "box": PackedFloat32Array(), "tile": k}
		_tile(k)["areas"][area] = true
	_dirty[k] = true
	return road_parts[area]

func set_road_boxes(area: Vector2i, k: Vector2i, boxes: PackedFloat32Array) -> void:
	if not boxes.is_empty():
		_area(area, k)["box"] = boxes

func drop_road_area(area: Vector2i) -> void:
	if _lite_tile.has(area):   # (an area with nothing but tunnels has no stand-in, only this mark)
		var lk: Vector2i = _lite_tile[area]
		_lite_tile.erase(area)
		(tiles[lk]["lite"] as Dictionary).erase(area)
		_dirty[lk] = true
	if not road_parts.has(area):
		return
	var k: Vector2i = road_parts[area]["tile"]
	road_parts.erase(area)
	(tiles[k]["areas"] as Dictionary).erase(area)
	_dirty[k] = true

# A road as flat strips: asphalt from junction centre to junction centre, sidewalks between the trimmed ends
func add_road(area: Vector2i, k: Vector2i, net: RoadNetwork, seg: Dictionary, spec: Dictionary, t0: float, t1: float) -> void:
	if int(seg.get("elev", 0)) < 0:
		return
	var a := _area(area, k)
	var org := origin_of(k)
	var n := clampi(int(ceil(float(seg["length"]) / 24.0)), 1, 14)
	var hw: float = float(spec["asphalt_w"]) * 0.5
	var out: float = hw + float(spec["sidewalk_w"])
	var walk: bool = spec["sidewalks"]
	var tone := 2.0 if spec.get("ped_only", false) else 0.0
	var v: PackedVector3Array = a["v"]
	var uv: PackedVector2Array = a["uv"]
	var prev: Array = []
	for i in range(n + 1):
		var t := float(i) / float(n)
		var c := net.sample_pos(seg, t)
		var r := net.sample_right(seg, t)
		c.y = RoadNetwork.deck_y(seg, c, r) + 0.7
		c -= org
		var cur := [c - r * out, c - r * hw, c + r * hw, c + r * out, t]
		if i > 0:
			_strip(v, uv, prev[1], prev[2], cur[1], cur[2], tone)
			if walk and t > t0 and float(prev[4]) < t1:
				_strip(v, uv, prev[0], prev[1], cur[0], cur[1], 1.0)
				_strip(v, uv, prev[2], prev[3], cur[2], cur[3], 1.0)
		prev = cur
	a["v"] = v
	a["uv"] = uv

static func _strip(v: PackedVector3Array, uv: PackedVector2Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tone: float) -> void:
	v.append(a); v.append(c); v.append(b)
	v.append(b); v.append(c); v.append(d)
	var u := Vector2(tone, 0.0)
	for _i in range(6):
		uv.append(u)

# ---------------------------------------------------------------------------

static func distance_to(k: Vector2i, cam_pos: Vector3) -> float:
	var x0 := float(k.x) * TILE
	var z0 := float(k.y) * TILE
	return cam_pos.distance_to(Vector3(clampf(cam_pos.x, x0, x0 + TILE), clampf(cam_pos.y, 0.0, 120.0), clampf(cam_pos.z, z0, z0 + TILE)))

# Road areas start out with the flat stand-in only; the full roads are made when the camera comes near
func wants_roads(k: Vector2i) -> bool:
	return distance_to(k, _cam) < dist + ROADS_AHEAD

func mark_lite(area: Vector2i, k: Vector2i) -> void:
	_tile(k)["lite"][area] = true
	_lite_tile[area] = k
	_dirty[k] = true

func lite_areas_near() -> Array:
	var out: Array = []
	for k in tiles.keys():
		if not (tiles[k]["lite"] as Dictionary).is_empty() and wants_roads(k):
			out.append_array((tiles[k]["lite"] as Dictionary).keys())
	return out

func _process_tiles(cam_pos: Vector3) -> void:
	_cam = cam_pos
	for k in tiles.keys():
		var t: Dictionary = tiles[k]
		var d := distance_to(k, cam_pos)
		var far: bool = int(t["msec"]) > 0 and d > dist * (0.92 if t["far"] else 1.0)
		if far != t["far"]:
			t["far"] = far
			_show(t)

func _show(t: Dictionary) -> void:
	var flat: bool = t["far"] or not (t["lite"] as Dictionary).is_empty()   # keep the flat roads until all full ones are there
	for e in [["near", not t["far"]], ["boxes", t["far"]], ["rnear", not flat], ["road", flat]]:
		if t[e[0]] != null and is_instance_valid(t[e[0]]):
			(t[e[0]] as Node3D).visible = e[1]

# Once a frame: at most one tile is merged again, unless forced
func update(delta: float, cam_pos: Vector3, force: bool = false) -> void:
	if not on:
		return
	var now := Time.get_ticks_msec()
	for k in _dirty.keys():
		if not tiles.has(k):
			_dirty.erase(k)
			continue
		if not force and now - int(tiles[k]["msec"]) < REBUILD_GAP_MS:
			continue
		_dirty.erase(k)
		_rebuild(k)
		if not force:
			break
	_wait -= delta
	if force or _wait <= 0.0:
		_wait = 0.1
		_process_tiles(cam_pos)

func pending() -> int:
	return _dirty.size()

func _rebuild(k: Vector2i) -> void:
	var t: Dictionary = tiles[k]
	t["msec"] = Time.get_ticks_msec()
	var buf := PackedFloat32Array()
	for bid in t["bids"].keys():
		buf.append_array(parts[bid])
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	for area in t["areas"].keys():
		var a: Dictionary = road_parts[area]
		buf.append_array(a["box"])
		v.append_array(a["v"])
		uv.append_array(a["uv"])
	if t["boxes"] == null:
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Far_%d_%d" % [k.x, k.y]
		mmi.position = origin_of(k)
		mmi.material_override = _boxes_mat()
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		buildings_root.add_child(mmi)
		t["boxes"] = mmi
	var mm: MultiMesh = null
	if not buf.is_empty():
		mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _box_mesh()
		mm.instance_count = buf.size() / STRIDE
		mm.buffer = buf
	(t["boxes"] as MultiMeshInstance3D).multimesh = mm
	if t["road"] == null:
		var mi := MeshInstance3D.new()
		mi.name = "FarRoad_%d_%d" % [k.x, k.y]
		mi.position = origin_of(k)
		mi.material_override = _roads_mat()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		roads_root.add_child(mi)
		t["road"] = mi
	var am: ArrayMesh = null
	if not v.is_empty():
		am = ArrayMesh.new()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_TEX_UV] = uv
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	(t["road"] as MeshInstance3D).mesh = am
	_show(t)

func _boxes_mat() -> ShaderMaterial:
	if _box_mat == null:
		_box_mat = ShaderMaterial.new()
		_box_mat.shader = load("res://shaders/far_city.gdshader")
	return _box_mat

func _roads_mat() -> ShaderMaterial:
	if _road_mat == null:
		_road_mat = ShaderMaterial.new()
		_road_mat.shader = load("res://shaders/far_road.gdshader")
	return _road_mat

# Unit cube without its underside
func _box_mesh() -> ArrayMesh:
	if _box != null:
		return _box
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var idx := PackedInt32Array()
	for n in [Vector3.UP, Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var u: Vector3 = Vector3.RIGHT if n == Vector3.UP else Vector3.UP.cross(n)
		var w: Vector3 = n.cross(u)
		var b := v.size()
		for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			v.append((n + u * c.x + w * c.y) * 0.5)
			nn.append(n)
		for i in [0, 2, 1, 0, 3, 2]:
			idx.append(b + i)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_INDEX] = idx
	_box = ArrayMesh.new()
	_box.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _box
