class_name NearView extends RefCounted

# Phones draw a town as plain blocks, merged by the half kilometre. Round the place the player looks at this puts the
# real models in their stead: cell by cell (128 m), merged as well, while the blocks of the same houses are folded away
# inside the big mesh (their corners go to one point), so nothing has to be built twice when the view moves on.

const CELL := 128.0            # (a whole number of cells makes a chunk of the renderer)

var on := false
var radius := 170.0            # metres round the point looked at
var from_dist := 420.0         # seen from further away the blocks are enough
var budget_usec := 2500
var r: CityRenderer
var cells: Dictionary = {}     # cell -> {"node": MeshInstance3D or null, "ids": {bid: spans}, "stale": bool}
var _job: Dictionary = {}      # {"k", "list", "i", "acc", "at", "ids", "mesh", "s"}

static func cell_at(p: Vector3) -> Vector2i:
	return Vector2i(int(floor(p.x / CELL)), int(floor(p.z / CELL)))

static func gap(k: Vector2i, p: Vector3) -> float:
	var dx := maxf(0.0, maxf(float(k.x) * CELL - p.x, p.x - float(k.x + 1) * CELL))
	var dz := maxf(0.0, maxf(float(k.y) * CELL - p.z, p.z - float(k.y + 1) * CELL))
	return Vector2(dx, dz).length()

func clear() -> void:
	cells.clear()              # (the nodes go with the world)
	_job = {}

func pending() -> bool:
	return not _job.is_empty()

# Once per frame. True when there is nothing left to do for this view.
func update(focus: Vector3, cam_dist: float, usec: int = -1) -> bool:
	if not on:
		return true
	var t0 := Time.get_ticks_usec()
	var spend := usec if usec >= 0 else budget_usec
	var close := cam_dist <= from_dist
	for k in cells.keys():
		if cam_dist > from_dist * 1.25 or gap(k, focus) > radius * 1.35 + 20.0:
			_drop(k)
	if not _job.is_empty() and (not close or gap(_job["k"], focus) > radius * 1.35 + 20.0):
		_job = {}
	if not close:
		return true
	while true:
		if _job.is_empty() and not _next(focus):
			return true
		if not _step(t0, spend) or Time.get_ticks_usec() - t0 > spend:
			return false
	return true

# The cell to make next: changed ones first, then the nearest
func _next(focus: Vector3) -> bool:
	var best := Vector2i.ZERO
	var bd := INF
	var lo := cell_at(focus - Vector3(radius, 0, radius))
	var hi := cell_at(focus + Vector3(radius, 0, radius))
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var k := Vector2i(x, z)
			var c: Dictionary = cells.get(k, {})
			if not c.is_empty() and not c["stale"]:
				continue
			var d := gap(k, focus) - (1000.0 if not c.is_empty() else 0.0)
			if d < bd and d <= radius:
				bd = d
				best = k
	if bd == INF:
		return false
	var list: Array = []
	var cs := r._chunk_size()
	var ch: Dictionary = r._schunks.get(Vector2i(int(floor((float(best.x) + 0.5) * CELL / cs)), int(floor((float(best.y) + 0.5) * CELL / cs))), {})
	if not ch.is_empty():
		for b in (ch["members"] as Dictionary).values():
			if cell_at(b["pos"]) == best:
				list.append(b)
	if cells.has(best):
		cells[best]["stale"] = false
	_job = {"k": best, "list": list, "i": 0, "acc": {}, "at": [], "ids": {}, "mesh": null, "s": 0}
	return true

# One house, or one surface on its way to the graphics chip. False: enough for this frame.
func _step(t0: int, spend: int) -> bool:
	var k: Vector2i = _job["k"]
	var origin := Vector3((float(k.x) + 0.5) * CELL, 0.0, (float(k.y) + 0.5) * CELL)
	var list: Array = _job["list"]
	var acc: Dictionary = _job["acc"]
	if int(_job["i"]) < list.size():
		var b: Dictionary = list[_job["i"]]
		_job["i"] += 1
		var B := r.B
		var was := [B.mobile_simple, B.simple, B.particles_enabled]
		B.mobile_simple = false
		B.simple = false
		B.particles_enabled = false
		B.collect_out = acc
		B.collect_xf = Transform3D(Basis(Vector3.UP, float(b["yaw"])), Vector3(b["pos"]) - origin)
		B.build_building(b).free()
		B.collect_out = null
		B.mobile_simple = was[0]
		B.simple = was[1]
		B.particles_enabled = was[2]
		_job["ids"][b["id"]] = spans_since(acc, _job["at"])
		return true
	if int(_job["s"]) < acc.size():
		if Time.get_ticks_usec() - t0 > spend / 3:
			return false               # (an upload is best alone in its frame)
		if _job["mesh"] == null:
			_job["mesh"] = ArrayMesh.new()
		var am: ArrayMesh = _job["mesh"]
		var mat: Material = acc.keys()[_job["s"]]
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BuildingBuilder.arrays_of(acc[mat]))
		am.surface_set_material(am.get_surface_count() - 1, mat)
		_job["s"] += 1
		return true
	_swap(k, origin)
	return true

func _swap(k: Vector2i, origin: Vector3) -> void:
	var ids: Dictionary = _job["ids"]
	var node: MeshInstance3D = null
	if _job["mesh"] != null:
		node = MeshInstance3D.new()
		node.name = "Near_%d_%d" % [k.x, k.y]
		node.mesh = _job["mesh"]
		node.position = origin
		if not r.shadow_proxies:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r._building_parent(origin).add_child(node)
	var old: Dictionary = cells.get(k, {})
	if not old.is_empty():
		_free(old)
		for bid in old["ids"]:
			if not ids.has(bid):
				_block(bid, true)
	cells[k] = {"node": node, "ids": ids, "stale": bool(old.get("stale", false))}
	for bid in ids:
		if r._schunk_of.has(bid):
			_block(bid, false)
		else:
			_hide(node, ids[bid])      # (it went while its neighbours were still being made)
	_job = {}

func _drop(k: Vector2i) -> void:
	var c: Dictionary = cells[k]
	cells.erase(k)
	_free(c)
	for bid in c["ids"]:
		_block(bid, true)

func _free(c: Dictionary) -> void:
	if c["node"] != null and is_instance_valid(c["node"]):
		(c["node"] as Node).queue_free()

# ---------------------------------------------------------------------------
# News from the renderer
# ---------------------------------------------------------------------------
# A building came, went or changed here
func touch(p: Vector3) -> void:
	var k := cell_at(p)
	if cells.has(k):
		cells[k]["stale"] = true
	if not _job.is_empty() and _job["k"] == k:
		_job = {}

# A house is no more: away with block and model at once, long before the meshes are made again
func gone(bid: int, p: Vector3) -> void:
	_block(bid, false)
	var c: Dictionary = cells.get(cell_at(p), {})
	if not c.is_empty() and c["ids"].has(bid):
		_hide(c["node"], c["ids"][bid])

# The merged blocks of this chunk are new: fold away what stands there as a model, and what has gone meanwhile
func chunk_ready(ch: Dictionary) -> void:
	for bid in ch["spans"]:
		var b: Dictionary = ch["members"].get(bid, {})
		var c: Dictionary = {} if b.is_empty() else cells.get(cell_at(b["pos"]), {})
		if b.is_empty() or (not c.is_empty() and c["ids"].has(bid)):
			_block(bid, false, ch)

# ---------------------------------------------------------------------------
# Vertices of single houses inside a merged mesh: [surface, first, count, surface, first, count, ...]
# ---------------------------------------------------------------------------
static func spans_since(acc: Dictionary, at: Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	var i := 0
	for m in acc:
		var n := (acc[m]["v"] as PackedVector3Array).size()
		if i >= at.size():
			at.append(0)
		if n > int(at[i]):
			out.append_array(PackedInt32Array([i, at[i], n - int(at[i])]))
			at[i] = n
		i += 1
	return out

func _block(bid: int, show: bool, ch: Dictionary = {}) -> void:
	if ch.is_empty():
		ch = r._schunks.get(r._schunk_of.get(bid, Vector2i(1 << 20, 0)), {})
	if ch.is_empty() or ch["node"] == null or not ch.get("spans", {}).has(bid):
		return
	_move(ch["node"], ch["spans"][bid], ch["verts"] if show else [])

func _hide(node: MeshInstance3D, spans: PackedInt32Array) -> void:
	if node != null and is_instance_valid(node):
		_move(node, spans, [])

# Without `verts` all corners go to the middle of the chunk and the triangles vanish
static func _move(node: MeshInstance3D, spans: PackedInt32Array, verts: Array) -> void:
	var rid := node.mesh.get_rid()
	for i in range(0, spans.size(), 3):
		var bytes: PackedByteArray
		if verts.is_empty():
			bytes.resize(spans[i + 2] * 12)
		else:
			bytes = (verts[spans[i]] as PackedVector3Array).slice(spans[i + 1], spans[i + 1] + spans[i + 2]).to_byte_array()
		RenderingServer.mesh_surface_update_vertex_region(rid, spans[i], spans[i + 1] * 12, bytes)
