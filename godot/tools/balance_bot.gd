extends SceneTree
# Headless balance harness: a simple bot plays the city and prints one ROW per day.
# Usage (from godot/): godot --headless --path . -s res://tools/balance_bot.gd -- scenario=full|long|noservices|noutil|passive|demo|demogoals days=60 tax=9 seed=7
# seed=7,33,11 plays several cities one after the other. In "full", "long" (more land, for games of 90 days and more) and
# "demogoals" the bot also does what the goals window offers: growth steps, national projects and extensions, pledges,
# filters for the factories (goals=0 leaves that out).
# check=1 judges the runs against RULES below and exits with code 1 when the balance has drifted (run by CI).

# Averages over the last 10 days: income / expenses, population, and whether the mayor may be dismissed. One and the same
# game gives anything from 1.3 to 2.25 for a normally run city, depending on where the first houses happen to go up; so
# the mean of all cities played has to lie within "ratio", and every single one within "each"
const RULES := {
	"full": {"ratio": [1.2, 1.95], "each": [0.95, 2.45], "min_pop": 8000, "dismissed": false},      # profitable, not a money printer
	"noservices": {"ratio": [0.0, 1.0]},                                       # no fire / health / police / schools: loses money
	"noutil": {"ratio": [0.0, 1.0]},                                           # no power or water: loses money
	"demo": {"ratio": [1.1, 1.85], "min_pop": 20000, "dismissed": false},
	# the late game: sights, growth steps and projects may not add up to more money than there is to do with it, and the
	# goals have to last (steps: [least, most] of the 25 growth steps taken by the end, early: at most so many by day 80;
	# projects: finished ones)
	"long": {"ratio": [1.3, 2.4], "each": [1.1, 2.7], "min_pop": 20000, "dismissed": false, "steps": [16, 25], "early": 23, "projects": 2},
	"demogoals": {"ratio": [1.3, 2.4], "min_pop": 20000, "dismissed": false, "steps": [8, 22], "projects": 2}
}
# What the bot brings about anyway: the pledges it likes best
const LIKES := ["grand", "parks", "pop", "jobs", "unc_fire", "unc_health", "unc_police", "poll", "degree"]

var sim: CitySimulation
var cx := TerrainField.WORLD_CENTER
var cz := TerrainField.WORLD_CENTER
var plan: Array = []
var plan_i := 0
var water_spots: Array = []
var wind_spots: Array = []
var env_spots: Array = []
var services_built := {}
var log_rows: Array = []
var taste := RandomNumberGenerator.new()
var done := {}                       # what came of the goals
var from := {}                       # development points by what they were given for

func arg(name: String, def: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(name + "="):
			return a.substr(name.length() + 1)
	return def

func _init() -> void:
	var scenario := arg("scenario", "full")
	var runs: Array = []
	for sd in arg("seed", "7").split(","):
		_play(scenario, int(arg("days", "60")), int(sd))
		runs.append(_result(sd))
	quit(_judge(scenario, runs) if arg("check", "0") == "1" else 0)

func _play(scenario: String, days: int, sd: int) -> void:
	for list in [plan, water_spots, wind_spots, env_spots, log_rows]:
		(list as Array).clear()
	plan_i = 0
	services_built.clear()
	var goals := arg("goals", "1" if scenario in ["full", "long", "demogoals"] else "0") == "1"
	var demo := scenario.begins_with("demo")
	var caring := scenario in ["full", "long"]
	done = {"steps": 0, "projects": 0, "extensions": 0, "pledges": 0, "won": 0, "lost": 0, "votes": [], "filters": 0, "early": 0}
	taste.seed = sd
	sim = CitySimulation.new()
	if demo:
		sim.reset_and_build_demo()
	else:
		sim.new_city(sd)
	from.clear()
	sim.quiet = false
	sim.notify.connect(func(t, _k):
		var m := RegEx.create_from_string("^발전 점수 \\+(\\d+) — (.+)$").search(t)
		if m != null:
			from[m.get_string(2)] = int(from.get(m.get_string(2), 0)) + int(m.get_string(1)))
	sim.grand_finished.connect(func(b): done["extensions" if GrandProjects.level(b) > 0 else "projects"] += 1)
	sim.pledge_kept.connect(func(_p): done["pledges"] += 1)
	sim.vote_held.connect(func(rec):
		done["won" if rec["win"] else "lost"] += 1
		done["votes"].append(rec["share"]))
	sim.rng.seed = sd
	seed(sd)   # Array.shuffle() below uses the global generator
	var tax := float(arg("tax", "9")) / 100.0
	for k in ["tax_res", "tax_com", "tax_ind", "tax_off"]:
		sim.state[k] = tax
	_make_plan()
	if scenario == "long":
		_more_plan()
	_find_spots()
	var t0 := Time.get_ticks_msec()
	var short := 0
	var spent_roads := 0
	var spent_util := 0
	var spent_svc := 0
	for day in range(days):
		# --- player decisions once per in-game day
		var empty := 0
		var unusable := 0
		for c in sim.zones.cells.values():
			if c["row"] == 0 and c["bid"] < 0 and c["zone"] != 0:
				if not sim.zones.footprint_from(c, 2, 2).is_empty():
					empty += 1
				else:
					unusable += 1
		# essential services come before more roads, like for a player who reads the petitions
		var reserve := 3000
		if caring:
			for e in [["unc_fire", "fire", 500], ["unc_health", "hospital", 700], ["unc_police", "police", 1100]]:
				if float(sim.state[e[0]]) < 0.30 or int(sim.state["population"]) < int(e[2]) or not sim.is_building_unlocked(e[1]):
					continue
				var cost_e: int = CitySimulation.BUILDING_SPECS[e[1]]["cost"]
				if int(sim.state["treasury"]) < cost_e + 2000:
					reserve = maxi(reserve, cost_e + 2000)
					short += 1
					if short > 12 and sim.loan_offer("small").get("why", "") == "":
						sim.take_loan("small")        # saving up leads nowhere: borrow, like a player would
						short = 0
				elif _place_service_near_city(e[1], {"fire": 1, "hospital": 2, "police": 4}[e[1]]):
					services_built[e[1]] = services_built.get(e[1], 0) + 1
					spent_svc += cost_e
		if scenario != "passive" and not demo:
			var tries := 0
			while empty < 40 and plan_i < plan.size() and tries < 3:
				tries += 1
				var before: int = sim.state["treasury"]
				var p: Array = plan[plan_i]
				var cost := sim.road_cost(p[0], p[1], p[2])
				if before < cost + reserve:
					break
				var res := sim.build_road(p[0], p[1], p[2])
				plan_i += 1
				spent_roads += before - sim.state["treasury"]
				if not res.is_empty():
					_zone_new(res["created"])
					empty += 30
		if scenario != "noutil" and not demo:
			if sim.state["power_use"] > sim.state["power_prod"] * 0.85 or sim.state["power_prod"] == 0.0:
				var bt := "solar" if sim.is_building_unlocked("solar") and sim.state["treasury"] > 40000 else "wind"
				var b0: int = sim.state["treasury"]
				if _place_any(bt, wind_spots):
					spent_util += b0 - sim.state["treasury"]
			if sim.state["water_use"] > sim.state["water_prod"] * 0.85 or sim.state["water_prod"] == 0.0:
				var b1: int = sim.state["treasury"]
				if _place_any("water", water_spots):
					spent_util += b1 - sim.state["treasury"]
			# Garbage & sewage (기피시설 kept away from housing)
			if int(sim.state["population"]) > 1300 and float(sim.state["garbage_cap"]) < float(sim.state["garbage_prod"]) * 1.1:
				var gt := "incinerator" if sim.is_building_unlocked("incinerator") and sim.state["treasury"] > 90000 else "landfill"
				var b3: int = sim.state["treasury"]
				if _place_any(gt, env_spots):
					spent_util += b3 - sim.state["treasury"]
			if int(sim.state["population"]) > 3600 and sim.is_building_unlocked("sewage") and float(sim.state["sewage_cap"]) < float(sim.state["water_use"]) * 1.05:
				var b4: int = sim.state["treasury"]
				if _place_any("sewage", env_spots):
					spent_util += b4 - sim.state["treasury"]
		if caring:
			var pop: int = sim.state["population"]
			for bt in ["park", "fire", "hospital", "school", "police", "park", "university", "fire", "police", "school", "hospital", "welfare", "drain_pump", "landmark"]:
				var want := 1 + pop / 4000
				if bt == "park": want = 1 + pop / 1500
				if bt == "landmark" or bt == "university": want = 1
				if bt == "welfare": want = pop / 6000
				if bt == "drain_pump": want = pop / 5000
				if services_built.get(bt, 0) >= want:
					continue
				if not sim.is_building_unlocked(bt):
					continue
				var cost: int = CitySimulation.BUILDING_SPECS[bt]["cost"]
				if sim.state["treasury"] < cost * 2 + 10000:
					continue
				var b2: int = sim.state["treasury"]
				if _place_service_near_city(bt):
					services_built[bt] = services_built.get(bt, 0) + 1
					spent_svc += b2 - sim.state["treasury"]
		_decide_issue()
		if goals:
			_pursue_goals()
		# --- simulate one day (40 s @ 1x)
		for _s in range(int(CitySimulation.DAY_SECONDS)):
			sim.step_frame(1.0, 1.0)
		var s: Dictionary = sim.state
		log_rows.append([int(s["daily_income"]), int(s["daily_upkeep"]), int(s["population"])])
		if int(s["day"]) <= 80:
			done["early"] = done["steps"]
		var aband := 0
		var building := 0
		var probs := 0
		for b in sim.buildings:
			if b["status"] == "abandoned": aband += 1
			elif b["status"] == "building": building += 1
			if not (b["problems"] as Array).is_empty(): probs += 1
		print("ROW %d sliver=%d pop=%d money=%d net=%d inc=%d upk=%d R=%.2f C=%.2f I=%.2f O=%.2f happy=%.2f unemp=%.2f bld=%d aband=%d probs=%d ms=%d pw=%.0f/%.0f wt=%.0f/%.0f goods=%.2f lv=%.0f traffic=%.2f" % [
			s["day"], unusable, s["population"], s["treasury"], s["daily_net"], s["daily_income"], s["daily_upkeep"],
			s["demand_r"], s["demand_c"], s["demand_i"], s["demand_o"], s["happiness"], s["unemployment"],
			sim.buildings.size(), aband, probs, s["milestone"], s["power_use"], s["power_prod"], s["water_use"], s["water_prod"],
			s["goods_ratio"], s["avg_land_value"], s["traffic_flow"]]
			+ " pm=%.0f gar=%.2f sew=%.2f old=%.2f price=%d pir=%.1f" % [s["pm25"], s["garbage_ratio"], s["sewage_untreated"],
			float(s["n_old"]) / maxf(1.0, float(s["n_child"]) + float(s["n_work"]) + float(s["n_old"])), int(s["house_price"]), s["pir"]]
			+ " nogrid=%d lowp=%d lines=%d" % [int(s.get("util_nogrid", 0)), int(s.get("util_lowpress", 0)), sim.util.lines.size()]
			+ " admin=%d contract=%d aging=%d svc=%d road=%d fiscal=%d" % [int(s["upkeep_admin"]), int(s["upkeep_contract"]), int(s["upkeep_aging"]),
			int(s["upkeep_services"]), int(s["upkeep_roads"]), int(s["fiscal_stage"])]
			+ " tour=%d draw=%d room=%d grow=%d pts=%d steps=%d poll=%.2f" % [int(s["income_tourism"]), int(s["tour_draw"]), int(s["tour_room"]),
			int(s["upkeep_growth"]), CityGrowth.points(sim), int(done["steps"]), float(s["poll_homes"])])
		if bool(s["dismissed"]):
			print("DISMISSED day=%d" % int(s["day"]))
			break
	var by_type := {}
	for b in sim.buildings:
		by_type[b["type"]] = by_type.get(b["type"], 0) + 1
	var lv := {}
	for b in sim.buildings:
		if b["zoned"]:
			var k: String = "%s_L%d" % [b["type"], b["level"]]
			lv[k] = lv.get(k, 0) + 1
	print("FIRES ", sim.state["fires"])
	print("SUMMARY scenario=%s roads_spent=%d util_spent=%d svc_spent=%d plan_used=%d/%d types=%s" % [scenario, spent_roads, spent_util, spent_svc, plan_i, plan.size(), str(by_type)])
	print("LEVELS ", lv)
	print("NEWS ", sim.news.slice(0, 5).map(func(n): return n["text"]))
	print("COUNCIL issues=%d petitions=%d open=%s" % [int(sim.state["issues_done"]), int(sim.state["petitions_done"]), str(sim.state["petitions"])])
	print("GOALS ", done, " points=", from, " points_left=", CityGrowth.points(sim), " awards=", (CityAwards.data(sim)["have"] as Array).size(), " have=", CityGrowth.data(sim)["have"])
	print("WALL_MS ", Time.get_ticks_msec() - t0)

# Like a player who uses the goals window
func _pursue_goals() -> void:
	# pledges: up to three of the things that come about anyway
	if CityPolitics.choosing(sim) and (CityPolitics.data(sim)["pick"] as Array).is_empty():
		var offer: Array = CityPolitics.data(sim)["offer"]
		var order := range(offer.size())
		order.sort_custom(func(a, b): return _liked(offer[a]) < _liked(offer[b]))
		for i in order.slice(0, CityPolitics.MAX_PLEDGES):
			CityPolitics.toggle(sim, i)
		CityPolitics.confirm(sim)
	# one national project at a time, or an extension of one that stands
	var saving := false
	if GrandProjects.busy(sim).is_empty():
		# (after two new ones it prefers to extend one)
		var begun: bool = int(done["projects"]) >= 2 * (int(done["extensions"]) + 1) and _extend_one()
		for g in GrandProjects.TYPES:
			if not begun and GrandProjects.why_not(sim, g) == "" and int(sim.state["treasury"]) > int(float(GrandProjects.total_cost(g)) * 0.6) + 10000:
				var at := ShotPresets.free_site(sim, g)
				if not at.is_empty() and sim.place_service(g, at["pos"], at["yaw"]):
					begun = true
		if not begun:
			saving = _can_extend() and not _extend_one()        # (only points are missing)
	# growth steps, whichever field takes its fancy
	if not saving:
		var open: Array = CityGrowth.NODES.keys().filter(func(id): return CityGrowth.why_not(sim, id) == "")
		if not open.is_empty() and CityGrowth.adopt(sim, open[taste.randi_range(0, open.size() - 1)]) == "":
			done["steps"] += 1
	# homes in the smoke of the factories
	if int(sim.state["day"]) % 3 == 0 and float(sim.state["poll_homes"]) > 0.03:
		var fit: Array = CleanAir.plan(sim, CleanAir.homes(sim), int(sim.state["treasury"]) / 4)["fit"]
		if not fit.is_empty() and CleanAir.fit(sim, fit) == "":
			done["filters"] += fit.size()

func _to_extend() -> Dictionary:
	for b in sim.facilities():
		if GrandProjects.is_grand(b["type"]) and not b.has("gp") and GrandProjects.level(b) < 2 and int(sim.state["treasury"]) > int(float(GrandProjects.ext_cost(b["type"], GrandProjects.level(b))) * 1.3):
			return b
	return {}

func _can_extend() -> bool:
	return not _to_extend().is_empty()

func _extend_one() -> bool:
	var b := _to_extend()
	return not b.is_empty() and GrandProjects.extend(sim, b) == ""

func _liked(p: Dictionary) -> int:
	var i := LIKES.find(p["m"])
	return (i if i >= 0 else 20) + int(p["lv"]) * 3

# Player-like: pay for the quick fix when the city can easily afford it
func _decide_issue() -> void:
	var iss: Dictionary = sim.state["issue"]
	if iss.is_empty():
		return
	var ch: Array = CityCouncil.ISSUES[iss["id"]]["choices"]
	for i in range(ch.size()):
		var cost := CityCouncil.cost_of(sim, ch[i])
		if cost * 5 <= int(sim.state["treasury"]) or i == ch.size() - 1 or iss["id"] == "bailout":
			CityCouncil.resolve_issue(sim, i)
			return

func _result(sd: String) -> Dictionary:
	var inc := 0.0
	var upk := 0.0
	var pop := 0.0
	var last := log_rows.slice(maxi(0, log_rows.size() - 10))
	for r in last:
		inc += r[0]
		upk += r[1]
		pop += r[2]
	return {"seed": sd, "ratio": inc / maxf(1.0, upk), "pop": pop / float(maxi(1, last.size())), "dismissed": bool(sim.state["dismissed"]), "done": done}

func _judge(scenario: String, runs: Array) -> int:
	var rule: Dictionary = RULES.get(scenario, {})
	var bad: Array[String] = []
	var ratio := 0.0
	var pop := 0.0
	for r in runs:
		ratio += r["ratio"] / runs.size()
		pop += r["pop"] / runs.size()
		print("CITY seed=%s ratio=%.2f pop=%d" % [r["seed"], r["ratio"], int(r["pop"])])
		if rule.has("each") and (r["ratio"] < float(rule["each"][0]) or r["ratio"] > float(rule["each"][1])):
			bad.append("seed %s: income/expenses %.2f outside %s" % [r["seed"], r["ratio"], str(rule["each"])])
		if rule.has("dismissed") and r["dismissed"] != bool(rule["dismissed"]):
			bad.append("seed %s: dismissed=%s" % [r["seed"], str(r["dismissed"])])
		if rule.has("steps") and (int(r["done"]["steps"]) < int(rule["steps"][0]) or int(r["done"]["steps"]) > int(rule["steps"][1])):
			bad.append("seed %s: %d growth steps, not %s" % [r["seed"], int(r["done"]["steps"]), str(rule["steps"])])
		if rule.has("early") and int(r["done"]["early"]) > int(rule["early"]):
			bad.append("seed %s: %d growth steps by day 80" % [r["seed"], int(r["done"]["early"])])
		if rule.has("projects") and int(r["done"]["projects"]) < int(rule["projects"]):
			bad.append("seed %s: %d projects finished" % [r["seed"], int(r["done"]["projects"])])
	if rule.has("ratio") and (ratio < float(rule["ratio"][0]) or ratio > float(rule["ratio"][1])):
		bad.append("income/expenses %.2f outside %s" % [ratio, str(rule["ratio"])])
	if rule.has("min_pop") and pop < float(rule["min_pop"]):
		bad.append("population %d < %d" % [int(pop), int(rule["min_pop"])])
	print("%s balance.%s ratio=%.2f pop=%d %s" % ["PASS" if bad.is_empty() else "FAIL", scenario, ratio, int(pop), " · ".join(bad)])
	return 0 if bad.is_empty() else 1

func _h(x: float, z: float) -> Vector3:
	return Vector3(x, TerrainField.sample_height(x, z) + 0.22, z)

func _make_plan() -> void:
	# Grid west of the river: spine along x=cx-175, avenues every 88 m, cross streets extending west
	var spacing := 88.0
	var z0 := cz + 140.0
	for k in range(9):
		var z := z0 - spacing * float(k)
		var zn := z - spacing
		plan.append([_h(cx - 175.0, z), _h(cx - 175.0, zn), 0])
		plan.append([_h(cx - 175.0, z), _h(cx - 345.0, z), 0])
		plan.append([_h(cx - 175.0, z), _h(cx - 60.0, z), 0])
	for k in range(9):
		var z := z0 - spacing * float(k)
		plan.append([_h(cx - 345.0, z), _h(cx - 345.0, z - spacing), 0])
		plan.append([_h(cx - 345.0, z), _h(cx - 515.0, z), 0])
	for k in range(9):
		var z := z0 - spacing * float(k)
		plan.append([_h(cx - 515.0, z), _h(cx - 515.0, z - spacing), 0])
		plan.append([_h(cx - 515.0, z), _h(cx - 685.0, z), 0])

# A long game needs more land: further blocks in the west
func _more_plan() -> void:
	var z0 := cz + 140.0
	for col in range(2):
		var x0 := cx - 685.0 - 170.0 * float(col)
		for k in range(9):
			var z := z0 - 88.0 * float(k)
			plan.append([_h(x0, z), _h(x0, z - 88.0), 0])
			plan.append([_h(x0, z), _h(x0 - 170.0, z), 0])

func _zone_new(seg_ids: Array) -> void:
	# Player-like: each road side becomes one district, chosen by the strongest current demand
	var s: Dictionary = sim.state
	for sid in seg_ids:
		for side in [1, -1]:
			var dr: float = s["demand_r"] + 0.15
			var dc: float = s["demand_c"]
			var di: float = s["demand_i"]
			var do_: float = s["demand_o"] if sim.is_zone_unlocked(ZoneGrid.Zone.OFFICE) else -1.0
			var z := ZoneGrid.Zone.RES_LOW
			var best := dr
			if dc > best: best = dc; z = ZoneGrid.Zone.COM_LOW
			if di > best: best = di; z = ZoneGrid.Zone.IND
			if do_ > best: best = do_; z = ZoneGrid.Zone.OFFICE
			if sim.is_zone_unlocked(ZoneGrid.Zone.RES_HIGH):
				if z == ZoneGrid.Zone.RES_LOW and sim.rng.randf() < 0.5: z = ZoneGrid.Zone.RES_HIGH
				if z == ZoneGrid.Zone.COM_LOW and sim.rng.randf() < 0.5: z = ZoneGrid.Zone.COM_HIGH
			for cid in sim.zones.seg_cells.get(sid, []):
				var c: Dictionary = sim.zones.cells[cid]
				if c["side"] == side and c["zone"] == 0:
					sim.zones.set_cell_zone(c, z)
			# demand reacts to what was just zoned (cheap anticipation)
			if z == ZoneGrid.Zone.RES_LOW or z == ZoneGrid.Zone.RES_HIGH: s["demand_r"] -= 0.25
			elif z == ZoneGrid.Zone.IND: s["demand_i"] -= 0.3
			elif z == ZoneGrid.Zone.OFFICE: s["demand_o"] -= 0.3
			else: s["demand_c"] -= 0.3
	sim.zones.version += 1

func _find_spots() -> void:
	for zz in range(-500, 260, 20):
		var z := cz + float(zz)
		var rx := TerrainField.river_center_x(z)
		for off in [-70.0, -85.0, -100.0]:
			var p := _h(rx + off, z)
			var ev := sim.evaluate_placement("water", p, 0.0)
			if ev["valid"] or ev["reason"] == "자금 부족":
				water_spots.append(p)
				break
	for k in range(60):
		wind_spots.append(_h(cx - 700.0 - float(k % 6) * 24.0, cz + 190.0 - float(k / 6) * 30.0))
	for k in range(80):
		env_spots.append(_h(cx - 950.0 - float(k % 8) * 70.0, cz - 150.0 - float(k / 8) * 70.0))

func _place_any(bt: String, spots: Array) -> bool:
	for p in spots:
		var ev := sim.evaluate_placement(bt, p, 0.0)
		if ev["valid"]:
			return sim.place_service(bt, p, 0.0)
	return false

# need: bit of the uncovered service (1 fire, 2 health, 4 police): only roads beside such buildings are tried
func _place_service_near_city(bt: String, need: int = 0) -> bool:
	# Try spots along built roads near the population centre
	var spots: Array[Vector3] = []
	if need > 0:
		for b in sim.buildings:
			if int(b.get("_uc", 0)) & need:
				spots.append(b["pos"])
	var segs := sim.roads.segments.values()
	segs.shuffle()
	for seg in segs:
		if seg["type"] == RoadNetwork.RoadType.SIX_LANE_HIGHWAY:
			continue
		var p := sim.roads.sample_pos(seg, 0.5) + sim.roads.sample_right(seg, 0.5) * 22.0
		if need > 0:
			var near := 0
			for q in spots:
				if q.distance_to(p) < 150.0:
					near += 1
			if near * 5 < spots.size():
				continue
		var ev := sim.evaluate_placement(bt, p, 0.0)
		if ev["valid"]:
			return sim.place_service(bt, p, 0.0)
	return false
