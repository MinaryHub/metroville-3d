class_name RouteSearch
extends RefCounted
# One A* route search over a RoadNetwork that can be carried on over several frames: a car crossing a
# metropolis (30,000 road segments) takes tens of milliseconds to route, too long for a single frame.

const TOP_SPEED := 31.0        # m/s, the fastest road: keeps the estimate optimistic, so the route is the best one
const BIG_NET := 6000          # from this many segments on the estimate assumes an ordinary street speed instead:
const BIG_NET_SPEED := 8.5     # routes come out a few percent slower, for less than half the search
const MAX_ITER := 4000

var net: RoadNetwork
var start_id: int
var goal_id: int
var mode: String
var result: Dictionary = {"found": false}
var done: bool = false
var _hs: float = TOP_SPEED
var _goal_pos: Vector3
var _iterations: int = 0
var _heap_n: Array[int] = []
var _heap_f: Array[float] = []
var _closed: Dictionary = {}
var _came_node: Dictionary = {}
var _came_seg: Dictionary = {}
var _g: Dictionary = {}

func _init(p_net: RoadNetwork, p_start: int, p_goal: int, p_mode: String = "car") -> void:
	net = p_net
	start_id = p_start
	goal_id = p_goal
	mode = p_mode
	if start_id == goal_id or not net.nodes.has(start_id) or not net.nodes.has(goal_id):
		done = true
		return
	if net.segments.size() >= BIG_NET:
		_hs = BIG_NET_SPEED
	_goal_pos = net.nodes[goal_id]["pos"]
	_heap_n.append(start_id)
	_heap_f.append(net.nodes[start_id]["pos"].distance_to(_goal_pos) / _hs)
	_g[start_id] = 0.0

# Searches until the route is settled or the clock passes `deadline` (usec, 0 = no limit). Returns true when settled.
func run(deadline: int = 0) -> bool:
	if done:
		return true
	var nodes := net.nodes
	var segments := net.segments
	var heap_n := _heap_n
	var heap_f := _heap_f
	var closed := _closed
	var g_score := _g
	var steps := 0
	var big := segments.size() >= BIG_NET
	while not heap_n.is_empty() and _iterations < MAX_ITER:
		steps += 1
		if deadline > 0 and (steps & 15) == 0 and Time.get_ticks_usec() > deadline:
			return false
		# Pop min from binary heap
		var cur_id: int = heap_n[0]
		var last_i: int = heap_n.size() - 1
		if last_i > 0:
			heap_n[0] = heap_n[last_i]
			heap_f[0] = heap_f[last_i]
			heap_n.pop_back()
			heap_f.pop_back()
			var idx := 0
			var sz := heap_n.size()
			while true:
				var l := idx * 2 + 1
				var r := l + 1
				var sm := idx
				if l < sz and heap_f[l] < heap_f[sm]:
					sm = l
				if r < sz and heap_f[r] < heap_f[sm]:
					sm = r
				if sm == idx:
					break
				var tn := heap_n[idx]; heap_n[idx] = heap_n[sm]; heap_n[sm] = tn
				var tf := heap_f[idx]; heap_f[idx] = heap_f[sm]; heap_f[sm] = tf
				idx = sm
		else:
			heap_n.pop_back()
			heap_f.pop_back()

		# (the network may have changed since the last step)
		if closed.has(cur_id) or not nodes.has(cur_id):
			continue
		_iterations += 1

		if cur_id == goal_id:
			var r_nodes: Array[int] = [cur_id]
			var r_segs: Array[int] = []
			var c: int = cur_id
			done = true
			while c != start_id and _came_node.has(c):
				if not segments.has(_came_seg[c]):
					return true
				r_segs.append(_came_seg[c])
				c = _came_node[c]
				r_nodes.append(c)
			r_nodes.reverse()
			r_segs.reverse()
			result = {"found": true, "nodes": r_nodes, "segments": r_segs, "time": g_score[goal_id]}
			return true

		closed[cur_id] = true

		for sid in nodes[cur_id]["segments"]:
			if not segments.has(sid):
				continue
			var seg: Dictionary = segments[sid]
			var nb: int = seg["end_id"] if seg["start_id"] == cur_id else seg["start_id"]
			if closed.has(nb) or not nodes.has(nb):
				continue
			if not net.can_travel(seg, seg["start_id"] == cur_id) or not net.vehicle_allowed(seg, mode):
				continue
			var spec: Dictionary = RoadNetwork.ROAD_SPECS[seg["type"]]
			var penalty: float = 1.0 + maxf(0.0, seg["congestion"]) * 1.4
			var cost: float = (seg["length"] / maxf(4.0, spec["speed"])) * penalty
			# waiting at the far junction: signals cost about half a red phase, other junctions a little
			if nb != goal_id:
				# (big networks trust the junction's remembered signal state instead of checking its arms each time)
				var lit: bool = nodes[nb]["_sig"][1] if big and nodes[nb].has("_sig") else net.is_signalized(nb)
				cost += RoadNetwork.SIGNAL_DELAY if lit else (0.8 if nodes[nb]["segments"].size() >= 3 else 0.0)
			var tent_g: float = g_score[cur_id] + cost
			if not g_score.has(nb) or tent_g < g_score[nb]:
				_came_node[nb] = cur_id
				_came_seg[nb] = sid
				g_score[nb] = tent_g
				var nf: float = tent_g + nodes[nb]["pos"].distance_to(_goal_pos) / _hs
				# Push into binary heap
				var pi: int = heap_n.size()
				heap_n.append(nb)
				heap_f.append(nf)
				while pi > 0:
					var par: int = (pi - 1) >> 1
					if heap_f[pi] < heap_f[par]:
						var tn := heap_n[pi]; heap_n[pi] = heap_n[par]; heap_n[par] = tn
						var tf := heap_f[pi]; heap_f[pi] = heap_f[par]; heap_f[par] = tf
						pi = par
					else:
						break
	done = true
	return true
