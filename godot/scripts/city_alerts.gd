class_name CityAlerts
extends RefCounted

# Warnings on the map: which trouble a building has, where the houses of one trouble stand together, and for such a
# group what causes it and what helps. AlertLayer draws them and shows the card.

# kind: [name, colour]; the order is the order of urgency
const KINDS := {
	"fire": ["화재", Color(1.0, 0.45, 0.16)],
	"flood": ["침수", Color(0.30, 0.62, 1.0)],
	"power": ["전기 없음", Color(1.0, 0.36, 0.32)],
	"water": ["물 부족", Color(1.0, 0.36, 0.32)],
	"abandoned": ["버려진 건물", Color(0.62, 0.64, 0.70)],
	"goods": ["팔 물건 부족", Color(1.0, 0.62, 0.20)],
	"pollution": ["공장 오염", Color(0.86, 0.66, 0.36)],
	"garbage": ["쓰레기 적체", Color(0.62, 0.80, 0.38)],
}

# The most urgent trouble of a building ("": none)
static func kind_of(b: Dictionary) -> String:
	match b["status"]:
		"active":
			pass
		"flooded": return "flood"
		"burning": return "fire"
		"abandoned": return "abandoned"
	if not b["has_power"]: return "power"
	if not b["has_water"]: return "water"
	var probs: Array = b.get("problems", [])
	if probs.is_empty(): return ""
	if probs.has("goods"): return "goods"
	if probs.has("pollution"): return "pollution"
	if probs.has("garbage"): return "garbage"
	return ""

# Groups of the same trouble: [{"kind", "pos" (on the house nearest to the middle), "n", "ids"}...], the largest first.
# `list` holds [kind, pos, bid]; houses closer than `cell` metres become one group, 0 leaves every house on its own.
# (Touches nothing but its arguments: AlertLayer has it work on another thread when half a metropolis is in the dark.)
static func group(list: Array, cell: float) -> Array:
	var out: Array = []
	if cell <= 0.0:
		for e in list:
			out.append({"kind": e[0], "pos": e[1], "n": 1, "ids": [e[2]]})
		return out
	var nums := {}
	for k in KINDS:
		nums[k] = nums.size()
	# the houses of every square of the raster, and the middle of them
	var squares := {}
	var es: Array = []
	var mids := PackedVector3Array()
	for e in list:
		var p: Vector3 = e[1]
		var key := _key(nums[e[0]], int(floor(p.x / cell)), int(floor(p.z / cell)))
		var i: int = squares.get(key, -1)
		if i < 0:
			squares[key] = es.size()
			es.append([e])
			mids.append(p)
		else:
			(es[i] as Array).append(e)
			mids[i] += p
	var order := PackedInt64Array()
	for i in range(es.size()):
		var n := (es[i] as Array).size()
		mids[i] /= float(n)
		order.append(((0xFFFFFF - n) << 24) | i)
	order.sort()
	# a crowd cut in two by the raster grows together again: the largest first, each takes in the smaller ones beside it
	var at := {}
	var stay := PackedInt32Array()
	for o in order:
		var i := int(o & 0xFFFFFF)
		var m := mids[i]
		var ki: int = nums[es[i][0][0]]
		var cx := int(floor(m.x / cell))
		var cz := int(floor(m.z / cell))
		var into := -1
		for q in range(9):
			var k := _key(ki, cx + q % 3 - 1, cz + q / 3 - 1)
			if at.has(k):
				for h in at[k]:
					if Vector2(mids[h].x - m.x, mids[h].z - m.z).length() < cell * 0.85:
						into = h
						break
				if into >= 0:
					break
		if into >= 0:
			(es[into] as Array).append_array(es[i])
			continue
		stay.append(i)
		var own := _key(ki, cx, cz)
		if at.has(own):
			(at[own] as Array).append(i)
		else:
			at[own] = [i]
	for i in stay:
		var g: Array = es[i]
		var m := mids[i]
		var best: Array = g[0]
		var ids: Array = []
		var bd := INF
		for e in g:
			ids.append(e[2])
			var d := Vector2(e[1].x - m.x, e[1].z - m.z).length_squared()
			if d < bd:
				bd = d
				best = e
		out.append({"kind": best[0], "pos": best[1], "n": ids.size(), "ids": ids})
	return out

static func _key(ki: int, cx: int, cz: int) -> int:
	return (ki << 40) | ((cx + 0x8000) << 20) | (cz + 0x8000)

# ---------------------------------------------------------------------------
# Cause and cure
# ---------------------------------------------------------------------------
# {"title", "lines": [text...], "acts": [act...]}
#   act: {"text", "go": <see CityAdvisor>} or {"text", "do": "filter"|"raze", "ids", "cost"}; "main": true for the one that solves it
static func explain(sim: CitySimulation, kind: String, ids: Array) -> Dictionary:
	var st := sim.state
	var bs: Array = []
	for id in ids:
		var b := sim.get_building(int(id))
		if not b.is_empty() and kind_of(b) == kind:
			bs.append(b)
	var n := bs.size()
	var out := {"title": "%s · %d동" % [KINDS[kind][0], n], "lines": [], "acts": [], "n": n}
	if n == 0:
		out["title"] = "해결되었습니다"
		return out
	var lines: Array = out["lines"]
	var acts: Array = out["acts"]
	match kind:
		"pollution":
			var plan := CleanAir.plan(sim, bs)
			var near := {}
			for s in plan["src"]:
				near[s["b"]["type"]] = int(near.get(s["b"]["type"], 0)) + 1
			out["title"] = "공장 오염에 시달리는 집 %d채" % n
			lines.append("가까운 %s에서 매연이 날아옵니다. 행복도가 떨어지고 시민이 떠납니다." % _count_text(near))
			out["src"] = plan["fit"]
			if int(plan["solved"]) > 0 and not (plan["fit"] as Array).is_empty():
				acts.append({"text": "공장 %d곳에 저감장치 달기 · ₩%s" % [(plan["fit"] as Array).size(), CitySimulation._fmt(int(plan["cost"]))], "do": "filter", "ids": plan["fit"], "cost": int(plan["cost"]), "main": true})
				lines.append("저감장치를 달면 공장의 매연이 %d%% 줄어 집 %d채가 모두 나아집니다." % [int((1.0 - CleanAir.FILTER) * 100.0), n] if int(plan["solved"]) >= n else "저감장치를 달면 집 %d채 중 %d채가 나아집니다." % [n, int(plan["solved"])])
			if int(plan["solved"]) < n:
				var o: Dictionary = plan["others"]
				if not o.is_empty():
					lines.append("%s 저감장치로 해결되지 않습니다. 집에서 멀리 옮겨 주세요." % Josa.on(_count_text(o), "은/는"))
				else:
					lines.append("나머지는 집과 공장이 너무 가깝습니다. 집이나 공장의 용도를 지우고 공원으로 띄워 주세요.")
			var all: Array = CleanAir.homes(sim) if int(st["poll_n"]) > n else []
			if all.size() > n:
				var whole := CleanAir.plan(sim, all)
				if (whole["fit"] as Array).size() > (plan["fit"] as Array).size():
					acts.append({"text": "도시 전체 %d채 · 공장 %d곳 · ₩%s" % [all.size(), (whole["fit"] as Array).size(), CitySimulation._fmt(int(whole["cost"]))], "do": "filter", "ids": whole["fit"], "cost": int(whole["cost"])})
			acts.append({"text": "오염 지도 보기", "go": {"iv": "pollution"}})
		"power":
			var cut := bs.filter(func(b): return str(b.get("util_why", "")) == "nogrid").size()
			if cut * 2 >= n:
				lines.append("전기를 만드는 곳과 이어지지 않았습니다. 전기는 도로를 따라 흐르니 끊긴 도로를 잇거나 송전선을 놓으세요.")
				acts.append({"text": "송전선 잇기", "go": {"tool": ["power", "uline_power", 0]}, "main": true})
			else:
				var alone := float(st["power_prod"]) >= float(st["power_use"])      # enough in the city, but not on this grid
				lines.append("이 동네의 전력망에 이어진 발전소만으로는 전기가 모자랍니다. 송전선으로 다른 전력망과 잇거나 발전소를 더 지으세요." if alone
					else "필요한 전기 %sMW 가운데 %sMW만 만들고 있습니다." % [CitySimulation._fmt(int(st["power_use"])), CitySimulation._fmt(int(st["power_prod"]))])
				if alone:
					acts.append({"text": "송전선 잇기", "go": {"tool": ["power", "uline_power", 0]}, "main": true})
				var t := CityAdvisor._best(sim, ["gas_plant", "coal_plant", "solar", "wind"])
				acts.append({"text": Josa.on(CityAdvisor._name(t), "을/를") + " 짓기", "go": {"tool": ["power", t, 0]}, "main": not alone})
			acts.append({"text": "전력 지도 보기", "go": {"iv": "power"}})
		"water":
			var far := bs.filter(func(b): return str(b.get("util_why", "")) == "pressure").size()
			var cut := bs.filter(func(b): return str(b.get("util_why", "")) == "nowater_net").size()
			if cut * 2 >= n:
				lines.append("이 동네의 도로망에 이어진 취수장이 없습니다.")
				acts.append({"text": "상수도관 잇기", "go": {"tool": ["water", "uline_water", 0]}, "main": true})
			elif far * 2 >= n:
				lines.append("취수장에서 관으로 %.1fkm 넘게 떨어져 수압이 모자랍니다." % (sim.util.water_reach() / 1000.0))
				acts.append({"text": "배수지 짓기", "go": {"tool": ["water", "reservoir", 0]}, "main": true})
			else:
				var alone := float(st["water_prod"]) >= float(st["water_use"])
				lines.append("이 동네의 상수도망에 이어진 취수장만으로는 물이 모자랍니다. 상수도관으로 다른 상수도망과 잇거나 취수장을 더 지으세요." if alone
					else "하루에 필요한 물 %s 가운데 %s만 댈 수 있습니다." % [CitySimulation._fmt(int(st["water_use"])), CitySimulation._fmt(int(st["water_prod"]))])
				if alone:
					acts.append({"text": "상수도관 잇기", "go": {"tool": ["water", "uline_water", 0]}, "main": true})
				acts.append({"text": "취수장 짓기", "go": {"tool": ["water", CityAdvisor._best(sim, ["water"]), 0]}, "main": not alone})
			acts.append({"text": "수도 지도 보기", "go": {"iv": "water"}})
		"goods":
			lines.append("도시의 상점이 필요한 물건의 %d%%만 받고 있습니다. 공장이 물건을 만들고, 모자라면 화물역이나 항만으로 들여옵니다." % int(float(st["goods_ratio"]) * 100.0))
			acts.append({"text": "공업지 칠하기", "go": {"tool": ["zoning", "zone_%d" % ZoneGrid.Zone.IND, 0]}, "main": true})
			if sim.is_building_unlocked("cargo_rail"):
				acts.append({"text": "화물철도역 짓기", "go": {"tool": ["urban", "cargo_rail", 0]}})
		"garbage":
			lines.append("도시에서 나오는 쓰레기의 %d%%만 치우고 있습니다." % int(float(st["garbage_ratio"]) * 100.0))
			var t := CityAdvisor._best(sim, ["incinerator", "landfill"])
			acts.append({"text": Josa.on(CityAdvisor._name(t), "을/를") + " 짓기", "go": {"tool": ["env", t, 0]}, "main": true})
		"fire":
			var lost := bs.filter(func(b): return bool(b.get("fire_lost", false)) or not b.has("fire_unit")).size()
			lines.append("소방차가 출동했습니다. 도착할 때까지 불이 번지지 않게 막습니다." if lost == 0 else "출동할 소방차가 없는 불이 %d건입니다. 소방서가 가까이 있어야 불을 끌 수 있습니다." % lost)
			acts.append({"text": "소방서 짓기", "go": {"tool": ["safety", CityAdvisor._best(sim, ["fire"]), 0], "iv": "fire"}, "main": true})
		"flood":
			lines.append("강물이 넘쳐 낮은 곳이 잠겼습니다. 물이 빠지면 다시 문을 엽니다. 빗물펌프장이 있으면 주변 물높이가 2.3m 낮아집니다.")
			acts.append({"text": "빗물펌프장 짓기", "go": {"tool": ["water", "drain_pump", 0]}, "main": true})
		"abandoned":
			lines.append("전기·물·상품이 오래 끊기거나 살기 나빠서 비었습니다. 원인이 풀리면 다시 들어오고, 그대로 두면 곧 헐립니다.")
			var ok := bs.filter(func(b): return not b["historical"])
			if not ok.is_empty():
				acts.append({"text": "빈 건물 %d동 헐고 새로 짓게 하기" % ok.size(), "do": "raze", "ids": ok.map(func(b): return int(b["id"])), "cost": 0, "main": true})
	return out

static func _count_text(types: Dictionary) -> String:
	var parts: Array = []
	for t in types:
		parts.append("%s %d곳" % ["공장" if t == "ind" else CityAdvisor._name(t), int(types[t])])
	return " · ".join(parts)

# Does what a card offers; "" when done
static func act(sim: CitySimulation, a: Dictionary) -> String:
	match str(a.get("do", "")):
		"filter":
			return CleanAir.fit(sim, a["ids"])
		"raze":
			var n := 0
			for id in a["ids"]:
				var b := sim.get_building(int(id))
				if not b.is_empty() and b["status"] == "abandoned" and not b["historical"]:
					sim.building_razed.emit(b)
					sim._remove_building(int(id), true)
					n += 1
			if n > 0:
				sim._instant_tick()
			return "" if n > 0 else "이미 정리되었습니다"
	return "알 수 없는 작업입니다"
