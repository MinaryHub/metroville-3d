class_name TrafficFlow
extends RefCounted

# How vehicles move through the streets: each one follows the vehicle ahead in its lane, brakes for red lights, drives into a
# junction only when the way across is clear and there is room behind it, and takes corners on a curve instead of over the
# middle of the crossing. A vehicle is a Dictionary of the simulation ("segs", "nodes", "idx", "pos", "dir", …); what its
# driving needs from one frame to the next is kept in a Car under "car".

const GAP := 1.9              # metres between two bumpers in a queue
const ACCEL := 3.6            # m/s2
const BRAKE := 4.5
const SIDE := 4.5             # m/s2 sideways: how fast a corner is taken
const PATIENCE := 7.0         # seconds a vehicle lets others go first before it drives on regardless
const LOST := 45.0            # seconds at a standstill without a red light after which a car gives up its trip
const PARKING := 0.7          # seconds to pull out of the traffic at the end of a trip
const HALT := 2.6             # seconds at a bus stop
const SIREN := 15             # "lane" of vehicles under siren: along the middle of the street, past the queues
const HURRY := 2.1            # how much faster than others they take a corner
const HALF := {"bus": 5.8, "truck": 3.4, "cargo": 3.4, "garbage": 3.4, "fire": 3.8, "ambulance": 2.7}   # half lengths
const FRESH := 9              # frames after which a vehicle that no longer moves with the others is taken for gone
const MAX_WAYS := 6000

enum { CLEAR, RED, FULL, TAKEN }

var roads: RoadNetwork
var frame := 0
var clock := 0.0
var half_cycle := 10.0
var focus := Vector3.ZERO     # vehicles are moved every frame around this point and every fourth frame farther away
var near_r2 := INF
var tail := {}                # lane -> Car that was the last to enter it
var ways := {}                # lane before << 32 | lane after -> Way
var rims := {}                # segment -> metres taken by the junction at its start and at its end
var crossing := {}            # junction -> Cars that may cross it, or have not cleared it yet
var next_up := {}             # junction -> Car that has waited so long that it goes next
var sirens := {}              # segment -> frame in which a siren was last heard there

# The way from one lane across a junction into another one
class Way:
	var id: int
	var from_key: int
	var to_key: int
	var to_sid: int
	var a: Vector3            # a Bezier curve from the edge of the junction …
	var b: Vector3
	var c: Vector3
	var d: Vector3            # … to the edge on the other side
	var rise := 0.0           # how far the middle of the junction lies above the line between the two
	var s0: float             # metres before the node where it starts, and behind it where it ends
	var s1: float
	var top := 99.0           # m/s
	var short := 0.0          # share by which the curve is shorter than the way over the node (s0 + s1); negative: longer
	var trace := PackedVector2Array()
	var meets := {}           # other Way -> does it come too close?

	func at(u: float) -> Vector3:
		var p := a.bezier_interpolate(b, c, d, u)
		p.y += rise * 4.0 * u * (1.0 - u)
		return p

	# How much closer two places are than their distances from the node (negative: before it) suggest
	func saved(from: float, to: float) -> float:
		return (clampf(to, -s0, s1) - clampf(from, -s0, s1)) * short

class Car:
	var id: int
	var half := 2.3
	var siren := false
	var bus := false
	var alive := true
	var frame := 0
	var owed := 0.0           # seconds not driven yet (far from the camera)
	# the street it is on
	var sid := -1
	var seg: Dictionary
	var forward := true
	var lane := 0
	var key := -1
	var pts: PackedVector3Array
	var length := 1.0
	var x := 0.0              # metres from the start of the street
	var speed := 0.0
	var top := 14.0
	var ahead: Car            # the vehicle in front, in the same lane
	# the junction at its end
	var node := -1
	var way: Way              # null: the trip ends on this street
	var stop_x := 0.0         # where to wait (or to end the trip)
	var gate := 0             # 0: a bend, 1: a junction, 2: a motorway junction on the main road, 3: … joining it
	var lit := false
	var holds := false        # may cross
	var patience := PATIENCE
	var wait := 0.0           # seconds it has let others go first
	var still := 0.0          # seconds at a standstill
	var red := false
	# the junction it comes from, until it is out of it
	var way_in: Way
	var node_in := -1
	# kerb, bus stop, making way
	var halt_x := -1.0
	var halt_t := 0.0
	var parks := false
	var parking := -1.0
	var size := 1.0
	var shift := 0.0

	# Drives for `dt` seconds; true at the end of the route
	func drive(flow: TrafficFlow, v: Dictionary, dt: float, haste: float) -> bool:
		frame = flow.frame
		if parking >= 0.0:
			return _pull_out(v, dt)
		var vmax := top * haste
		var brake := BRAKE * 2.4 if siren else BRAKE
		var aside := 0.0
		if siren or lane == SIREN:
			flow.sirens[sid] = frame
			if siren and way != null:
				flow.sirens[way.to_sid] = frame
		elif not flow.sirens.is_empty() and frame - int(flow.sirens.get(sid, -99)) < FRESH:
			vmax *= 0.5
			aside = 0.8
		var free := 1e6          # metres to the vehicle ahead, and its speed
		var pace := 0.0
		var stop := 1e6          # metres to the place where it has to stop
		var was_red := red
		red = false
		while ahead != null and (not ahead.alive or frame - ahead.frame > FRESH):
			ahead = ahead.ahead      # it has left the lane half-way: behind whatever it was following
		if ahead != null and not siren:
			var a := ahead
			if a.key == key:
				free = a.x - a.half - half - GAP - x
				if way_in != null:
					free -= way_in.saved(x, a.x)
				if a.way != null and a.x > length - a.way.s0:
					free -= a.way.saved(x - length, a.x - length)
				pace = a.speed
				red = a.red
			elif a.way_in != null and a.way_in.from_key == key:
				free = length - x + a.x - a.half - half - GAP - a.way_in.saved(x - length, a.x)      # just around the corner
				pace = a.speed
			else:
				ahead = null
		var line := stop_x - x
		if way == null:
			stop = line
		else:
			if not holds:
				if gate == 0:
					holds = true
				elif siren:
					if line < 45.0:
						flow.let_in(self)
				elif line < -0.6:
					flow.let_in(self)
				elif line < speed * speed * 0.14 + speed * dt + 5.0:
					var why := RED if was_red else TAKEN
					if speed > 0.05 or (frame + id) % 3 == 0 or not (was_red or wait > 0.0):
						why = flow.may_cross(self)
					if why == CLEAR:
						flow.let_in(self)
					else:
						if why == RED:
							red = true
							wait = 0.0
						else:
							wait += dt
						stop = line
			var to_curve := length - way.s0 - x
			var corner := way.top * HURRY if siren else way.top
			if corner < vmax and to_curve < 60.0:
				vmax = minf(vmax, sqrt(corner * corner + 2.0 * brake * maxf(0.0, to_curve)))
			if holds and ahead == null and not siren:
				var t: Car = flow.tail.get(way.to_key)
				if t != null and t.alive and t.key == way.to_key and frame - t.frame <= FRESH and t != self:
					var room := length - x + t.x - t.half - half - GAP - way.saved(x - length, t.x)
					if room < free:
						free = room
						pace = t.speed
		if way_in != null:
			if x < way_in.s1:
				vmax = minf(vmax, way_in.top * HURRY if siren else way_in.top)
			elif x > way_in.s1 + half * 0.7:
				way_in = null
		if halt_x >= 0.0:
			stop = minf(stop, halt_x - x)
			if halt_x - x < 0.4:
				halt_t -= dt
				if halt_t <= 0.0:
					halt_x = -1.0
		# speed: never more than what still stops in time
		if free < 90.0:
			vmax = minf(vmax, sqrt(pace * pace + 2.0 * brake * maxf(0.0, free)))
		if stop < 90.0:
			vmax = minf(vmax, sqrt(2.0 * brake * maxf(0.0, stop)))
		speed = minf(vmax, speed + (ACCEL * 3.0 if siren else ACCEL) * dt)
		var go := minf(speed * dt, maxf(0.0, minf(free, stop)))
		x += go
		if go < 0.02 * dt:
			speed = 0.0
			still = 0.0 if red or halt_x >= 0.0 else still + dt
			if still > LOST and not siren:
				still = 0.0
				if parks:
					parking = 0.0          # nothing moves here: this car gives up
				elif ahead != null:
					ahead = null
		else:
			still = 0.0
		if way == null:
			if x > stop_x - 0.5:
				if parks:
					parking = 0.0
				else:
					_show(v, aside, dt)
					return true
		elif x >= length and not flow.go_on(self, v):
			return true
		_show(v, aside, dt)
		return false

	# Position and heading on the lane, or on the curve across a junction
	func _show(v: Dictionary, aside: float, dt: float) -> void:
		var p: Vector3
		var d: Vector3
		if way_in != null and x < way_in.s1:
			var u := (way_in.s0 + x) / (way_in.s0 + way_in.s1)
			p = way_in.at(u)
			d = way_in.a.bezier_derivative(way_in.b, way_in.c, way_in.d, u)
		elif way != null and x > length - way.s0:
			var u := (x - length + way.s0) / (way.s0 + way.s1)
			p = way.at(u)
			d = way.a.bezier_derivative(way.b, way.c, way.d, u)
		else:
			var m := pts.size() - 1
			var f := clampf(x / length, 0.0, 1.0) * float(m)
			var i := mini(int(f), m - 1)
			f -= float(i)
			p = pts[i].lerp(pts[i + 1], f)
			d = pts[i + 1] - pts[i]
			if f > 0.5 and i + 2 <= m:
				d = d.lerp(pts[i + 2] - pts[i + 1], f - 0.5)
			elif f < 0.5 and i >= 1:
				d = (pts[i] - pts[i - 1]).lerp(d, f + 0.5)
		if d.length_squared() > 1e-8:
			d = d.normalized()
			v["dir"] = d
		if size < 1.0:
			size = minf(1.0, size + dt * 2.2)
			v["size"] = size
			p += Vector3(-d.z, 0.0, d.x) * (1.0 - size) * 1.6
		if aside != shift:
			shift = move_toward(shift, aside, dt * 0.9)
		if shift > 0.01:
			p += Vector3(-d.z, 0.0, d.x) * shift
		v["pos"] = p
		v["t"] = clampf(x / length, 0.0, 1.0)

	# The end of a trip: off to the kerb, out of the way and out of sight
	func _pull_out(v: Dictionary, dt: float) -> bool:
		parking += dt
		alive = parking < 0.45      # until then, the ones behind wait
		var d: Vector3 = v["dir"]
		var k := clampf(parking / PARKING, 0.0, 1.0)
		v["pos"] = (v["pos"] as Vector3) + (d * 2.0 + Vector3(-d.z, 0.0, d.x) * 3.4) * minf(dt, PARKING)
		v["size"] = 1.0 - k * k
		return k >= 1.0

# ---------------------------------------------------------------------------
# Called by the simulation and the service fleet
# ---------------------------------------------------------------------------
func begin(net: RoadNetwork, sig_clock: float, half: float, at: Vector3, r2: float) -> void:
	roads = net
	clock = sig_clock
	half_cycle = half
	focus = at
	near_r2 = r2
	frame += 1
	if ways.size() > MAX_WAYS:
		ways.clear()

# Drives a vehicle for dt seconds, `haste` times as fast as others; true at the end of its route (or when that is gone)
func move(v: Dictionary, dt: float, haste: float = 1.0) -> bool:
	var c: Car = v.get("car")
	if c == null:
		if int(v["idx"]) >= (v["segs"] as Array).size() or not roads.segments.has(v["segs"][v["idx"]]):
			return true
		if haste > 2.0:
			put(v, 0.0, true, true)
		else:
			# out of sight until there is a gap in the traffic
			v["late"] = float(v.get("late", 0.0)) + dt
			if (dt < 0.2 and (frame + int(v["id"])) & 7 != 0) or not put(v, 0.0, float(v["late"]) > 12.0):
				return false
			v.erase("late")
		c = v["car"]
	elif c.siren != (haste > 2.0):
		c.siren = haste > 2.0      # (it changes lanes at the next junction)
		c.holds = false
		_aim(c, v)
	if near_r2 < INF:
		var p: Vector3 = v["pos"]
		if (p.x - focus.x) * (p.x - focus.x) + (p.z - focus.z) * (p.z - focus.z) > near_r2:
			c.owed += dt
			if (frame + c.id) & 3 != 0:
				return false
			dt = 0.0
		dt += c.owed
		c.owed = 0.0
	if (frame + c.id) & 63 == 0:
		c.top = _top_speed(c.seg, c.siren)
	return c.drive(self, v, dt, haste)

func _new_car(v: Dictionary, siren: bool) -> Car:
	var c := Car.new()
	c.id = int(v["id"])
	c.siren = siren
	c.bus = v.has("bus_line")
	c.parks = v.has("trip")
	c.half = float(HALF.get("bus" if c.bus else str(v.get("svc", "truck" if v["is_truck"] else "")), 2.3))
	c.frame = frame
	v["car"] = c
	return c

# Puts a vehicle on the first street of its route, `at` (0..1) of the way along. With no gap in the traffic for it the
# answer is false, or it squeezes in all the same (`force`)
func put(v: Dictionary, at: float, force: bool = false, siren: bool = false) -> bool:
	var i: int = v["idx"]
	var segs: Array = v["segs"]
	if i >= segs.size() or not roads.segments.has(segs[i]):
		return false
	var c := _new_car(v, siren)
	c.size = 0.05
	_place(c, v, 0.0)
	_aim(c, v)
	var lo := rim(c.seg).x if c.forward else rim(c.seg).y
	lo = minf(lo + c.half + 0.5, c.length * 0.5)
	var hi := maxf(lo, c.stop_x - 1.0)
	if c.ahead != null:
		hi = minf(hi, c.ahead.x - c.ahead.half - c.half - GAP - 1.0)
	if hi < lo:
		# behind the last one there is no room
		c.alive = false
		if not force:
			v.erase("car")
			return false
		c = _new_car(v, siren)
		c.size = 0.05
		_place(c, v, lo)
		_aim(c, v)
	c.x = clampf(at * c.length, lo, maxf(lo, hi))
	c._show(v, 0.0, 0.0)
	return true

# The junction a vehicle is heading for, -1 when it is not on the road
static func node_ahead(v: Dictionary) -> int:
	var c: Car = v.get("car")
	return c.node if c != null and c.alive else -1

# A new route for a vehicle, from the junction ahead of it (or from anywhere else, when it is not on the road yet)
func extend(v: Dictionary, nodes: Array, segs: Array) -> void:
	var c: Car = v.get("car")
	v["idx"] = 0
	if c != null and c.alive and c.node == int(nodes[0]) and roads.segments.has(c.sid):
		v["nodes"] = [c.seg["start_id"] if c.forward else c.seg["end_id"]] + nodes
		v["segs"] = [c.sid] + segs
		c.holds = false
		_aim(c, v)
	else:
		drop(v)
		v.erase("car")
		v["nodes"] = nodes
		v["segs"] = segs
	v["seg_id"] = v["segs"][0]
	v["forward"] = int(roads.segments[v["seg_id"]]["start_id"]) == int(v["nodes"][0])

# A vehicle at work by the roadside: the others wait behind it
func hold(v: Dictionary) -> void:
	var c: Car = v.get("car")
	if c != null:
		c.frame = frame
		c.speed = 0.0
		if c.lane == SIREN:
			sirens[c.sid] = frame

func drop(v: Dictionary) -> void:
	var c: Car = v.get("car")
	if c != null:
		c.alive = false

# The streets have changed: everybody looks for the lane, the way ahead and the vehicle in front again
func rebuild(net: RoadNetwork, lists: Array) -> void:
	roads = net
	for m in [tail, ways, rims, crossing, next_up, sirens]:
		(m as Dictionary).clear()
	var lanes := {}
	for list in lists:
		for v in list:
			var c: Car = v.get("car")
			if c == null or not c.alive:
				continue
			var on_route: bool = int(v["idx"]) < (v["segs"] as Array).size() and roads.segments.has(v["segs"][v["idx"]])
			if not roads.segments.has(c.sid) or not on_route:
				drop(v)
				v.erase("car")
				continue
			var u := c.x / c.length
			c.way_in = null
			c.holds = false
			_place(c, v, 0.0)
			c.x = u * c.length
			_aim(c, v)
			if not lanes.has(c.key):
				lanes[c.key] = []
			(lanes[c.key] as Array).append(c)
	for k in lanes.keys():
		var row: Array = lanes[k]
		row.sort_custom(func(p, q): return p.x > q.x)
		for i in range(row.size()):
			row[i].ahead = row[i - 1] if i > 0 else null
		tail[k] = row[row.size() - 1]

static func waiting_at_red(list: Array) -> int:
	var n := 0
	for v in list:
		var c: Car = v.get("car")
		if c != null and c.red and c.speed == 0.0:
			n += 1
	return n

# km/h, as shown to the player
static func speed_of(v: Dictionary) -> int:
	var c: Car = v.get("car")
	return int(round(c.speed * 3.6)) if c != null else 0

# ---------------------------------------------------------------------------
# Lanes
# ---------------------------------------------------------------------------
static func key_of(sid: int, lane: int, forward: bool) -> int:
	return sid * 64 + (lane + 1) * 2 + (1 if forward else 0)

# Which lane a vehicle takes on street number i of its route: left-turners keep to the middle of the road, right-turners to
# the kerb; the lanes of a one-way street are numbered from 8 on its left half (RoadNetwork.lane_offset)
func lane_on(v: Dictionary, i: int, siren: bool = false) -> int:
	var segs: Array = v["segs"]
	var seg: Dictionary = roads.segments[segs[i]]
	var spec: Dictionary = RoadNetwork.ROAD_SPECS[seg["type"]]
	if siren and spec["sidewalks"]:
		return SIREN
	var lanes: int = spec["lanes"]
	var per := maxi(1, lanes / 2)
	if v.has("bus_line"):
		return per - 1
	var one := int(seg.get("oneway", 0)) != 0 and lanes > 1
	if per == 1 and not one:
		return 0
	var n := per * 2 if one else per
	var at := int(v["id"]) % n      # from the left
	if i + 1 >= segs.size():
		at = n - 1                  # to the kerb, where the trip ends
	elif roads.segments.has(segs[i + 1]):
		var turn := turn_at(segs[i], segs[i + 1], int(v["nodes"][i + 1]))
		if turn < -0.6:
			at = 0
		elif turn > 0.6:
			at = n - 1
	if one:
		return 8 + per - 1 - at if at < per else at - per
	return at

# Angle between two streets of a route that meet at `nid`: negative to the left, positive to the right
func turn_at(sid_a: int, sid_b: int, nid: int) -> float:
	var a: Dictionary = roads.segments[sid_a]
	var b: Dictionary = roads.segments[sid_b]
	var da := roads.sample_tangent(a, 1.0) if int(a["end_id"]) == nid else -roads.sample_tangent(a, 0.0)
	var db := roads.sample_tangent(b, 0.0) if int(b["start_id"]) == nid else -roads.sample_tangent(b, 1.0)
	return atan2(da.x * db.z - da.z * db.x, da.x * db.x + da.z * db.z)

func _top_speed(seg: Dictionary, siren: bool) -> float:
	return float(RoadNetwork.ROAD_SPECS[seg["type"]]["speed"]) * maxf(0.30, 1.0 - float(seg["congestion"]) * (0.15 if siren else 0.45))

# On to street number v["idx"] of the route, behind the vehicle that entered the lane last
func _place(c: Car, v: Dictionary, x: float) -> void:
	var i: int = v["idx"]
	var sid: int = v["segs"][i]
	var seg: Dictionary = roads.segments[sid]
	c.sid = sid
	c.seg = seg
	c.forward = int(seg["start_id"]) == int(v["nodes"][i])
	c.length = maxf(4.0, float(seg["length"]))
	c.x = x
	c.lane = lane_on(v, i, c.siren)
	c.key = key_of(sid, c.lane, c.forward)
	c.pts = roads.lane_points(seg, c.forward, c.lane)
	c.top = _top_speed(seg, c.siren)
	v["seg_id"] = sid
	v["forward"] = c.forward
	v["lane"] = c.lane
	# into the row of vehicles in this lane: behind all of them, as a rule
	var front: Car = tail.get(c.key)
	var behind: Car = null
	while front != null and (front == c or not front.alive or frame - front.frame > FRESH or (front.key == c.key and front.x < x)):
		if front != c and front.alive and front.key == c.key:
			behind = front
		front = front.ahead
	c.ahead = front if front != null and front.key == c.key else null
	if behind != null:
		behind.ahead = c
	else:
		tail[c.key] = c
	c.halt_x = -1.0
	if c.bus and (v.get("halts", {}) as Dictionary).has(sid):
		var at: float = v["halts"][sid]
		at = at if c.forward else c.length - at
		if at > x:
			c.halt_x = at
			c.halt_t = HALT

# What comes at the end of the street: the way across the junction, where to wait for it, who goes first
func _aim(c: Car, v: Dictionary) -> void:
	var i: int = v["idx"]
	var segs: Array = v["segs"]
	c.node = int(c.seg["end_id"] if c.forward else c.seg["start_id"])
	var r := rim(c.seg)
	var before := r.x if c.forward else r.y
	var edge := r.y if c.forward else r.x
	var j := i + 1
	if j >= segs.size():
		j = 0 if c.bus else -1
	c.way = null
	c.gate = 0
	c.lit = false
	c.wait = 0.0
	c.patience = PATIENCE
	var arms: Array = roads.nodes[c.node]["segments"]
	var spec: Dictionary = RoadNetwork.ROAD_SPECS[c.seg["type"]]
	var back := 0.3
	if arms.size() >= 3:
		c.lit = roads.is_signalized(c.node)
		back = 4.6 if spec["sidewalks"] else (1.3 if c.lit else 0.3)      # behind the crosswalk and the stop line
	c.stop_x = c.length - edge - back - c.half
	if j >= 0 and roads.segments.has(segs[j]):
		c.way = _way(v, i, c.lane, j, c.siren)
		if arms.size() >= 3:
			c.gate = 1
			if bool(roads.nodes[c.node]["hw_conn"]) or not _has_street(arms):
				c.gate = 2 if not _joins(c.seg, arms) else 3
			if c.stop_x < before + c.half + 1.0:
				# a short piece between two junctions: whoever is on it has to get off it
				c.lit = false
				c.patience = 2.0
				c.stop_x = clampf(c.length - edge - c.half, c.length * 0.3, c.length * 0.7)
	else:
		# the end of the trip: somewhere along the street, but clear of both junctions
		c.stop_x = maxf(c.stop_x, minf(before + c.half + 1.0, c.length * 0.6))
		if c.parks:
			var lo := maxf(before + c.half + 4.0, c.x + 3.0)
			if lo < c.stop_x:
				c.stop_x = lerpf(lo, c.stop_x, fposmod(float(c.id) * 0.618, 1.0))

func _has_street(arms: Array) -> bool:
	for sid in arms:
		if RoadNetwork.ROAD_SPECS[roads.segments[sid]["type"]]["sidewalks"]:
			return true
	return false

# Is this the smaller road, that has to join the traffic on the others?
func _joins(seg: Dictionary, arms: Array) -> bool:
	var lanes: int = RoadNetwork.ROAD_SPECS[seg["type"]]["lanes"]
	for sid in arms:
		if int(RoadNetwork.ROAD_SPECS[roads.segments[sid]["type"]]["lanes"]) > lanes:
			return true
	return false

# Over the junction and on to the next street; false when the route is gone
func go_on(c: Car, v: Dictionary) -> bool:
	var over := c.x - c.length
	var i := int(v["idx"]) + 1
	if i >= (v["segs"] as Array).size():
		i = 0
	if not roads.segments.has(v["segs"][i]):
		return false
	v["idx"] = i
	c.way_in = c.way
	c.node_in = c.node
	c.holds = false
	_place(c, v, over)
	_aim(c, v)
	if c.ahead != null and not c.siren:
		c.x = clampf(c.ahead.x - c.ahead.half - c.half - 0.5 - c.way_in.saved(0.0, c.ahead.x), 0.0, c.x)
	c.x = minf(c.x, maxf(0.0, c.stop_x if c.gate > 0 else c.length * 0.98))
	return true

# ---------------------------------------------------------------------------
# Junctions
# ---------------------------------------------------------------------------
# Metres of a street that lie inside the junctions at its start (x) and its end (y), as they are drawn
func rim(seg: Dictionary) -> Vector2:
	var sid: int = seg["id"]
	if rims.has(sid):
		return rims[sid]
	var l := maxf(8.0, float(seg["length"]))
	var e0 := minf(CityRenderer.junction_trim(roads, roads.nodes[seg["start_id"]]), l * 0.32) / l
	var e1 := minf(CityRenderer.junction_trim(roads, roads.nodes[seg["end_id"]]), l * 0.32) / l
	var r := Vector2(roads.distance_at(seg, e0), maxf(0.0, float(seg["length"]) - roads.distance_at(seg, 1.0 - e1)))
	rims[sid] = r
	return r

# From lane `lane` of street number i of a route into the lane for street number j
func _way(v: Dictionary, i: int, lane: int, j: int, siren: bool) -> Way:
	var from: Dictionary = roads.segments[v["segs"][i]]
	var to: Dictionary = roads.segments[v["segs"][j]]
	var fwd: bool = int(from["start_id"]) == int(v["nodes"][i])
	var fwd2: bool = int(to["start_id"]) == int(from["end_id"] if fwd else from["start_id"])
	var lane2 := lane_on(v, j, siren)
	var w := Way.new()
	w.from_key = key_of(int(from["id"]), lane, fwd)
	w.to_key = key_of(int(to["id"]), lane2, fwd2)
	w.id = (w.from_key << 32) | w.to_key
	if ways.has(w.id):
		return ways[w.id]
	w.to_sid = int(to["id"])
	var r0 := rim(from)
	var r1 := rim(to)
	w.s0 = maxf(0.5, r0.y if fwd else r0.x)
	w.s1 = maxf(0.5, r1.x if fwd2 else r1.y)
	var pts := roads.lane_points(from, fwd, lane)
	var pa := _pose(pts, 1.0 - w.s0 / maxf(4.0, float(from["length"])))
	var pb := _pose(roads.lane_points(to, fwd2, lane2), w.s1 / maxf(4.0, float(to["length"])))
	w.a = pa[0]
	w.d = pb[0]
	var da: Vector3 = pa[1]
	var db: Vector3 = pb[1]
	var chord := w.a.distance_to(w.d)
	var bend := acos(clampf(Vector2(da.x, da.z).normalized().dot(Vector2(db.x, db.z).normalized()), -1.0, 1.0))
	# the arms of the curve for a circular arc through this angle
	var reach := chord / 3.0 if bend < 0.05 else 4.0 / 3.0 * tan(bend * 0.25) * chord / (2.0 * sin(bend * 0.5))
	w.b = w.a + da * reach
	w.c = w.d - db * reach
	if bend > 2.6 and chord < 5.0:
		# turning round on the spot: a loop into the junction
		w.b = w.a + Vector3(da.x * 12.0 - da.z * 4.0, 0.0, da.z * 12.0 + da.x * 4.0)
		w.c = w.d + Vector3(da.x * 12.0 + da.z * 4.0, 0.0, da.z * 12.0 - da.x * 4.0)
	var arc := 0.0
	for k in range(9):
		var q := w.a.bezier_interpolate(w.b, w.c, w.d, float(k) / 8.0)
		w.trace.append(Vector2(q.x, q.z))
		if k > 0:
			arc += w.trace[k].distance_to(w.trace[k - 1])
	if bend > 0.05:
		w.short = clampf(1.0 - arc / (w.s0 + w.s1), -1.0, 0.8)
		w.top = maxf(3.5, sqrt(SIDE * arc / bend)) / (1.0 - w.short)
	var middle: Vector3 = pts[pts.size() - 1]
	var half_way := w.a.bezier_interpolate(w.b, w.c, w.d, 0.5)
	var off := Vector2(half_way.x - middle.x, half_way.z - middle.z).length()
	w.rise = (middle.y - half_way.y) * clampf(1.0 - off / maxf(4.0, w.s0), 0.0, 1.0)
	ways[w.id] = w
	return w

static func _pose(pts: PackedVector3Array, t: float) -> Array:
	var m := pts.size() - 1
	var f := clampf(t, 0.0, 1.0) * float(m)
	var i := mini(int(f), m - 1)
	return [pts[i].lerp(pts[i + 1], f - float(i)), (pts[i + 1] - pts[i]).normalized()]

# The line a vehicle will drive along to the end of its route (a bus: once around)
func path_ahead(v: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	var segs: Array = v["segs"]
	var n := segs.size()
	if n == 0:
		return out
	var c: Car = v.get("car")
	var siren := c != null and c.siren
	var bus := v.has("bus_line")
	var first := clampi(int(v["idx"]), 0, n - 1)
	var from := c.x if c != null else 0.0
	var steps := n if bus else n - first
	for s in range(steps):
		var i := (first + s) % n
		if not roads.segments.has(segs[i]):
			break
		var seg: Dictionary = roads.segments[segs[i]]
		var lane := c.lane if s == 0 and c != null else lane_on(v, i, siren)
		var pts := roads.lane_points(seg, int(seg["start_id"]) == int(v["nodes"][i]), lane)
		var long := maxf(4.0, float(seg["length"]))
		var j := i + 1
		if j >= n:
			j = 0
		var w: Way = _way(v, i, lane, j, siren) if s < steps - 1 and roads.segments.has(segs[j]) else null
		var to := long - w.s0 if w != null else long
		if from < to:
			var k := maxi(1, int(ceil((to - from) / 7.0)))
			for q in range(k + 1):
				out.append(_pose(pts, lerpf(from, to, float(q) / float(k)) / long)[0])
		from = 0.0
		if w != null:
			for q in range(1, 6):
				out.append(w.at(float(q) / 6.0))
			from = w.s1
	return out

# Do two ways across the same junction come closer than two vehicles can pass?
static func meet(p: Way, q: Way) -> bool:
	if p.meets.has(q.id):
		return p.meets[q.id]
	var near := false
	for a in p.trace:
		for b in q.trace:
			if a.distance_squared_to(b) < 6.8:
				near = true
				break
		if near:
			break
	p.meets[q.id] = near
	q.meets[p.id] = near
	return near

# May the first vehicle in a lane drive into the junction ahead?
func may_cross(c: Car) -> int:
	if c.lit and roads.signal_red(c.node, c.sid, clock, half_cycle):
		return RED
	var w := c.way
	if c.gate == 2:
		return CLEAR
	var t: Car = tail.get(w.to_key)
	if c.wait < c.patience * 2.0 and t != null and t.alive and t.key == w.to_key and frame - t.frame <= FRESH:
		if t.speed < 3.0 and t.x - t.half < w.s1 + c.half * 2.0 + 0.5:
			return FULL
	if c.wait > c.patience:
		return CLEAR
	var there: Array = crossing.get(c.node, [])
	for i in range(there.size() - 1, -1, -1):
		var o: Car = there[i]
		var ow := _way_across(o, c.node)
		if ow == null:
			there.remove_at(i)
		elif o != c and ow.from_key != w.from_key and (o.siren or meet(ow, w)):
			if c.wait > 2.0 and not next_up.has(c.node):
				next_up[c.node] = c
			return TAKEN
	var f: Car = next_up.get(c.node)
	if f != null and f != c:
		if not f.alive or f.holds or f.node != c.node or f.red or f.way == null or frame - f.frame > FRESH:
			next_up.erase(c.node)
		elif f.way.from_key != w.from_key and meet(f.way, w):
			return TAKEN
	return CLEAR

# The way a vehicle that was let into junction `nid` takes over it, null when it is out of it
func _way_across(o: Car, nid: int) -> Way:
	if not o.alive or frame - o.frame > FRESH:
		return null
	if o.holds and o.node == nid:
		return o.way
	return o.way_in if o.node_in == nid else null

func let_in(c: Car) -> void:
	c.holds = true
	c.wait = 0.0
	if not crossing.has(c.node):
		crossing[c.node] = []
	var there: Array = crossing[c.node]
	if there.size() > 20:      # (nobody looks who is still there where nobody has to give way)
		crossing[c.node] = there.filter(func(o): return _way_across(o, c.node) != null)
	(crossing[c.node] as Array).append(c)
	if next_up.get(c.node) == c:
		next_up.erase(c.node)
