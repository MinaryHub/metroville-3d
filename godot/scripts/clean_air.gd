class_name CleanAir
extends RefCounted

# 공장 오염 대책: which factories make which homes suffer, and what filters (저감장치) on them would change. A factory
# with a filter (b["filt"]) spreads only a third of its smoke. CitySimulation spreads the pollution, this file works
# out the smallest set of factories that has to be fitted so that the homes can breathe again.

const LIMIT := 0.62                  # homes complain above this much pollution
const FILTER := 0.35                 # what is left of a factory's pollution behind a filter
const PRICE: Array[int] = [900, 1400, 2000, 2600]      # by the level of the factory
const MOST_HOMES := 1200             # enough to judge a metropolis by

static func price(b: Dictionary) -> int:
	return PRICE[clampi(int(b["level"]) - 1, 0, PRICE.size() - 1)]

static func suffers(b: Dictionary) -> bool:
	return b["status"] == "active" and (b["problems"] as Array).has("pollution")

static func homes(sim: CitySimulation) -> Array:
	var out: Array = []
	for b in sim.buildings:
		var probs = b.get("problems")        # (nearly always none)
		if probs != null and not probs.is_empty() and CitySimulation.is_res_type(b["type"]) and suffers(b):
			out.append(b)
			if out.size() >= MOST_HOMES:
				break
	return out

# [radius, strength] of what a building spreads now (the same numbers as in CitySimulation), [] when it is clean
static func reach(sim: CitySimulation, b: Dictionary) -> Array:
	if b["status"] != "active":
		return []
	if b["type"] == "ind":
		return [70.0 + 10.0 * float(b["level"]), 0.32 * sim._poll_mult(b)]
	if b["type"] == "incinerator":
		return [170.0, 0.22]
	var sp: Dictionary = CitySimulation.BUILDING_SPECS[b["type"]]
	return [float(sp.get("nimby", 240.0)), float(sp["poll"])] if sp.has("poll") else []

# The longest way that any smoke goes
static var _far := 0.0
static func farthest() -> float:
	if _far == 0.0:
		_far = 170.0
		for sp in CitySimulation.BUILDING_SPECS.values():
			if sp.has("poll"):
				_far = maxf(_far, float(sp.get("nimby", 240.0)))
	return _far

# What the homes suffer from: {"src": [{"b", "r", "s", "hurt"}...] strongest first, "links": per source {home: amount}, "sum": per home}
static func trace(sim: CitySimulation, sick: Array) -> Dictionary:
	var sum := PackedFloat32Array()
	sum.resize(sick.size())
	var src: Array = []
	if sick.is_empty():
		return {"src": src, "sum": sum}
	# homes by square, so that a source only looks at those nearby
	const SQ := 120.0
	var grid := {}
	var box := Rect2(sick[0]["pos"].x, sick[0]["pos"].z, 0, 0)
	for i in range(sick.size()):
		var p: Vector3 = sick[i]["pos"]
		box = box.expand(Vector2(p.x, p.z))
		var key := Vector2i(int(p.x / SQ), int(p.z / SQ))
		if not grid.has(key):
			grid[key] = []
		grid[key].append(i)
	box = box.grow(farthest())
	for b in sim.smokers:
		var bp: Vector3 = b["pos"]
		if not box.has_point(Vector2(bp.x, bp.z)):
			continue
		var rs := reach(sim, b)
		if rs.is_empty():
			continue
		var r: float = rs[0]
		var links := {}
		var hurt := 0.0
		for gx in range(int((bp.x - r) / SQ), int((bp.x + r) / SQ) + 1):
			for gz in range(int((bp.z - r) / SQ), int((bp.z + r) / SQ) + 1):
				for i in grid.get(Vector2i(gx, gz), []):
					var hp: Vector3 = sick[i]["pos"]
					var d := Vector2(hp.x - bp.x, hp.z - bp.z).length()
					if d >= r:
						continue
					var v := float(rs[1]) * minf((1.0 - d / r) * 1.6, 1.0)
					links[i] = v
					hurt += v
					sum[i] += v
		if hurt > 0.0:
			src.append({"b": b, "hurt": hurt, "links": links})
	src.sort_custom(func(a, c): return float(a["hurt"]) > float(c["hurt"]))
	return {"src": src, "sum": sum}

# The filters that free these homes at the least expense:
#   {"fit": [building ids], "cost": ₩, "solved": homes that breathe again, "of": homes, "others": other sources by type,
#    "src": all sources, see trace()}
# With a budget it stops at what the city can pay.
static func plan(sim: CitySimulation, sick: Array, budget: int = -1) -> Dictionary:
	var t := trace(sim, sick)
	var sum: PackedFloat32Array = t["sum"]
	var goal := LIMIT * 0.92
	var open: Array = []
	var others := {}
	var by_home := {}                # home -> the factories that reach it
	for s in t["src"]:
		var b: Dictionary = s["b"]
		if b["type"] != "ind":
			others[b["type"]] = int(others.get(b["type"], 0)) + 1
		elif not bool(b.get("filt", false)):
			for h in s["links"]:
				if sum[h] > goal:
					if not by_home.has(h):
						by_home[h] = []
					(by_home[h] as Array).append(open.size())
			open.append(s)
	# always the filter that takes away the most trouble for its price; only its neighbours have to be judged anew
	var gain := PackedFloat32Array()
	gain.resize(open.size())
	for i in range(open.size()):
		gain[i] = _gain(open[i], sum, goal)
	var fit: Array[int] = []
	var cost := 0
	while true:
		var best := -1
		var best_v := 0.0
		for i in range(gain.size()):
			if gain[i] > best_v and (budget < 0 or cost + price(open[i]["b"]) <= budget):
				best_v = gain[i]
				best = i
		if best < 0:
			break
		var again := {}
		for h in open[best]["links"]:
			sum[h] -= float(open[best]["links"][h]) * (1.0 - FILTER)
			for i in by_home.get(h, []):
				again[i] = true
		fit.append(int(open[best]["b"]["id"]))
		cost += price(open[best]["b"])
		gain[best] = -1.0
		for i in again:
			if gain[i] >= 0.0:
				gain[i] = _gain(open[i], sum, goal)
	var solved := 0
	for v in sum:
		solved += int(v <= goal + 0.02)
	return {"fit": fit, "cost": cost, "solved": solved, "of": sick.size(), "others": others, "src": t["src"]}

static func _gain(s: Dictionary, sum: PackedFloat32Array, goal: float) -> float:
	var g := 0.0
	var links: Dictionary = s["links"]
	for h in links:
		var over := sum[h] - goal
		if over > 0.0:
			g += minf(over, float(links[h]) * (1.0 - FILTER))
	return g / float(price(s["b"]))

# Puts filters on these factories; "" when done, otherwise the reason why not
static func fit(sim: CitySimulation, bids: Array) -> String:
	var list: Array = []
	var cost := 0
	for id in bids:
		var b := sim.get_building(int(id))
		if not b.is_empty() and b["type"] == "ind" and not bool(b.get("filt", false)):
			list.append(b)
			cost += price(b)
	if list.is_empty():
		return "저감장치를 달 공장이 없습니다"
	if int(sim.state["treasury"]) < cost:
		return "자금이 부족합니다 (₩%s 필요)" % CitySimulation._fmt(cost)
	sim.state["treasury"] = int(sim.state["treasury"]) - cost
	for b in list:
		b["filt"] = true
	sim._maps_dirty = true
	sim.push_news("공장 %d곳에 저감장치를 달았습니다 (₩%s)" % [list.size(), CitySimulation._fmt(cost)], list[0]["pos"], int(list[0]["id"]), "info")
	sim._instant_tick()
	for b in list:
		sim.building_updated.emit(b)
	return ""
