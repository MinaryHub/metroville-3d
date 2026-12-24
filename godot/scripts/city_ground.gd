class_name CityGround
extends Node

# Where the city meets the land. The GPU draws a top-down map of the built-up area from the buildings and roads:
# red = hard standing (yards, forecourts), green = kept gardens and courtyards, blue = street light and how built-up
# the place is. The terrain shader turns it into the ground between the buildings, which used to be meadow right up
# to every wall, and lights it at night. One draw call per change, a single texture read per ground pixel.

const MIN_SPAN := 2048.0
const LIGHT_REACH := 46.0
const FLOATS := 16            # per instance: 2D transform (8), colour (4), custom (4)
const WAIT := 0.6             # seconds of quiet before a change is drawn
const WAIT_BUSY := 3.0        # ... but at most this long while the city keeps changing

# hard standing, garden, light, soft edge (m)
const HOME := [0.10, 0.95, 0.55, 13.0]
const FLATS := [0.25, 0.95, 0.75, 20.0]
const SHOPS := [0.95, 0.10, 0.95, 11.0]
const TOWERS := [1.00, 0.15, 1.00, 16.0]
const WORKS := [1.00, 0.0, 0.60, 15.0]
const CIVIC := [0.75, 0.60, 0.80, 16.0]
const GREEN := [0.0, 1.0, 0.30, 12.0]
const RURAL := [0.45, 0.15, 0.12, 9.0]
const KINDS := {
	"res_low": HOME, "res_mid": HOME, "res_high": FLATS, "apt_complex": FLATS, "tower_res": FLATS, "mixed": SHOPS,
	"com_low": SHOPS, "com_high": TOWERS, "office": TOWERS, "tower": TOWERS, "landmark": TOWERS, "market": SHOPS,
	"convention": TOWERS, "ktx": TOWERS, "ballpark": TOWERS, "plaza": TOWERS, "metro_station": SHOPS,
	"ind": WORKS, "coal_plant": WORKS, "gas_plant": WORKS, "cargo_terminal": WORKS, "cargo_rail": WORKS,
	"seaport": WORKS, "airport": WORKS, "transfer_station": WORKS, "incinerator": WORKS,
	"park": GREEN, "sports_park": GREEN, "botanical": GREEN,
	"wind": RURAL, "solar": RURAL, "landfill": RURAL, "sewage": RURAL, "sewage_regional": RURAL, "water": RURAL,
	"reservoir": RURAL, "drain_pump": RURAL, "kwater": RURAL, "substation": RURAL,
}

var origin := Vector2.ZERO    # world x/z of the map's corner
var span := 0.0               # metres covered; 0 = nothing drawn yet
var enabled := true
var _sim: CitySimulation
var _mats: Array = []
var _vp: SubViewport
var _node: MultiMeshInstance2D
var _mm: MultiMesh
var _dirty := false
var _since := 0.0             # seconds since the first undrawn change
var _quiet := 0.0             # seconds since the latest change
var _job := {}
var _buf := PackedFloat32Array()
var _sent := -1               # frame of the first write; the same data goes in once more after it (see _finish)

func setup(sim: CitySimulation, mats: Array, size_px: int) -> void:
	_sim = sim
	_mats = mats
	_vp = SubViewport.new()
	_vp.size = Vector2i(size_px, size_px)
	_vp.disable_3d = true
	_vp.gui_disable_input = true
	_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	add_child(_vp)
	var back := ColorRect.new()
	back.color = Color(0, 0, 0, 1)
	back.size = Vector2(size_px, size_px)
	_vp.add_child(back)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_2D
	_mm.use_colors = true
	_mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	_mm.mesh = q
	_node = MultiMeshInstance2D.new()
	_node.multimesh = _mm
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/city_ground.gdshader")
	_node.material = m
	_vp.add_child(_node)
	for mt in _mats:
		(mt as ShaderMaterial).set_shader_parameter("city_tex", _vp.get_texture())

func resize(size_px: int) -> void:
	if _vp == null or _vp.size.x == size_px:
		return
	_vp.size = Vector2i(size_px, size_px)
	(_vp.get_child(0) as ColorRect).size = Vector2(size_px, size_px)
	mark()

# Something was built, removed or changed
func mark() -> void:
	if not _dirty:
		_dirty = true
		_since = 0.0
	_quiet = 0.0

# The whole map at once (behind the loading screen, scripted screenshots)
func rebuild_now() -> void:
	_dirty = false
	_begin()
	_step(1 << 40)
	_show()

func busy() -> bool:
	return _dirty or not _job.is_empty() or _sent >= 0

func _process(delta: float) -> void:
	if _sent >= 0:
		if Engine.get_frames_drawn() > _sent:
			_sent = -1
			if _mm.instance_count > 0:
				_mm.buffer = _buf
			_buf = PackedFloat32Array()
			_show()
		return
	if not _job.is_empty():
		_step(900)
		return
	if not _dirty or not enabled:
		return
	_since += delta
	_quiet += delta
	if _quiet >= WAIT or _since >= WAIT_BUSY:
		_dirty = false
		_begin()

func _begin() -> void:
	# The area worth covering: everything built, in steps so that a growing town does not move the map every time
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for b in _sim.buildings:
		var p: Vector3 = b["pos"]
		lo.x = minf(lo.x, p.x); lo.y = minf(lo.y, p.z)
		hi.x = maxf(hi.x, p.x); hi.y = maxf(hi.y, p.z)
	var c := Vector2(TerrainField.WORLD_CENTER, TerrainField.WORLD_CENTER)
	if lo.x == INF:
		lo = c
		hi = c
	var need := maxf(hi.x - lo.x, hi.y - lo.y) + 500.0
	var s := MIN_SPAN
	while s < need and s < TerrainField.WORLD_SIZE:
		s *= 1.5
	s = minf(s, TerrainField.WORLD_SIZE)
	var mid := ((lo + hi) * 0.5 / 128.0).round() * 128.0
	_sent = -1
	_job = {"o": mid - Vector2(s, s) * 0.5, "s": s, "bi": 0, "ri": 0, "segs": _sim.roads.segments.keys(), "n": 0}
	_buf = PackedFloat32Array()

func _put(p: Vector2, yaw: float, hw: float, hd: float, col: Color, edge: float, reach: float) -> void:
	var c := cos(yaw)
	var s := sin(yaw)
	# the world's x/z seen from above: a turn by yaw about the vertical is a turn by -yaw on the page
	_buf.append_array(PackedFloat32Array([
		c, s, 0.0, p.x, -s, c, 0.0, p.y,
		col.r, col.g, col.b, 1.0, hw, hd, edge, reach]))
	_job["n"] = int(_job["n"]) + 1

func _step(budget_usec: int) -> void:
	var t0 := Time.get_ticks_usec()
	var bs: Array = _sim.buildings
	var i: int = _job["bi"]
	while i < bs.size():
		var b: Dictionary = bs[i]
		i += 1
		var k: Array = KINDS.get(b["type"], CIVIC)
		var p: Vector3 = b["pos"]
		var hw := float(b["w"]) * 0.5
		var hd := float(b["d"]) * 0.5
		var tall := clampf(float(b["h"]) / 60.0, 0.0, 1.0)
		_put(Vector2(p.x, p.z), float(b["yaw"]), hw, hd, Color(k[0], k[1], float(k[2]) * (0.35 + 0.35 * tall)), float(k[3]), LIGHT_REACH + 40.0 * tall)
		if i % 32 == 0 and Time.get_ticks_usec() - t0 > budget_usec:
			_job["bi"] = i
			return
	_job["bi"] = i
	var segs: Array = _job["segs"]
	var r: int = _job["ri"]
	while r < segs.size():
		var seg: Dictionary = _sim.roads.segments.get(segs[r], {})
		r += 1
		if not seg.is_empty() and not bool(seg["is_bridge"]) and int(seg.get("elev", 0)) == 0:
			_put_road(seg)
		if r % 16 == 0 and Time.get_ticks_usec() - t0 > budget_usec:
			_job["ri"] = r
			return
	_job["ri"] = r
	_finish()

func _put_road(seg: Dictionary) -> void:
	var poly: PackedVector3Array = seg["poly"]
	var spec: Dictionary = RoadNetwork.ROAD_SPECS[seg["type"]]
	var hw := RoadNetwork.half_total_width(seg["type"])
	var lit := 0.34 if bool(spec["sidewalks"]) else 0.10
	# straight stretches as one piece, bends in a few
	var n := poly.size() - 1
	var a := Vector2(poly[0].x, poly[0].z)
	var z := Vector2(poly[n].x, poly[n].z)
	var m := Vector2(poly[n / 2].x, poly[n / 2].z)
	var bend := absf((m - a).cross((z - a).normalized())) if a.distance_to(z) > 1.0 else 9.0
	var parts := 1 if bend < 0.8 else (4 if bend < 12.0 else 8)
	for i in range(parts):
		var pa := poly[n * i / parts]
		var pb := poly[n * (i + 1) / parts]
		var u := Vector2(pa.x, pa.z)
		var v := Vector2(pb.x, pb.z)
		var d := v - u
		var ln := d.length()
		if ln < 0.5:
			continue
		# length along local y (world z when yaw = 0)
		_put((u + v) * 0.5, atan2(d.x, d.y), hw, ln * 0.5, Color(0.42, 0.0, lit), 7.0, 30.0)

func _finish() -> void:
	var n: int = _job["n"]
	origin = _job["o"]
	span = _job["s"]
	_job = {}
	if _mm.instance_count != n:
		_mm.instance_count = n
	if n > 0:
		_mm.buffer = _buf
	# With temporal anti-aliasing on, the engine keeps two copies of every such buffer and writes them in turn, frame by
	# frame, but 2D drawing only ever reads the first. So the data is written in two frames, and drawn after the second.
	_sent = Engine.get_frames_drawn()

func _show() -> void:
	var k := float(_vp.size.x) / span
	_node.transform = Transform2D(Vector2(k, 0), Vector2(0, k), -origin * k)
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	for mt in _mats:
		(mt as ShaderMaterial).set_shader_parameter("city_rect", Vector4(origin.x, origin.y, span, 1.0 if _mm.instance_count > 0 else 0.0))
