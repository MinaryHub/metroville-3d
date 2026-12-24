extends SceneTree
# Headless regression checks run by CI (.github/workflows/test-godot.yml) and locally:
#   godot --headless --path godot --editor --quit        (builds the class cache once)
#   godot --headless --path godot -s res://tools/ci_checks.gd
# Some sections only (they are independent, so they can run side by side): ... ci_checks.gd -- only=council,bank
# Prints PASS/FAIL per check and exits with code 1 when anything fails.

var failures: Array = []
var passes := 0
# A check function that dies on a script error never reports; the total catches that
const EXPECTED_CHECKS := 211
const SECTIONS := ["demo_city", "bank", "council", "districts_and_hanok", "utility_lines",
	"fire_dispatch", "traffic", "traffic_manners", "commute", "dust_scenario", "save_roundtrip",
	"backup_and_restore", "stage1_controls", "audio_synth", "mobile_large_city", "stage3_diagnostics_and_transit",
	"road_craft_and_ux", "stage4_landscape_and_variety", "signs_and_city_scale", "surface_shading", "map_pieces", "city_simulator_lab", "ai_tools",
	"phone_layout", "growth_plan", "national_projects", "wide_sites", "awards_and_rank", "late_money", "elections", "extensions", "clean_air", "map_alerts", "near_models", "auto_picture", "modes_and_daily", "front_end", "windows_icon", "camera_feel", "sliced_ticks", "big_city_frames", "uiwang_map", "newyork_map", "seoul_map"]

func check(name: String, ok: bool, info: String = "") -> void:
	if ok:
		passes += 1
		print("PASS  %s %s" % [name, info])
	else:
		failures.append(name)
		print("FAIL  %s %s" % [name, info])

func run_days(sim: CitySimulation, days: float) -> void:
	for i in range(int(CitySimulation.DAY_SECONDS * days)):
		sim.step_frame(1.0, 1.0)

func _initialize() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)   # nodes added to the root work from the first frame on

func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var only := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.substr(5).split(",")
	for section in SECTIONS:
		if only.is_empty() or section in only:
			call(section)
	if only.is_empty() and passes + failures.size() < EXPECTED_CHECKS:
		failures.append("missing %d checks (script error?)" % (EXPECTED_CHECKS - passes - failures.size()))
	print("CI %d passed, %d failed (%d s)" % [passes, failures.size(), (Time.get_ticks_msec() - t0) / 1000])
	if not failures.is_empty():
		print("FAILED: ", ", ".join(failures))
	quit(0 if failures.is_empty() else 1)

func demo() -> CitySimulation:
	var sim := CitySimulation.new()
	sim.reset_and_build_demo()
	return sim

func demo_city() -> void:
	var sim := demo()
	run_days(sim, 1)
	check("demo.population", int(sim.state["population"]) > 20000, str(sim.state["population"]))
	check("demo.power_grid", int(sim.state["util_nogrid"]) == 0 and int(sim.state["util_lowpress"]) == 0)
	check("demo.budget", int(sim.state["daily_net"]) > 0, str(sim.state["daily_net"]))

func bank() -> void:
	var sim := demo()
	run_days(sim, 1)
	check("bank.take", sim.take_loan("small") == "")
	check("bank.no_duplicate", sim.take_loan("small") != "")
	run_days(sim, 2)
	check("bank.repay", sim.repay_loan("small") == "" and sim.total_debt() == 0)
	var b := CitySimulation.new()
	b.new_city()
	b.take_loan("small")
	b.state["treasury"] = -50000
	run_days(b, 12)
	check("bank.credit_drops", b.credit_grade() != "AA" and b.credit_grade() != "AAA", b.credit_grade())

# City council: running costs, fiscal crisis, issues, petitions, records, start screen
func council() -> void:
	var per := func(p: int) -> float: return float(CityCouncil.admin_cost(p)) / float(p)
	check("council.admin_curve", CityCouncil.admin_cost(700) == 0 and per.call(3000) < per.call(15000) and per.call(1000000) < per.call(40000),
		"%.2f %.2f %.2f %.2f" % [per.call(3000), per.call(15000), per.call(40000), per.call(1000000)])
	check("council.contract_phases_in", CityCouncil.contract_cost(3000, 5000.0, 10) == 0 and CityCouncil.contract_cost(3000, 5000.0, 30) > 0
		and CityCouncil.contract_cost(3000, 5000.0, 60) > CityCouncil.contract_cost(3000, 5000.0, 30))
	check("council.dark_city_earns_little", CityCouncil.service_yield({"has_power": false, "has_water": false}) < 0.1 and CityCouncil.service_yield({"has_power": true, "has_water": true}) == 1.0)
	# fiscal ladder: red ink -> bailout offer -> dismissal; the city then waits for the player
	var b := CitySimulation.new()
	b.new_city()
	b.state["treasury"] = -50000
	var fired := [0]
	b.mayor_dismissed.connect(func(): fired[0] += 1)
	run_days(b, 2)
	var s1 := int(b.state["fiscal_stage"])
	run_days(b, 7)
	var offered: bool = str((b.state["issue"] as Dictionary).get("id", "")) == "bailout"
	run_days(b, 13)
	var d0 := int(b.state["day"])
	run_days(b, 2)
	check("council.fiscal_ladder", s1 == 1 and offered and bool(b.state["dismissed"]) and fired[0] == 1 and int(b.state["day"]) == d0,
		"stage=%d offer=%s dismissed=%s" % [s1, offered, b.state["dismissed"]])
	CityCouncil.reinstate(b)
	run_days(b, 2)
	check("council.reinstate", not bool(b.state["dismissed"]) and int(b.state["treasury"]) > 0 and int(b.state["day"]) == d0 + 2 and b.credit_grade() == CitySimulation.CREDIT_GRADES[-1])
	var bl := CitySimulation.new()
	bl.new_city()
	bl.state["treasury"] = -30000
	CityCouncil.raise_issue(bl, "bailout")
	var amt := CityCouncil.bailout_amount(bl)
	var berr := CityCouncil.resolve_issue(bl, 0)
	check("council.bailout", berr == "" and int(bl.state["treasury"]) == amt - 30000 and int(bl.state["treasury"]) > 0
		and not bl.active_loan("bailout").is_empty() and int(bl.state["upkeep_loans"]) > 0 and bl.payoff_amount("bailout") <= int(amt * 1.02), "₩%d payoff ₩%d" % [amt, bl.payoff_amount("bailout")])
	# issues
	var sim := demo()
	run_days(sim, 1)
	sim.state["treasury"] = 500000
	CityCouncil.raise_issue(sim, "outage")
	var bid := int(sim.state["outage_bid"])
	var prod0 := float(sim.state["power_prod"])
	sim.run_tick(0.0)
	var prod1 := float(sim.state["power_prod"])
	sim.state["treasury"] = 10
	var poor := CityCouncil.resolve_issue(sim, 0)
	sim.state["treasury"] = 500000
	var cost := CityCouncil.cost_of(sim, CityCouncil.ISSUES["outage"]["choices"][0])
	var rich := CityCouncil.resolve_issue(sim, 0)
	check("council.issue_outage", bid >= 0 and prod1 < prod0 and poor != "" and rich == "" and int(sim.state["outage_bid"]) == -1
		and int(sim.state["treasury"]) == 500000 - cost and float(sim.state["power_prod"]) == prod0 and cost > 0, "%.0f -> %.0f MW ₩%d" % [prod0, prod1, cost])
	CityCouncil.raise_issue(sim, "road")
	var sid := int(sim.state["closed_road_sid"])
	var closed0 := sim.roads.is_segment_closed(sid)
	var again := CitySimulation.new()
	again.load_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))
	var kept: bool = again.roads.is_segment_closed(sid) and str(again.state["issue"]["id"]) == "road" and again.state["issue"]["pos"] is Vector3
	run_days(again, 4)   # nobody decides: the free option happens by itself
	var auto_done: bool = (again.state["issue"] as Dictionary).get("id", "") != "road" and again.roads.is_segment_closed(sid)
	run_days(again, 7)
	check("council.issue_road_save_timeout", closed0 and kept and auto_done and not again.roads.is_segment_closed(sid),
		"closed=%s kept=%s auto=%s" % [closed0, kept, auto_done])
	CityCouncil.resolve_issue(sim, 0)
	var bad := ""
	for id in CityCouncil.ISSUES.keys():
		for i in range((CityCouncil.ISSUES[id]["choices"] as Array).size()):
			sim.state["treasury"] = 900000
			sim.state["loans"] = []
			CityCouncil.raise_issue(sim, id)
			var e := CityCouncil.resolve_issue(sim, i)
			if e != "" or not (sim.state["issue"] as Dictionary).is_empty():
				bad += " %s/%d %s" % [id, i, e]
	check("council.issue_options", bad == "", "%d issues%s" % [CityCouncil.ISSUES.size(), bad])
	var n_mods := (sim.state["mods"] as Array).size()
	for i in range(30):
		CityCouncil._tick_mods(sim)
	check("council.effects_expire", n_mods > 5 and (sim.state["mods"] as Array).is_empty(), "%d effects" % n_mods)
	# the what-if fast-forward has nobody to decide: no issues, no dismissal
	var wi := demo()
	wi.state["treasury"] = -900000
	for i in range(30):
		wi.step_macro_day(1)
	check("council.what_if_is_neutral", (wi.state["issue"] as Dictionary).is_empty() and not bool(wi.state["dismissed"]) and (wi.state["petitions"] as Array).is_empty())
	# petitions
	var pt := demo()
	run_days(pt, 1)
	pt.state["petitions"] = [{"id": "grow", "seq": 1, "target": 10.0, "days_left": 5, "reward": 5000}, {"id": "park", "seq": 2, "target": 999.0, "days_left": 1, "reward": 5000}]
	var m0 := int(pt.state["treasury"])
	CityCouncil._petition_day(pt)
	check("council.petition_reward_and_expiry", int(pt.state["treasury"]) == m0 + 5000 and int(pt.state["petitions_done"]) == 1 and (pt.state["petitions"] as Array).size() <= 1)
	run_days(pt, 8)
	var texts: Array = (pt.state["petitions"] as Array).map(func(p): return CityCouncil.petition_text(p))
	check("council.petitions_arrive", int(pt.state["petition_seq"]) > 0 and texts.all(func(t): return not str(t).contains("%s")), str(texts))
	# ageing public buildings and renovation
	pt.state["treasury"] = 900000
	pt.state["day"] = int(pt.state["day"]) + 200
	pt.run_tick(0.0)
	var age0 := int(pt.state["upkeep_aging"])
	var rerr := CityCouncil.renovate_all(pt)
	check("council.renovation", age0 > 1000 and rerr == "" and int(pt.state["upkeep_aging"]) == 0, "₩%d/일" % age0)
	# scenario stars and records
	var rp := "user://ci_records.cfg"
	DirAccess.remove_absolute(rp)
	var sc := CitySimulation.new()
	sc.start_scenario("birth")
	sc.state["day"] = int(sc.state["day"]) + 10
	sc.state["happiness"] = 0.7
	var fast := ScenarioRecords.evaluate(sc)
	sc.state["day"] = int(sc.state["day"]) + 20
	sc.state["happiness"] = 0.4
	var slow := ScenarioRecords.evaluate(sc)
	var first := ScenarioRecords.record("birth", 2, 20, rp)
	var worse := ScenarioRecords.record("birth", 1, 5, rp)
	var better := ScenarioRecords.record("birth", 2, 12, rp)
	var rec := ScenarioRecords.best("birth", rp)
	check("council.scenario_records", int(fast["stars"]) == 3 and int(slow["stars"]) == 1 and first and not worse and better
		and int(rec["stars"]) == 2 and int(rec["days"]) == 12 and int(rec["wins"]) == 3, "%s %s %s" % [fast["stars"], slow["stars"], rec])
	DirAccess.remove_absolute(rp)
	# HUD: preset cities are generated silently, issue dialog, start screen, dismissal dialog
	var hs := CitySimulation.new()
	var hud := SkylinesHUD.new()
	hud.setup(hs)
	hs.reset_and_build_demo()
	check("hud.demo_builds_quietly", hud._toast_box.get_child_count() == 0 and not hs.quiet, "%d toasts" % hud._toast_box.get_child_count())
	hs.state["treasury"] = 500000
	CityCouncil.raise_issue(hs, "festival")
	hud.council.on_issue_raised()
	var opened: bool = hud.council.issue_modal.visible and hud.council.holds_time() and not hud.council.blocks_input()
	hud.council.cancel()
	hud.refresh_telemetry(hs)
	var badge: bool = hud.council.issue_badge.visible and not hud.council.holds_time()
	hud.council.open_issue()
	hud.council._issue_btns[0].pressed.emit()
	check("hud.issue_dialog", opened and badge and (hs.state["issue"] as Dictionary).is_empty() and not hud.council.issue_modal.visible and not hud.council.issue_badge.visible,
		"open=%s badge=%s" % [opened, badge])
	hs.state["fiscal_stage"] = 3
	hs.state["dismissed"] = true
	hud.refresh_telemetry(hs)
	var fm: bool = hud.council.fired_modal.visible and hud.council.blocks_input()
	hud.council._open_menu(1)
	var fm2: bool = not hud.council.fired_modal.visible and hud._menu_panel.visible
	hud.close_panels()
	CityCouncil.reinstate(hs)
	hud.refresh_telemetry(hs)
	check("hud.dismissal_dialog", fm and fm2 and not hud.council.fired_modal.visible)
	var slot_path := SaveSystem.path_for("slot3")
	var own_save := FileAccess.get_file_as_bytes(slot_path)   # a developer's own save is put back afterwards
	SaveSystem.save(hs, "slot3")
	var newest := SaveSystem.latest()
	hud.council.show_start()
	var picked := [""]
	hud.council.continue_requested.connect(func(slot): picked[0] = slot)
	hud.council._continue_btn.pressed.emit()
	var blocks: bool = hud.council.blocks_input() and hud.is_pointer_over_ui(Vector2(5, 5))
	hud.council.hide_start()
	check("hud.start_screen_continue", str(newest.get("slot", "")) == "slot3" and picked[0] == "slot3" and blocks and not hud.council.holds_time()
		and not FileAccess.file_exists(SaveSystem.path_for("slot3") + ".tmp"), str(newest.get("slot", "")))
	SaveSystem.delete("slot3")
	if not own_save.is_empty():
		FileAccess.open(slot_path, FileAccess.WRITE).store_buffer(own_save)
	hud.free()
	# the assistant sees the open issue and can decide it
	var ai_sim := CitySimulation.new()
	var ai := CityAITools.new(ai_sim, null)
	ai_sim.state["treasury"] = 500000
	CityCouncil.raise_issue(ai_sim, "strike")
	var hall: Dictionary = ai.execute("get_city_status", {}).get("city_hall", {})
	var ai_bad := ai.execute("decide_issue", {"choice": 9})
	var ai_ok := ai.execute("decide_issue", {"choice": 1})
	check("council.ai_decides_issue", hall.has("issue") and not bool(ai_bad["ok"]) and bool(ai_ok["ok"]) and (ai_sim.state["issue"] as Dictionary).is_empty()
		and int(ai_sim.state["treasury"]) < 500000 and not bool(ai.execute("decide_issue", {"choice": 0})["ok"]), str(ai_ok))
	# a town that empties out keeps paying for its contracts (found by the balance bot: it used to turn a profit)
	var pk := CitySimulation.new()
	pk.new_city(7)
	pk.state["peak_pop"] = 2500
	pk.run_tick(0.0)
	check("council.peak_population_kept", int(pk.state["population"]) < 2500 and int(pk.state["peak_pop"]) == 2500, "pop=%d peak=%d" % [int(pk.state["population"]), int(pk.state["peak_pop"])])

func districts_and_hanok() -> void:
	var sim := demo()
	sim.state["unlock_all"] = true
	var house: Dictionary = {}
	for x in sim.buildings:
		if x["type"] == "res_low":
			house = x
			break
	var did := sim.create_district(house["pos"], 120.0, "북촌동")
	check("district.create", did > 0 and sim.districts.get_d(did).get("name", "") == "북촌동")
	sim.set_district_policy(did, "heritage", true)
	sim.run_tick(0.0)
	check("district.hanok", bool(house.get("hanok", false)))
	var ind: Dictionary = {}
	for x in sim.buildings:
		if x["type"] == "ind":
			ind = x
			break
	var di := sim.create_district(ind["pos"], 200.0, "공단동")
	check("district.spec", sim.set_district_spec(di, "hightech"))
	sim.run_tick(0.0)
	check("district.spec_applied", str(ind.get("dspec", "")) == "hightech")

func utility_lines() -> void:
	var sim := demo()
	sim.state["unlock_all"] = true
	sim.state["treasury"] = 5000000
	var cx := TerrainField.WORLD_CENTER
	var cz := TerrainField.WORLD_CENTER
	for tx in range(-6, 7):
		for tz in range(-6, 7):
			sim.owned_tiles[CitySimulation.tile_of(Vector3(cx + tx * CitySimulation.TILE, 0, cz + tz * CitySimulation.TILE))] = true
	var far := Vector3.INF
	for k in range(200):
		var ang := TAU * float(k) / 50.0
		var p := Vector3(cx + cos(ang) * (1400.0 + float(k / 50) * 300.0), 0, cz + sin(ang) * (1400.0 + float(k / 50) * 300.0))
		var ok := true
		for dx in [-160.0, 0.0, 160.0]:
			if TerrainField.is_water(p.x + dx, p.z) or TerrainField.is_water(p.x + dx, p.z + 40.0):
				ok = false
		if ok and sim.roads.distance_to_roads(p, 600.0) >= 600.0:
			far = p
			break
	check("utility.site", far != Vector3.INF)
	var a := far + Vector3(-150, 0, 0)
	sim.build_road(a, far + Vector3(150, 0, 0), RoadNetwork.RoadType.TWO_LANE)
	sim.place_service("park", far + Vector3(0, 0, 30), 0.0)
	run_days(sim, 1)
	var park: Dictionary = sim.buildings[sim.buildings.size() - 1]
	check("utility.island_unpowered", not park["has_power"], str(park.get("util_why", "")))
	var best := INF
	var tgt := Vector3.ZERO
	for sg in sim.roads.segments.values():
		var d := Vector2(sg["p1"].x - far.x, sg["p1"].z - far.z).length()
		if d > 400.0 and d < best:
			best = d
			tgt = sg["p1"]
	var n := int(ceil(best / 3500.0))
	var prev := a
	for i in range(1, n + 1):
		var q := a.lerp(tgt, float(i) / float(n))
		sim.build_utility_line("power", prev, q)
		prev = q
	run_days(sim, 1)
	check("utility.line_powers_island", park["has_power"])

func fire_dispatch() -> void:
	var sim := demo()
	run_days(sim, 1)
	var fs: Dictionary = {}
	for x in sim.buildings:
		if x["type"] == "fire":
			fs = x
			break
	var near: Dictionary = {}
	for x in sim.buildings:
		if x["zoned"] and x["status"] == "active" and Vector2(x["pos"].x - fs["pos"].x, x["pos"].z - fs["pos"].z).length() < 200.0:
			near = x
			break
	sim.ignite(near)
	check("fire.dispatched", near.has("fire_unit"))
	for i in range(600):
		sim.step_frame(0.1, 1.0)
		if near["status"] != "burning":
			break
	check("fire.extinguished", near["status"] == "active" and sim.buildings.has(near), "resp=%.1f" % sim.fleet.avg("fire"))
	# with every engine out, one on its way home takes the next call
	for i in range(900):
		if sim.fleet.count("fire") == 0:
			break
		sim.step_frame(0.1, 1.0)
	var homes: Array = sim.buildings.filter(func(b): return b["zoned"] and b["status"] == "active" and ServiceFleet.node_of(sim, b) >= 0)
	var engines := ServiceFleet.unit_cap(sim, "fire")
	for i in range(engines):
		sim.ignite(homes[i * 7])
	var next: Dictionary = homes[homes.size() - 1]
	for i in range(900):
		sim.step_frame(0.1, 1.0)
		if sim.fleet.units.any(func(u): return u["svc"] == "fire" and u["phase"] == "back"):
			break
	var out := sim.fleet.count("fire")
	sim.ignite(next)
	check("fire.turned_round", out == engines and next.has("fire_unit") and not next.get("fire_lost", false) and sim.fleet.count("fire") == engines, "%d of %d" % [out, engines])

func traffic() -> void:
	var sim := demo()
	var sig := 0
	for nid in sim.roads.nodes.keys():
		if sim.roads.is_signalized(nid):
			sig += 1
	check("traffic.signals", sig > 0, str(sig))
	var waits := 0
	for i in range(int(CitySimulation.DAY_SECONDS) * 5):
		sim.step_frame(0.2, 1.0)
		waits = maxi(waits, sim.signal_waits)
	check("traffic.cars_wait_at_red", waits > 0, str(waits))
	var sid := -1
	for s in sim.roads.segments.values():
		if int(s["type"]) == RoadNetwork.RoadType.TWO_LANE and float(s["length"]) > 60.0 and not s.get("regional", false):
			sid = s["id"]
			break
	var sg: Dictionary = sim.roads.segments[sid]
	sim.toggle_oneway(sid)
	var back := sim.roads.find_route(sg["end_id"], sg["start_id"])
	check("traffic.oneway_respected", not (back.get("segments", []) as Array).has(sid))

# Two vehicles that stand in each other
func _overlap(a: Dictionary, b: Dictionary) -> bool:
	var d := Vector2(b["pos"].x - a["pos"].x, b["pos"].z - a["pos"].z)
	if d.length_squared() > 130.0 or absf(a["pos"].y - b["pos"].y) > 2.0:
		return false
	var fa := Vector2(a["dir"].x, a["dir"].z).normalized()
	var fb := Vector2(b["dir"].x, b["dir"].z).normalized()
	var ha := _half_size(a)
	var hb := _half_size(b)
	for ax in [fa, fa.orthogonal(), fb, fb.orthogonal()]:
		var ea := absf(fa.dot(ax)) * ha.x + absf(fa.orthogonal().dot(ax)) * ha.y
		var eb := absf(fb.dot(ax)) * hb.x + absf(fb.orthogonal().dot(ax)) * hb.y
		if absf(d.dot(ax)) > (ea + eb) * 0.92:
			return false
	return true

func _half_size(v: Dictionary) -> Vector2:
	if v.has("bus_line"):
		return Vector2(5.4, 1.25)
	return Vector2(3.3, 1.18) if v["is_truck"] or v.get("svc", "police") != "police" else Vector2(2.3, 0.9)

func traffic_manners() -> void:
	var sim := demo()
	var step := 1.0 / 30.0
	var pairs := 0
	var seen := 0
	var odd := 0            # sudden leaps and turns
	var stops := {}         # buses that waited at a stop
	var last := {}
	for f in range(1500):
		sim.step_frame(step, 1.0)
		if f < 450:
			continue
		var all: Array = []
		all.append_array(sim.vehicles)
		all.append_array(sim.buses)
		all.append_array(sim.fleet.units.filter(func(u): return u.has("car") and u["phase"] != "work" and float(u["size"]) > 0.1))
		var now := {}
		for v in all:
			now[v["id"]] = [v["pos"], v["dir"]]
			if last.has(v["id"]):
				var was: Array = last[v["id"]]
				if (v["pos"] as Vector3).distance_to(was[0]) > 2.5 or (v["dir"] as Vector3).dot(was[1]) < 0.86:
					odd += 1
			var c: TrafficFlow.Car = v.get("car")
			if c != null and c.bus and c.halt_x >= 0.0 and c.speed < 0.1 and c.halt_x - c.x < 1.0:
				stops[v["id"]] = true
		last = now
		if f % 10 == 0:
			seen += all.size()
			for i in range(all.size()):
				for j in range(i + 1, all.size()):
					if _overlap(all[i], all[j]):
						pairs += 1
	check("traffic.cars_keep_apart", seen > 5000 and pairs * 200 < seen, "%d pairs in %d" % [pairs, seen])
	check("traffic.smooth_driving", odd <= 3, "%d leaps" % odd)
	check("traffic.buses_stop", stops.size() > 0, str(stops.size()))

func commute() -> void:
	var sim := demo()
	run_days(sim, 1)
	var trips := 0
	for v in sim.vehicles:
		if v.has("trip"):
			trips += 1
	check("commute.trips", trips > sim.vehicles.size() / 2, "%d/%d" % [trips, sim.vehicles.size()])
	# morning rush: more cars than at night
	sim.state["time_hours"] = 3.0
	var night := sim.target_vehicle_count()
	sim.state["time_hours"] = 8.0
	var rush := sim.target_vehicle_count()
	check("commute.rush_hour", rush > night, "%d > %d" % [rush, night])

func dust_scenario() -> void:
	var good := CitySimulation.new()
	good.start_scenario("dust")
	good.state["unlock_all"] = true
	good.state["treasury"] = 400000
	good.set_policy("dust", true)
	good.set_policy("transit_free", true)
	good.set_policy("greenbelt", true)
	var ids: Array = []
	for b in good.buildings:
		if b["type"] == "ind" and ids.size() < 6:
			ids.append(b["id"])
	for bid in ids:
		good.bulldoze_by_id(bid)
	run_days(good, 13)
	var bad := CitySimulation.new()
	bad.start_scenario("dust")
	run_days(bad, 13)
	check("scenario.dust_winnable", str(good.state["sc_result"]) == "win", str(good.state["sc_result"]))
	check("scenario.dust_needs_action", str(bad.state["sc_result"]) == "lose", str(bad.state["sc_result"]))

func save_roundtrip() -> void:
	var sim := demo()
	sim.state["unlock_all"] = true
	run_days(sim, 1)
	sim.take_loan("small")
	var did := sim.create_district(sim.buildings[10]["pos"], 100.0, "저장동")
	var err := SaveSystem.save(sim, "ci_slot", {})
	var s2 := CitySimulation.new()
	var lerr := SaveSystem.load_into(s2, "ci_slot", {})
	SaveSystem.delete("ci_slot")
	check("save.ok", err == "" and (lerr == "" or lerr == "OK_TERRAIN"), err + lerr)
	check("save.buildings", s2.buildings.size() == sim.buildings.size(), "%d/%d" % [s2.buildings.size(), sim.buildings.size()])
	check("save.loans_districts", (s2.state["loans"] as Array).size() == 1 and not s2.districts.find_by_name("저장동").is_empty())
	check("save.utility", s2.util.lines.size() == sim.util.lines.size())

# v1.14: junction signal override, per-service budgets, undo of road/zone/bulldoze/oneway/signal actions
func stage1_controls() -> void:
	var sim := demo()
	sim.state["unlock_all"] = true
	sim.state["treasury"] = 5000000
	run_days(sim, 0.3)
	# --- signals
	var jn := -1
	for nid in sim.roads.nodes.keys():
		if sim.roads.can_control_signal(nid) and sim.roads.is_signalized(nid):
			jn = nid
			break
	sim.set_signal_mode(jn, RoadNetwork.SIG_OFF)
	var off_ok := jn >= 0 and not sim.roads.is_signalized(jn)
	sim.set_signal_mode(jn, RoadNetwork.SIG_ON)
	var r2 := RoadNetwork.new()
	r2.from_dict(sim.roads.to_dict())
	check("signal.modes", off_ok and sim.roads.is_signalized(jn) and r2.signal_mode(jn) == RoadNetwork.SIG_ON and r2.is_signalized(jn))
	sim.set_signal_mode(jn, RoadNetwork.SIG_AUTO)
	# --- budgets
	sim.run_tick(0.0)
	var up0 := int(sim.state["upkeep_services"])
	var pow0 := float(sim.state.get("power_prod", 0.0))
	for k in CitySimulation.BUDGET_KEYS:
		sim.set_budget(k, 0.5)
	sim.run_tick(0.0)
	var up1 := int(sim.state["upkeep_services"])
	var pow1 := float(sim.state.get("power_prod", 0.0))
	check("budget.scales", up1 < up0 * 0.6 and (pow0 == 0.0 or pow1 < pow0), "upkeep %d→%d power %.0f→%.0f" % [up0, up1, pow0, pow1])
	sim.set_budget("fire", 1.3)
	var err := SaveSystem.save(sim, "ci_s1", {})
	var s2 := CitySimulation.new()
	SaveSystem.load_into(s2, "ci_s1", {})
	SaveSystem.delete("ci_s1")
	var s3 := CitySimulation.new()
	s3.new_city()
	check("budget.persist", err == "" and is_equal_approx(s2.budget("fire"), 1.3) and is_equal_approx(s2.budget("power"), 0.5) and is_equal_approx(s3.budget("fire"), 1.0))
	for k in CitySimulation.BUDGET_KEYS:
		sim.set_budget(k, 1.0)
	# --- undo: road crossing an existing street (splits it, may clear buildings)
	var undo := UndoStack.new(sim)
	var sid := -1
	for s in sim.roads.segments.values():
		if int(s["type"]) == RoadNetwork.RoadType.TWO_LANE and float(s["length"]) > 80.0 and not s.get("regional", false) and int(s.get("elev", 0)) == 0 and not s["is_bridge"]:
			sid = s["id"]
			break
	var sg: Dictionary = sim.roads.segments[sid]
	var mid := sim.roads.sample_pos(sg, 0.5)
	var dir := (sg["p2"] - sg["p1"]) as Vector3
	var perp := Vector3(-dir.z, 0, dir.x).normalized()
	var a := mid - perp * 70.0
	var b := mid + perp * 70.0
	var seg_ids := sim.roads.segments.keys()
	seg_ids.sort()
	var nb := sim.buildings.size()
	var tr0 := int(sim.state["treasury"])
	var rr := Rect2(Vector2(a.x, a.z), Vector2.ZERO).expand(Vector2(b.x, b.z)).grow(60.0)
	var res: Dictionary = undo.single("도로 건설", rr, func(): return sim.build_road(a, b, RoadNetwork.RoadType.TWO_LANE))
	var built := not res.is_empty() and sim.roads.segments.size() > seg_ids.size()
	undo.undo()
	var after := sim.roads.segments.keys()
	after.sort()
	check("undo.road", built and after == seg_ids and sim.buildings.size() == nb and int(sim.state["treasury"]) == tr0,
		"built=%s segs %d/%d blds %d/%d ₩%d" % [built, after.size(), seg_ids.size(), sim.buildings.size(), nb, int(sim.state["treasury"]) - tr0])
	# --- undo: bulldoze a zoned building, then oneway + signal toggles
	var vic: Dictionary = {}
	for x in sim.buildings:
		if x["zoned"] and x["status"] == "active" and float(x["w"]) <= 30.0 and x["type"] != "apt_complex":
			vic = x
			break
	var vid: int = vic["id"]
	var vpos: Vector3 = vic["pos"]
	undo.single("건물 철거", Rect2(vpos.x - 30, vpos.z - 30, 60, 60), func(): return sim.bulldoze_by_id(vid))
	var gone := not sim._b_index.has(vid)
	undo.undo()
	check("undo.bulldoze", gone and sim._b_index.has(vid) and sim.get_building(vid)["type"] == vic["type"])
	var sg2: Dictionary = sim.roads.segments[sid]
	undo.single("일방통행", (sg2["aabb"] as Rect2).grow(4.0), func(): return sim.toggle_oneway(sid))
	var ow_set := int(sim.roads.segments[sid].get("oneway", 0)) != 0
	var jp: Vector3 = sim.roads.nodes[jn]["pos"]
	undo.single("신호", Rect2(jp.x - 6, jp.z - 6, 12, 12), func(): return sim.cycle_signal_mode(jn))
	var sig_set := sim.roads.signal_mode(jn) != RoadNetwork.SIG_AUTO
	undo.undo()
	undo.undo()
	check("undo.oneway_signal", ow_set and sig_set and int(sim.roads.segments[sid].get("oneway", 0)) == 0 and sim.roads.signal_mode(jn) == RoadNetwork.SIG_AUTO)
	# --- undo: zone painting
	var cell_pos: Vector3 = vpos
	var before := {}
	for cid in sim.zones.query_radius(cell_pos, 20.0):
		before[cid] = int(sim.zones.cells[cid]["zone"])
	undo.begin("용도지역 해제")
	undo.act(Rect2(cell_pos.x - 24, cell_pos.z - 24, 48, 48), func(): sim.paint_zone(cell_pos, 20.0, 0))
	undo.commit()
	var cleared := false
	for cid in before.keys():
		if int(before[cid]) != 0 and sim.zones.cells.has(cid) and int(sim.zones.cells[cid]["zone"]) == 0:
			cleared = true
	undo.undo()
	var same := true
	for cid in before.keys():
		var c := sim.zones.cell_at(sim.zones.cells[cid]["pos"]) if sim.zones.cells.has(cid) else {}
		if c.is_empty() or int(c["zone"]) != int(before[cid]):
			same = false
	check("undo.zone", cleared and same and not before.is_empty() and not undo.can_undo(), "%d cells" % before.size())
	run_days(sim, 0.2)
	check("undo.sim_stable", sim.buildings.size() > 0 and int(sim.state["population"]) > 0)

# v1.15: synthesized sound effects & seamless ambience loops, ambience mix rule, audio settings persistence
static func _pcm(w: AudioStreamWAV, i: int) -> float:
	return float(w.data.decode_s16(i * 2)) / 32000.0

func audio_synth() -> void:
	var t0 := Time.get_ticks_msec()
	var ok := true
	var info := ""
	for n in GameAudio.SFX_NAMES:
		var w := GameAudio.make_sfx(n)
		var peak := 0.0
		for i in range(0, w.data.size() / 2, 3):
			peak = maxf(peak, absf(_pcm(w, i)))
		if w.data.size() < 1000 or peak < 0.05 or peak > 1.0:
			ok = false
			info += " %s peak=%.2f" % [n, peak]
	check("audio.sfx", ok, "%d effects%s" % [GameAudio.SFX_NAMES.size(), info])
	var t1 := Time.get_ticks_msec()
	var seam := true
	info = ""
	for n in GameAudio.AMB_NAMES:
		var w := GameAudio.make_ambience(n)
		var cnt := w.data.size() / 2
		var peak := 0.0
		var step := 0.0
		for i in range(1, cnt):
			var a := _pcm(w, i)
			peak = maxf(peak, absf(a))
			step = maxf(step, absf(a - _pcm(w, i - 1)))
		var jump := absf(_pcm(w, 0) - _pcm(w, cnt - 1))
		if w.loop_mode != AudioStreamWAV.LOOP_FORWARD or w.loop_end != cnt or peak < 0.02 or jump > step + 0.02:
			seam = false
		info += " %s(peak %.2f seam %.3f)" % [n, peak, jump]
	var mus_ok := true
	var mus_info := ""
	for n in GameAudio.MUS_NAMES:
		var w := GameAudio.make_music(n)
		var cnt := w.data.size() / 2
		var peak := 0.0
		for i in range(0, cnt, 5):
			peak = maxf(peak, absf(_pcm(w, i)))
		var jump := absf(_pcm(w, 0) - _pcm(w, cnt - 1))
		mus_ok = mus_ok and w.loop_mode == AudioStreamWAV.LOOP_FORWARD and cnt == 32 * GameAudio.MUS_RATE and peak > 0.2 and peak < 0.95 and jump < 0.1
		mus_info += " %s(peak %.2f seam %.3f)" % [n, peak, jump]
	check("audio.music_loops", mus_ok, mus_info)
	check("audio.ambience_loops", seam, "%s · synth %d+%d ms" % [info, t1 - t0, Time.get_ticks_msec() - t1])
	var close_day := GameAudio.ambience_mix(120.0, 13.0, 0.8, false)
	var far_day := GameAudio.ambience_mix(3000.0, 13.0, 0.8, false)
	var close_night := GameAudio.ambience_mix(120.0, 1.0, 0.2, false)
	var paused := GameAudio.ambience_mix(120.0, 13.0, 0.8, true)
	check("audio.mix", close_day["traffic"] > far_day["traffic"] and far_day["wind"] > close_day["wind"]
		and close_night["crickets"] > close_night["birds"] and close_day["birds"] > close_night["birds"] and paused["traffic"] < close_day["traffic"])
	var ga := GameAudio.new()
	ga.enabled = false
	ga.cfg_path = "user://ci_audio.cfg"
	ga.vol["sfx"] = 0.35
	ga.muted = true
	ga.save_settings()
	var gb := GameAudio.new()
	gb.cfg_path = "user://ci_audio.cfg"
	gb.load_settings()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://ci_audio.cfg"))
	check("audio.settings", is_equal_approx(float(gb.vol["sfx"]), 0.35) and gb.muted and is_equal_approx(float(gb.vol["master"]), 0.8))
	ga.free()
	gb.free()

# v1.15: mobile large-city optimizations (merged simple towers/apts/parks, no Label3Ds, sim vehicle/fleet limits & zoned_row0)
func mobile_large_city() -> void:
	var bb := BuildingBuilder.new()
	bb.mobile_simple = true
	bb.no_labels = true
	var labels := 0
	for spec in [["tower", 30.0, 30.0, 220.0], ["apt_complex", 90.0, 70.0, 60.0], ["park", 32.0, 32.0, 4.0], ["res_high", 24.0, 24.0, 40.0]]:
		var b := {"id": 101, "type": spec[0], "pos": Vector3.ZERO, "yaw": 0.0, "w": spec[1], "d": spec[2], "h": spec[3],
			"level": 3, "style": 2, "status": "active", "zoned": spec[0] == "res_high", "name": "테스트단지"}
		var n := bb.build_building(b)
		labels += n.find_children("*", "Label3D", true, false).size()
		var merged := n.get_meta("merged") as MeshInstance3D if n.has_meta("merged") else null
		if merged == null or merged.mesh == null or merged.mesh.get_surface_count() == 0:
			labels = 999
		n.free()
	check("mobile.simple_meshes_no_labels", labels == 0, "labels=%d" % labels)
	var sim := demo()
	sim.vehicle_limit = 45
	sim.fleet.max_units = 20
	run_days(sim, 0.5)
	check("mobile.sim_caps", sim.vehicles.size() <= 45 and sim.fleet.units.size() <= 20, "veh=%d fleet=%d" % [sim.vehicles.size(), sim.fleet.units.size()])
	check("mobile.zoned_row0_index", sim.zones.zoned_row0.size() < sim.zones.cells.size(), "row0=%d/%d" % [sim.zones.zoned_row0.size(), sim.zones.cells.size()])

# Stage 3: vehicle/road inspection, traffic routes view, transit line manager & save compatibility
func stage3_diagnostics_and_transit() -> void:
	var sim := demo()
	for _i in range(40):
		sim.step_frame(0.15, 1.0)
	var v_ok := false
	var v_info := ""
	if not sim.vehicles.is_empty():
		var v0: Dictionary = sim.vehicles[0]
		var found := sim.find_vehicle(int(v0["id"]))
		var s := sim.vehicle_summary(found)
		v_ok = not found.is_empty() and str(s.get("title", "")) != "" and str(s.get("origin", "")) != "" and str(s.get("dest", "")) != "" and not (s.get("segs", []) as Array).is_empty()
		v_info = "%s %s->%s segs=%d" % [str(s.get("title", "")), str(s.get("origin", "")), str(s.get("dest", "")), (s.get("segs", []) as Array).size()]
	check("stage3.vehicle_inspect", v_ok, v_info)
	var best_n := 0
	for sid in sim.roads.segments.keys():
		best_n = maxi(best_n, int(sim.routes_for_segment(int(sid), 40)["total"]))
	var b_info := {}
	for b in sim.buildings:
		if b["zoned"] and b["status"] == "active":
			b_info = sim.routes_for_building(int(b["id"]), 24)
			if int(b_info["total"]) > 0:
				break
	check("stage3.routes_view", best_n > 0 and not b_info.is_empty(), "peak_seg_trips=%d bld_trips=%d" % [best_n, int(b_info.get("total", 0))])
	var m_ok := false
	var b_ok := false
	var save_ok := false
	if not sim.metro_lines.is_empty() and not sim.bus_lines.is_empty():
		var ml_id := int(sim.metro_lines[0]["id"])
		var bl_id := int(sim.bus_lines[0]["id"])
		var new_mcol := Color(0.95, 0.25, 0.45)
		var new_bcol := Color(0.15, 0.85, 0.55)
		m_ok = sim.metro_rename_line(ml_id, "급행1호선") and sim.metro_set_color(ml_id, new_mcol)
		var up0 := sim.line_daily_upkeep(sim.bus_lines[0], false)
		var bc := sim.bus_set_count(bl_id, 7)
		var up1 := sim.line_daily_upkeep(sim.bus_lines[0], false)
		b_ok = sim.bus_rename_line(bl_id, "순환77번") and sim.bus_set_color(bl_id, new_bcol) and bc == 7 and sim.line_bus_count(sim.bus_lines[0]) == 7 and up1 > up0
		var d := sim.to_dict()
		var s2 := CitySimulation.new()
		s2.load_dict(d)
		var ml2 := s2.find_line(s2.metro_lines, ml_id)
		var bl2 := s2.find_line(s2.bus_lines, bl_id)
		var rt_ok := str(ml2.get("name", "")) == "급행1호선" and (ml2.get("color", Color.BLACK) as Color).is_equal_approx(new_mcol) \
			and str(bl2.get("name", "")) == "순환77번" and int(bl2.get("buses_override", -1)) == 7 and s2.line_bus_count(bl2) == 7
		# Legacy save compatibility: strip color & buses_override keys
		for l in d["metro_lines"]:
			(l as Dictionary).erase("color")
		for l in d["bus_lines"]:
			(l as Dictionary).erase("color")
			(l as Dictionary).erase("buses_override")
		var s3 := CitySimulation.new()
		s3.load_dict(d)
		var bl3 := s3.find_line(s3.bus_lines, bl_id)
		var leg_ok := not bl3.is_empty() and s3.line_bus_count(bl3) >= 1 and bl3.has("color")
		save_ok = rt_ok and leg_ok
	check("stage3.transit_manager", m_ok and b_ok, "metro=%s bus=%s" % [m_ok, b_ok])
	check("stage3.transit_save_roundtrip", save_ok)

# Priority #2: 90°/parallel road guides, service building relocate+undo, ramp/bus/ped routing, roundabout & IC prefabs, milestone popup data
func road_craft_and_ux() -> void:
	var sim := CitySimulation.new()
	sim.new_city()
	sim.state["unlock_all"] = true
	sim.state["treasury"] = 2000000
	var cx: float = TerrainField.WORLD_CENTER
	var cz: float = TerrainField.WORLD_CENTER
	# 1. 90° perpendicular & parallel guides
	var a := Vector3(cx + 420.0, 24.0, cz + 180.0)
	var b := Vector3(cx + 580.0, 24.0, cz + 180.0)
	sim.build_road(a, b, RoadNetwork.RoadType.FOUR_LANE)
	var end_pos: Vector3 = sim.roads.find_nearest_node(b, 15.0)["pos"]
	var g90 := sim.roads.snap_road_guide(end_pos, end_pos + Vector3(5.0, 0.0, 95.0))
	var gp := sim.roads.snap_road_guide(a + Vector3(0, 0, 64.0), a + Vector3(110.0, 0, 69.0))
	check("road_craft.guides_90_and_parallel",
		bool(g90["snapped"]) and str(g90["label"]) == "직각 90°" and absf((g90["pos"] as Vector3).x - end_pos.x) < 0.05 and (g90["guides"] as Array).size() >= 2
		and bool(gp["snapped"]) and str(gp["label"]).begins_with("평행 정렬"),
		"g90=%s gp=%s" % [str(g90["label"]), str(gp["label"])])
	# 2. Service building relocate (20% cost) + Ctrl+Z undo
	var undo := UndoStack.new(sim)
	var fp1 := Vector3(cx + 460.0, 24.0, cz + 152.0)
	var fp2 := Vector3(cx + 540.0, 24.0, cz + 152.0)
	var placed := sim.place_service("fire", fp1, 0.0)
	var fb: Dictionary = {}
	for bld in sim.buildings:
		if bld["type"] == "fire":
			fb = bld
			break
	var rel_ok := false
	if placed and not fb.is_empty():
		var bid := int(fb["id"])
		var orig_pos: Vector3 = fb["pos"]
		var t_before := int(sim.state["treasury"])
		var rcost := sim.relocate_cost(fb)
		var area := Rect2(orig_pos.x - 60, orig_pos.z - 60, 120, 120).merge(Rect2(fp2.x - 60, fp2.z - 60, 120, 120))
		var moved: bool = undo.single("소방서 이전", area, func(): return sim.relocate_building(bid, fp2, 0.0), true)
		var pos_moved := (fb["pos"] as Vector3).distance_to(orig_pos) > 30.0
		var paid_ok := (t_before - int(sim.state["treasury"])) == rcost
		var u_lbl := undo.undo()
		var restored := (fb["pos"] as Vector3).distance_to(orig_pos) < 0.1 and int(sim.state["treasury"]) == t_before
		rel_ok = moved and pos_moved and paid_ok and u_lbl == "소방서 이전" and restored
	check("road_craft.relocate_and_undo", rel_ok)
	# 3. Special road types: 1-lane one-way ramp, bus-only road, pedestrian street routing restrictions
	var ra := Vector3(cx + 420.0, 24.0, cz - 140.0)
	var rb := Vector3(cx + 520.0, 24.0, cz - 140.0)
	var ramp_res := sim.build_road(ra, rb, RoadNetwork.RoadType.RAMP)
	var ramp_seg: Dictionary = sim.roads.segments[int(ramp_res["created"][0])] if not ramp_res.is_empty() else {}
	var ramp_ow: bool = int(ramp_seg.get("oneway", 0)) == 1
	var ba := Vector3(cx + 420.0, 24.0, cz - 200.0)
	var bb := Vector3(cx + 540.0, 24.0, cz - 200.0)
	var bus_res := sim.build_road(ba, bb, RoadNetwork.RoadType.BUS_LANE)
	var bus_seg: Dictionary = sim.roads.segments[int(bus_res["created"][0])] if not bus_res.is_empty() else {}
	var bn0 := int(bus_seg.get("start_id", -1)); var bn1 := int(bus_seg.get("end_id", -1))
	var bus_rules: bool = not bool(sim.roads.find_route(bn0, bn1, "car")["found"]) and bool(sim.roads.find_route(bn0, bn1, "bus")["found"]) and bool(sim.roads.find_route(bn0, bn1, "service")["found"])
	var pa := Vector3(cx + 420.0, 24.0, cz - 260.0)
	var pb := Vector3(cx + 540.0, 24.0, cz - 260.0)
	var ped_res := sim.build_road(pa, pb, RoadNetwork.RoadType.PEDESTRIAN)
	var ped_seg: Dictionary = sim.roads.segments[int(ped_res["created"][0])] if not ped_res.is_empty() else {}
	var pn0 := int(ped_seg.get("start_id", -1)); var pn1 := int(ped_seg.get("end_id", -1))
	var ped_rules: bool = not bool(sim.roads.find_route(pn0, pn1, "car")["found"]) and not bool(sim.roads.find_route(pn0, pn1, "bus")["found"]) and bool(sim.roads.find_route(pn0, pn1, "service")["found"])
	check("road_craft.special_roads_routing", ramp_ow and bus_rules and ped_rules, "ramp=%s bus=%s ped=%s" % [ramp_ow, bus_rules, ped_rules])
	# 4. Roundabout & Diamond IC prefabs + vehicle routing through IC ramp
	var rb_ok := sim.place_road_prefab("roundabout_s", Vector3(cx + 660.0, 24.0, cz + 60.0), 0.0)
	var ic_c := Vector3(cx + 660.0, 24.0, cz - 160.0)
	var ic_ok := sim.place_road_prefab("diamond_ic", ic_c, 0.0)
	var ic_w := sim.roads.find_nearest_node(ic_c + Vector3(-116.0, 0.0, 0.0), 10.0)
	var ic_s := sim.roads.find_nearest_node(ic_c + Vector3(0.0, 0.0, 86.0), 10.0)
	var ic_route := sim.roads.find_route(int(ic_w.get("id", -1)), int(ic_s.get("id", -1)), "car")
	check("road_craft.prefabs_roundabout_ic", rb_ok and ic_ok and bool(ic_route["found"]),
		"rb=%s ic=%s ic_route=%s" % [rb_ok, ic_ok, ic_route["found"]])
	# 5. Milestone unlock summary
	var mu1 := sim.milestone_unlocks(CitySimulation.BUS_MS)
	var mu2 := sim.milestone_unlocks(2)
	var mu_ok: bool = (mu1["extras"] as Array).has("시내버스 노선") and str(mu2["name"]) == "면 소재지" and (mu2["roads"] as Array).has("버스전용도로") and int(mu2["now_tiles"]) >= int(mu2["prev_tiles"])
	check("road_craft.milestone_unlocks", mu_ok, "ms1_extras=%d ms2_roads=%d" % [(mu1["extras"] as Array).size(), (mu2["roads"] as Array).size()])

# Real-city example map: terrain landmarks, city build, a day of simulation, save/load across maps
func uiwang_map() -> void:
	var sim := CitySimulation.new()
	SaveSystem.save(sim, "ci_default", {})
	TerrainField.set_map("uiwang")
	TerrainField.ensure_grid()
	var g := RealCities.geo()
	var lake := UiwangMap.to_world(g["lakes"][0][0], g["lakes"][0][1])
	var peak := UiwangMap.to_world(g["peaks"][0][0], g["peaks"][0][1])
	var hall := UiwangMap.to_world(0, 0)
	check("uiwang.terrain", TerrainField.is_water(lake.x, lake.y) and TerrainField.sample_height(peak.x, peak.y) > 350.0 and not TerrainField.is_water(hall.x, hall.y))
	UiwangMap.build(sim)
	var pop := int(sim.state["population"])
	check("uiwang.build", pop > 120000 and pop < 220000 and sim.buildings.size() > 3000 and UiwangMap._log.size() <= 3,
		"pop=%d buildings=%d skipped=%d" % [pop, sim.buildings.size(), UiwangMap._log.size()])
	run_days(sim, 1)
	check("uiwang.stable", int(sim.state["population"]) > int(pop * 0.85) and int(sim.state["util_nogrid"]) == 0, "pop=%d" % int(sim.state["population"]))
	check("uiwang.districts", sim.districts.list.size() == 6 and not sim.districts.find_by_name("부곡동").is_empty())
	# no lines left over from sites that were tried and given up; old saves lose theirs when they are loaded
	var loose := 0
	for l in sim.util.lines:
		if l["kind"] == "power" and sim.util.line_power_status(sim, int(l["id"]))["status"] != "live":
			loose += 1
	var laid := sim.util.lines.size()
	var plant: Dictionary = sim.facilities()[0]
	var street: Vector3 = sim.roads.nearest_on_segments(plant["pos"], 600.0)["pos"]
	sim.util.add_line("power", plant["pos"], street)
	sim.util.add_line("power", Vector3(peak.x, 0.0, peak.y), street)      # (starts on a bare mountain top)
	sim.util.sweep(sim)
	check("uiwang.utility_lines", loose == 0 and laid < 60 and sim.util.lines.size() == laid + 1, "%d lines, %d dead, %d after the sweep" % [laid, loose, sim.util.lines.size()])
	var err := SaveSystem.save(sim, "ci_uiwang", {})
	TerrainField.set_map("default")
	var s2 := CitySimulation.new()
	check("uiwang.save_needs_map", SaveSystem.load_into(s2, "ci_uiwang", {}) == "MAP:uiwang" and err == "")
	check("uiwang.default_save_loads", SaveSystem.load_into(s2, "ci_default", {}) in ["", "OK_TERRAIN"])
	SaveSystem.delete("ci_uiwang")
	SaveSystem.delete("ci_default")

# v1.32: the city's calculations spread over several frames must give the same city as doing them at once
func sliced_ticks() -> void:
	var a := demo()
	var c := demo()
	for sim in [a, c]:
		sim.rng.seed = 77
		sim.run_tick(0.0)
	c.slice_ticks = true
	c.slice_max_usec = 1500
	c._live = true
	var frames := 0
	for i in range(12):
		a.run_tick(CitySimulation.TICK)
		c._tick_acc = CitySimulation.TICK
		c._pump_tick(0.0333, 1.0)
		frames += 1
		while c._pending:
			c._pump_tick(0.0333, 1.0)
			frames += 1
	var diff: Array = []
	for k in a.state.keys():
		if str(a.state[k]) != str(c.state[k]):
			diff.append(k)
	var bd := 0
	for i in range(mini(a.buildings.size(), c.buildings.size())):
		if a.buildings[i]["level"] != c.buildings[i]["level"] or a.buildings[i]["status"] != c.buildings[i]["status"]:
			bd += 1
	check("slices.same_city", diff.is_empty() and bd == 0 and a.buildings.size() == c.buildings.size() and frames > 24, "frames=%d diff=%s bld=%d" % [frames, str(diff), bd])

	# a road drawn while a tick is under way: that tick is dropped, its time kept, and the new road is in the next one
	c._tick_acc = CitySimulation.TICK
	c._pump_tick(0.0333, 1.0)
	var was := c._pending
	var ver: int = c.util.version
	var p := Vector3(TerrainField.WORLD_CENTER + 700.0, 0.0, TerrainField.WORLD_CENTER - 700.0)
	c.roads.build_road(p, p + Vector3(120.0, 0.0, 0.0), RoadNetwork.RoadType.TWO_LANE)
	c._pump_tick(0.0333, 1.0)
	var restarted: bool = c._tick_refresh and c._tick_acc >= CitySimulation.TICK - 0.01
	var guard := 0
	while c._pending and guard < 5000:
		c._pump_tick(0.0333, 1.0)
		guard += 1
	check("slices.edit_restarts", was and restarted and not c._pending and c.util.version > ver and c.resume_tick.get_connections().is_empty(), "was=%s restart=%s ver=%d>%d" % [str(was), str(restarted), c.util.version, ver])

# v1.32: a city of thousands of buildings may not freeze the picture, neither in play nor after an edit
func big_city_frames() -> void:
	TerrainField.set_map("newyork")
	TerrainField.ensure_grid()
	var sim := CitySimulation.new()
	RealCities.build(sim)
	var t0 := Time.get_ticks_usec()
	sim._maps_dirty = true
	sim.run_tick(0.0)
	var whole := (Time.get_ticks_usec() - t0) / 1000.0
	sim.slice_ticks = true
	var tick0 := sim._tick_count
	var ms: Array = []
	# (a slow computer spreads a tick over more frames, so it gets more of them to show that ticks do finish)
	for i in range(2000):
		if i >= 500 and sim._tick_count - tick0 >= 4:
			break
		if i == 300:
			sim._instant_tick()     # what every building or zoning action ends with
		var t := Time.get_ticks_usec()
		sim.step_frame(0.0333, 1.0)
		if i > 0:                   # (the first frame fills the caches behind the loading screen)
			ms.append((Time.get_ticks_usec() - t) / 1000.0)
	ms.sort()
	var p99: float = ms[int(ms.size() * 0.99)]
	check("frames.no_long_stops", p99 < 60.0 and p99 < whole * 0.5 and sim._tick_count - tick0 >= 4, "p99=%.1f ms max=%.1f ms, a whole tick at once=%.0f ms, ticks=%d in %d frames" % [p99, ms[-1], whole, sim._tick_count - tick0, ms.size()])

	# Distant tiles on phones: every building has its stand-in, near and far never show together
	var r := CityRenderer.new()
	r._ready()
	r.B.mobile_simple = true
	r.B.no_labels = true
	r.batched_roads = true
	r.road_detail = 0
	r.forest_scale = 0.0
	r.shadow_proxies = false
	r.rebuild_world(sim)
	var f := r.far
	var inst := 0
	var draws := 0
	for k in f.tiles.keys():
		var mmi: MultiMeshInstance3D = f.tiles[k]["boxes"]
		if mmi != null and mmi.multimesh != null:
			inst += mmi.multimesh.instance_count
			draws += 1
	check("far.stand_ins", f.on and f.parts.size() == sim.buildings.size() and inst >= int(sim.buildings.size() * 0.9) and f.road_parts.size() > 20, "buildings=%d boxes=%d tiles=%d road areas=%d" % [f.parts.size(), inst, draws, f.road_parts.size()])
	r._lamps_wait = 0.0
	r._collect_lamps(1.0)
	check("far.street_lamps", r._lamp_pos.size() > 50 and r._lamp_dir.size() == r._lamp_pos.size() and is_equal_approx(r._lamp_dir[0].length(), 1.0), "%d lamps, %d directions" % [r._lamp_pos.size(), r._lamp_dir.size()])
	var c := Vector3(TerrainField.WORLD_CENTER, 60.0, TerrainField.WORLD_CENTER)
	f._process_tiles(c)
	var near_n := 0
	var far_n := 0
	var mixed := 0
	for k in f.tiles.keys():
		var t: Dictionary = f.tiles[k]
		if t["far"]: far_n += 1
		else: near_n += 1
		if t["near"] != null and t["boxes"] != null and t["near"].visible == t["boxes"].visible:
			mixed += 1
	f._process_tiles(c + Vector3(0.0, 5000.0, 0.0))
	var all_far := true
	for k in f.tiles.keys():
		all_far = all_far and f.tiles[k]["far"]
	check("far.switches_by_distance", near_n > 0 and far_n > 0 and mixed == 0 and all_far, "near=%d far=%d mixed=%d" % [near_n, far_n, mixed])
	# a merged block is rebuilt in slices: the old mesh stays until the new one is ready
	var ck: Vector2i = r._schunks.keys()[0]
	for k in r._schunks.keys():
		if r._schunks[k]["members"].size() > r._schunks[ck]["members"].size():
			ck = k
	var bid: int = r._schunks[ck]["members"].keys()[0]
	var old: Node = r._schunks[ck]["node"]
	r.build_budget_usec = 1
	r.remove_building(bid)
	r.flush_build_queue(false)
	var kept: bool = r._schunks[ck]["node"] == old and r.pending_builds() > 0
	var steps := 1
	while r.pending_builds() > 0 and steps < 2000:
		r.flush_build_queue(false)
		steps += 1
	f.update(0.0, c, true)
	check("far.sliced_rebuild", kept and steps > 10 and r._schunks[ck]["node"] != old and not f.parts.has(bid), "steps=%d" % steps)
	# road areas out of reach are made as flat stand-ins only, and in full once the camera comes near
	var ak: Vector2i = Vector2i.ZERO
	var best := 0.0
	for k in f.road_parts.keys():
		var dd: float = FarView.distance_to(f.road_parts[k]["tile"], c)
		if dd > best and r._area_is_lite(k):
			best = dd
			ak = k
	var tk: Vector2i = f.road_parts[ak]["tile"]
	r._roads_sim = sim
	r._rebuild_areas(sim, {ak: true})
	var lite: bool = f.tiles[tk]["lite"].has(ak) and not r._road_chunks.has(ak) and f.road_parts.has(ak)
	var there := Vector3((float(tk.x) + 0.5) * FarView.TILE, 60.0, (float(tk.y) + 0.5) * FarView.TILE)
	f._process_tiles(there)
	var wanted: bool = ak in f.lite_areas_near()
	r._rebuild_areas(sim, {ak: true})
	check("far.roads_filled_in_when_near", best > 1000.0 and lite and wanted and r._road_chunks.has(ak) and not f.tiles[tk]["lite"].has(ak) and f.road_parts.has(ak), "dist=%.0f lite=%s wanted=%s" % [best, str(lite), str(wanted)])
	# the queue stays sorted for a camera up to 300 m away: an area just out of range may not block those behind it
	r.road_stream_cap = 3000.0
	r.stream_focus = there
	r._area_queue.clear()
	var inside: Array = []
	var ks: Array = f.road_parts.keys()
	ks.sort_custom(func(x, y): return r._area_dist(x, there) > r._area_dist(y, there))
	for k in ks:   # (farthest first: the worst order)
		var ad: float = r._area_dist(k, there)
		if ad < r._stream_radius() + 250.0 and ad > r._stream_radius() - 250.0:
			r._area_queue[k] = true
			if ad <= r._stream_radius():
				inside.append(k)
	r._queue_focus = there
	var first_out: bool = r._area_dist(r._area_queue.keys()[0], there) > r._stream_radius()
	r.flush_all_road_areas()
	check("far.edge_areas_not_skipped", first_out and inside.size() > 0 and not r.roads_rebuild_pending(), "inside=%d left=%d" % [inside.size(), r._area_queue.size()])
	# the memory guard gives back what is out of reach and then comes to rest (bridges in range stay)
	f._process_tiles(there)
	r.road_stream_cap = 1500.0
	r._area_queue.clear()
	var chunks0: int = r._road_chunks.size()
	var flushes := 0
	while flushes < 3000:
		var n0: int = r._road_chunks.size()
		r._flush_road_areas()
		flushes += 1
		if r._road_chunks.size() == n0 and not r.roads_rebuild_pending():
			break
	var rest_n: int = r._road_chunks.size()
	for i in range(30):
		r._flush_road_areas()
	check("far.memory_guard_settles", flushes < 3000 and rest_n < chunks0 and r._road_chunks.size() == rest_n and not r.roads_rebuild_pending(), "chunks %d > %d in %d frames" % [chunks0, rest_n, flushes])
	r.road_stream_cap = 0.0
	# an area of tunnels only leaves no stand-in; it must not be asked for again and again
	f.mark_lite(Vector2i(-7, -7), tk)
	var asked: bool = Vector2i(-7, -7) in f.lite_areas_near()
	r._rebuild_areas(sim, {Vector2i(-7, -7): true})
	check("far.tunnel_area_settles", asked and not (Vector2i(-7, -7) in f.lite_areas_near()))
	r.free()
	TerrainField.set_map("default")
	TerrainField.ensure_grid()

# phone screens: six top buttons, the rest by name, windows clear of the tool dock
func phone_layout() -> void:
	var sim := demo()
	SkylinesHUD.force_compact = true
	var h := SkylinesHUD.new()
	h.setup(sim)
	SkylinesHUD.force_compact = false
	var top: int = h._top_left.get_child_count() + h._top_right.get_child_count()
	var named := 0
	for b in h._more_grid.get_children():
		if (b as Control).find_children("*", "Label", true, false).size() == 1 and not (b as Button).tooltip_text.is_empty():
			named += 1
	check("phone.top_row", h.compact and top == 6 and named == h._more_grid.get_child_count() and named >= 10 and h._more_grid.is_ancestor_of(h._tut_targets["stats"]), "top=%d more=%d" % [top, named])
	h._toggle_panel(h._more_panel)
	var shown: bool = h._more_panel.visible
	(h._tut_targets["stats"] as Button).pressed.emit()
	check("phone.more_opens_panels", shown and not h._more_panel.visible and h._stats_panel.visible)
	var bad: Array = []
	for vp in [Vector2(934.0, 430.0), Vector2(764.0, 430.0), Vector2(1280.0, 720.0)]:
		h._fit_responsive_panels(vp)
		for p in [h._econ_panel, h._stats_panel, h._policy_panel, h._transit_panel, h._ms_popup, h._backup_modal, h._insp]:
			if vp.y * 0.5 + p.offset_bottom > vp.y - h._dock_h() + 0.5 or vp.y * 0.5 + p.offset_top < 0.0:
				bad.append("%s@%d" % [p.name, int(vp.x)])
	h.refresh_telemetry(sim)
	var small: Array = []
	for n in h._dock.find_children("*", "Button", true, false):
		var mn: Vector2 = (n as Button).custom_minimum_size
		if minf(mn.x, mn.y) < 38.0:
			small.append(mn)
	check("phone.windows_clear_of_dock", bad.is_empty() and small.is_empty() and h._strip.is_ancestor_of(h._lbl_money), "overlap=%s small=%s" % [str(bad), str(small)])
	h.free()
	var d := SkylinesHUD.new()
	d.setup(sim)
	check("phone.desktop_row_unchanged", not d.compact and d._top_left.get_child_count() == 13 and d._top_right.get_child_count() == 3)
	d.free()

# Development plan: points for grades, steps in order, every effect really read by the simulation, saves
func growth_plan() -> void:
	var sim := CitySimulation.new()
	sim.new_city()
	var early := CityGrowth.adopt(sim, "move1")
	sim.state["milestone"] = 2
	CityGrowth.sync_milestones(sim)
	var pts := CityGrowth.points(sim)
	CityGrowth.sync_milestones(sim)
	var skip := CityGrowth.adopt(sim, "move2")
	var cap0 := sim.perk("road_cap")
	var got := CityGrowth.adopt(sim, "move1")
	var twice := CityGrowth.adopt(sim, "move1")
	check("growth.points_and_order", early != "" and pts == 2 * CityGrowth.MILESTONE_PTS and skip != "" and got == "" and twice != "" and CityGrowth.points(sim) == pts - 1
		and is_equal_approx(sim.perk("road_cap") - cap0, 0.08), "pts=%d cap=%.2f" % [pts, sim.perk("road_cap")])
	var s2 := CitySimulation.new()
	s2.load_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))
	check("growth.saved", CityGrowth.has(s2, "move1") and CityGrowth.points(s2) == pts - 1 and is_equal_approx(s2.perk("road_cap"), sim.perk("road_cap")))
	# the tree itself: five full branches, and no effect that nothing reads
	var src := ""
	for f in ["city_simulation", "city_council", "city_growth", "city_awards", "city_renderer", "main_city"]:
		src += FileAccess.get_file_as_string("res://scripts/%s.gd" % f)
	var bad: Array = []
	for br in CityGrowth.BRANCHES:
		for i in range(5):
			if not CityGrowth.NODES.has(CityGrowth.node_at(br["id"], i)):
				bad.append("%s%d" % [br["id"], i + 1])
	var keys := {}
	for n in CityGrowth.NODES.values():
		keys.merge(n[5])
	for l in GameModes.LEVELS.values():
		keys.merge(l["fx"])
	for t in GameModes.TWISTS.values():
		keys.merge(t["fx"])
	for g in GrandProjects.DATA.values():
		keys.merge(g["fx"])
	for k in keys.keys():
		if src.find("perk(\"%s\")" % k) < 0 and src.find("perks.get(\"%s\"" % k) < 0:
			bad.append(k)
	check("growth.every_effect_used", bad.is_empty(), str(bad) if not bad.is_empty() else "%d effects" % keys.size())
	# a finished tree changes the demo city for the better
	var a := demo()
	var b := demo()
	CityGrowth.grant(b, 80, "ci")
	for n in CityGrowth.NODES.keys():
		CityGrowth.adopt(b, n)
	run_days(a, 2)
	run_days(b, 2)
	check("growth.full_plan_pays", (CityGrowth.data(b)["have"] as Array).size() == 25 and int(b.state["daily_net"]) > int(a.state["daily_net"]) and float(b.state["happiness"]) > float(a.state["happiness"])
		and float(b.state["traffic_flow"]) >= float(a.state["traffic_flow"]), "net %d>%d happy %.3f>%.3f" % [a.state["daily_net"], b.state["daily_net"], a.state["happiness"], b.state["happiness"]])

# National projects: one of each, three stages that wait for money, their gift to the city, the space centre
func national_projects() -> void:
	var sim := demo()
	run_days(sim, 1)
	sim.state["unlock_all"] = true
	sim.state["treasury"] = 900000
	var site := ShotPresets.free_site(sim, "gp_wheel")
	var placed: bool = not site.is_empty() and sim.place_service("gp_wheel", site["pos"], site["yaw"])
	var b := GrandProjects.site(sim, "gp_wheel")
	var second := GrandProjects.why_not(sim, "gp_tower")
	var same := GrandProjects.why_not(sim, "gp_wheel")
	var ok0: bool = placed and b.has("gp") and b["status"] == "building"
	var plan := GrandProjects.days_left(b)
	sim.state["treasury"] = 100
	GrandProjects.tick(sim, b, GrandProjects.stage_len(b))
	var waits: bool = bool(b["gp"]["wait"])
	var t0 := GrandProjects.progress(b)
	GrandProjects.tick(sim, b, 50.0)
	var held: bool = is_equal_approx(GrandProjects.progress(b), t0)
	sim.state["treasury"] = 900000
	GrandProjects.set_rush(sim, b, true)
	var cost := GrandProjects.stage_cost(b)
	GrandProjects.tick(sim, b, 1.0)
	var paid := 900000 - int(sim.state["treasury"])
	check("projects.stages", ok0 and second != "" and same != "" and waits and held and paid == cost and cost == int(round(float(GrandProjects.DATA["gp_wheel"]["stage"]) * GrandProjects.RUSH_COST)) and plan > 4.0,
		"plan=%.1fd paid=%d" % [plan, paid])
	var s2 := CitySimulation.new()
	s2.load_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))
	var b2 := GrandProjects.site(s2, "gp_wheel")
	check("projects.saved", b2.has("gp") and int(b2["gp"]["s"]) == 1 and bool(b2["gp"]["rush"]) and is_equal_approx(GrandProjects.progress(b2), GrandProjects.progress(b)))
	var done := [0]
	sim.grand_finished.connect(func(_b): done[0] += 1)
	var pts := CityGrowth.points(sim)
	for i in range(4):
		if b.has("gp"):
			GrandProjects.tick(sim, b, GrandProjects.stage_len(b))
	var fx: Dictionary = GrandProjects.DATA["gp_wheel"]["fx"]
	var k: String = fx.keys()[0]
	check("projects.finish", done[0] == 1 and b["status"] == "active" and not b.has("gp") and CityGrowth.points(sim) == pts + GrandProjects.POINTS and is_equal_approx(sim.perk(k), float(fx[k]))
		and GrandProjects.finished(sim) == 1 and GrandProjects.why_not(sim, "gp_tower") == "", "%s=%.2f" % [k, sim.perk(k)])
	# rockets keep flying
	var spot := ShotPresets.free_site(sim, "gp_space")
	sim.place_service("gp_space", spot["pos"], spot["yaw"])
	var sp := GrandProjects.site(sim, "gp_space")
	for i in range(6):
		if sp.has("gp"):
			GrandProjects.tick(sim, sp, GrandProjects.stage_len(sp))
	var up := [0]
	sim.rocket_launched.connect(func(_b): up[0] += 1)
	for i in range(14):
		sim.state["day"] = int(sim.state["day"]) + 1
		GrandProjects.on_day(sim)
	check("projects.launches", sp["status"] == "active" and up[0] >= 2 and int(sim.state["launches"]) == up[0], "%d launches" % up[0])
	# every model builds at every stage, on phones too
	var B := BuildingBuilder.new()
	var broken: Array = []
	for t in GrandProjects.TYPES:
		for lite in [false, true]:
			for p in [0.1, 0.6, 1.0]:
				var rec := {"id": 1, "type": t, "pos": Vector3.ZERO, "yaw": 0.0, "w": CitySimulation.BUILDING_SPECS[t]["w"], "d": CitySimulation.BUILDING_SPECS[t]["d"], "h": 40.0, "level": 1, "status": "active", "style": 0}
				if p < 1.0:
					rec["gp"] = {"s": int(p * 3.0), "t": fmod(p * 3.0, 1.0) * float(GrandProjects.DATA[t]["days"]) * CitySimulation.DAY_SECONDS, "rush": false, "wait": false, "k": 0}
					rec["status"] = "building"
				B.mobile_simple = lite
				var n: Node3D = B.build_building(rec)
				if n == null or n.find_children("*", "MeshInstance3D", true, false).is_empty():
					broken.append("%s%s@%.1f" % [t, "/lite" if lite else "", p])
				if n != null:
					n.free()
	check("projects.models", broken.is_empty(), str(broken))

# v2.1: the money of a late city. Sights draw visitors but the shops are what earns on them, so every further one brings
# less; plans, projects and extensions cost money every day; and what the budget window lists adds up to the total
func late_money() -> void:
	var sim := demo()
	run_days(sim, 1)
	var c := TerrainField.WORLD_CENTER
	var inc: Array = [sim._tourism_income(5000)]
	for i in range(12):
		var b := sim._make_building(GrandProjects.TYPES[i % 7], Vector3(c + i * 300.0, 20.0, c - 3000.0), 0.0, 1)
		b["status"] = "active"
		sim._register(b)
		inc.append(sim._tourism_income(5000))
	var room := CitySimulation.TOUR_ROOM + CitySimulation.TOUR_PER_JOB * 5000.0
	var falling := true
	for i in range(8, 13):        # (the second round: the same sights again)
		falling = falling and inc[i] - inc[i - 1] < inc[i - 7] - inc[i - 8]
	var shops := sim._tourism_income(20000)
	check("money.sights_share_the_visitors", inc[1] > inc[0] and falling and inc[12] <= int(room * (1.0 + sim.perk("tourism"))) + 1 and shops > int(inc[12] * 1.3), "%s, with more shops %d" % [str(inc), shops])
	var a := demo()
	CityGrowth.grant(a, 80, "ci")
	for n in CityGrowth.NODES.keys():
		CityGrowth.adopt(a, n)
	a.run_tick(0.0)
	var pop := float(a.state["population"])
	var by_hand := 0.0
	for n in CityGrowth.NODES.keys():
		by_hand += CityGrowth.RUN_COST[int(CityGrowth.NODES[n][1])] * pop / 1000.0
	var sum := 0
	for k in a.state.keys():
		if str(k).begins_with("upkeep_"):
			sum += int(a.state[k])
	check("money.plans_cost_money", int(a.state["upkeep_growth"]) == int(round(by_hand)) and by_hand > pop * 0.1 and sum == int(a.state["daily_upkeep"]), "₩%d a day for %d people, %d = %d" % [a.state["upkeep_growth"], int(pop), sum, a.state["daily_upkeep"]])

# v2.1: pledges and the vote for mayor
func elections() -> void:
	var sim := demo()
	run_days(sim, 1)
	var d := CityPolitics.data(sim)
	var offer: Array = d["offer"]
	var icons := icon_names()
	var kinds := {}
	var good := offer.size() == 6
	for p in offer:
		kinds[p["m"]] = true
		good = good and not CityPolitics.reached(sim, p) and CityPolitics.text(p).find("%") != 0 and icons.has(str(CityPolitics.KINDS[p["m"]][0])) and CityPolitics.progress(sim, p) < 0.5
	check("politics.offer", good and kinds.size() == 6 and CityPolitics.choosing(sim), ", ".join(offer.map(func(p): return CityPolitics.text(p))))
	var early := CityPolitics.confirm(sim)
	for i in range(3):
		CityPolitics.toggle(sim, i)
	var fourth := CityPolitics.toggle(sim, 3)
	var said := CityPolitics.confirm(sim)
	var kept: Array = []
	sim.pledge_kept.connect(func(p): kept.append(p["m"]))
	var pts := CityGrowth.points(sim)
	var p1: Dictionary = d["pledges"][1]
	p1["target"] = CityPolitics.metric(sim, p1["m"])
	CityPolitics.check(sim)
	CityPolitics.check(sim)
	check("politics.pledges", early != "" and not fourth and said == "" and (d["pledges"] as Array).size() == 3 and kept.size() == 1 and CityGrowth.points(sim) == pts + CityPolitics.LV_POINTS[int(p1["lv"])] and not CityPolitics.choosing(sim),
		"kept %s, +%d" % [str(kept), CityGrowth.points(sim) - pts])
	var again := CitySimulation.new()
	again.load_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))
	var d2 := CityPolitics.data(again)
	var old := sim.to_dict()
	(old["state"] as Dictionary).erase("politics")     # a city from before v2.1
	var older := CitySimulation.new()
	older.load_dict(JSON.parse_string(JSON.stringify(old)))
	run_days(older, 1)
	check("politics.saved", (d2["pledges"] as Array).size() == 3 and bool(d2["pledges"][1]["kept"]) and int(d2["vote"]) == int(d["vote"]) and CityPolitics.choosing(older) and int(CityPolitics.data(older)["vote"]) > int(older.state["day"]))
	# the campaign, a won and a lost vote
	var out := {}
	for win in [true, false]:
		var c := CitySimulation.new()
		c.load_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))
		var cd := CityPolitics.data(c)
		var called := [""]
		c.campaign_started.connect(func(k): called[0] = k)
		c.state["day"] = int(cd["vote"]) - CityPolitics.CAMPAIGN_DAYS
		CityPolitics.on_day(c)
		var open: bool = CityPolitics.choosing(c) and called[0] == "vote" and int(CityAdvisor.tips(c, 1)[0]["sev"]) > 0
		var before := CityPolitics.forecast(c)
		CityPolitics.toggle(c, 5)
		var promise := CityPolitics.forecast(c) > before
		CityPolitics.confirm(c)
		c.state["happiness"] = 0.85 if win else 0.15
		if not win:
			c.state["treasury"] = -5000
		var pt := CityGrowth.points(c)
		c.state["day"] = int(cd["vote"])
		CityPolitics.on_day(c)
		out[win] = open and promise and int(cd["streak"]) == int(win) and int(cd["won"]) == int(win) and int(cd["lost"]) == int(not win) and bool(cd["joint"]) != win and is_equal_approx(c.perk("admin"), 0.0 if win else CityPolitics.JOINT_ADMIN) \
			and CityGrowth.points(c) - pt == (CityPolitics.WIN_POINTS if win else 0) and (cd["pledges"] as Array).size() == (1 if win else 2) and int(cd["vote"]) - int(c.state["day"]) == CitySimulation.DAYS_PER_YEAR
		if not win:
			CityPolitics.set_on(c, false)
			out["off"] = is_equal_approx(c.perk("admin"), 0.0) and not CityPolitics.choosing(c)
	check("politics.vote", out[true] and out[false] and out["off"], str(out))
	# every term in a row makes the next vote harder, up to a point; a lost one ends the row
	var row: Array = []
	for n in range(8):
		d["streak"] = n
		row.append(CityPolitics.rival_power(sim))
	var parts := 0.0
	for e in CityPolitics.rival_reasons(sim):
		parts += float(e[1])
	d["streak"] = 0
	check("politics.terms_wear", row[1] > row[0] + 4.0 and row[4] > row[3] + 4.0 and is_equal_approx(row[7], row[6]) and row[7] <= 80.0 and absf(parts - row[7]) < 0.01, str(row.map(func(v): return roundi(v))))
	# goals of their own: no vote
	var sc := CitySimulation.new()
	sc.start_scenario("newtown")
	sc.state["population"] = 5000
	CityPolitics.on_day(sc)
	check("politics.not_in_scenarios", not CityPolitics.active(sc) and int(CityPolitics.data(sc)["vote"]) == 0)

# v2.1: finished national projects can be extended twice
func extensions() -> void:
	var sim := demo()
	sim.state["treasury"] = 5000000
	sim.state["unlock_all"] = true
	CityGrowth.data(sim)["pts"] = 30
	var spot := ShotPresets.free_site(sim, "gp_wheel")
	var b := sim._place_building_at("gp_wheel", spot["pos"], spot["yaw"], 1, false)
	b["status"] = "active"
	b["build_t"] = 1.0
	b.erase("gp")
	CityGrowth.refresh(sim)
	sim._instant_tick()
	var happy := sim.perk("happy")
	var up := int(sim.state["upkeep_services"])
	var draw := GrandProjects.tourism_of(b)
	var money := int(sim.state["treasury"])
	var err := GrandProjects.extend(sim, b)
	var paid := money - int(sim.state["treasury"])
	var twice := GrandProjects.extend(sim, b)
	var other := GrandProjects.why_not(sim, "gp_dome")
	GrandProjects.ext_tick(sim, b, GrandProjects.ext_len("gp_wheel", 0) * 0.5)
	var s2 := CitySimulation.new()
	s2.load_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))
	var b2 := GrandProjects.site(s2, "gp_wheel")
	check("extend.begins_and_saves", err == "" and twice != "" and other != "" and paid == GrandProjects.ext_cost("gp_wheel", 0) and CityGrowth.points(sim) == 30 - GrandProjects.EXT_POINTS[0]
		and b2.has("gpx") and absf(GrandProjects.ext_progress(b2) - 0.5) < 0.01 and b["status"] == "active", "₩%d, half done %.2f" % [paid, GrandProjects.ext_progress(b2)])
	GrandProjects.ext_tick(sim, b, GrandProjects.ext_len("gp_wheel", 0))
	sim._instant_tick()
	var one: bool = GrandProjects.level(b) == 1 and not b.has("gpx") and is_equal_approx(sim.perk("happy"), happy * (1.0 + GrandProjects.EXT_FX)) and is_equal_approx(GrandProjects.tourism_of(b), draw * (1.0 + GrandProjects.EXT_TOUR)) and int(sim.state["upkeep_services"]) > up
	GrandProjects.extend(sim, b)
	GrandProjects.ext_tick(sim, b, GrandProjects.ext_len("gp_wheel", 1) + 1.0)
	check("extend.pays_and_ends", one and GrandProjects.level(b) == 2 and GrandProjects.ext_why_not(sim, b) != "" and GrandProjects.why_not(sim, "gp_dome") == "" and GrandProjects.launch_fee({"gpl": 2}) > GrandProjects.launch_fee({}),
		"upkeep %d>%d" % [up, sim.state["upkeep_services"]])
	# every extension shows
	var B := BuildingBuilder.new()
	var same: Array = []
	for t in GrandProjects.TYPES:
		for lite in [false, true]:
			B.mobile_simple = lite
			var last := -1
			for lv in range(3):
				var rec := {"id": 1, "type": t, "pos": Vector3.ZERO, "yaw": 0.0, "w": CitySimulation.BUILDING_SPECS[t]["w"], "d": CitySimulation.BUILDING_SPECS[t]["d"], "h": 40.0, "level": 1, "status": "active", "style": 0, "gpl": lv}
				var n: Node3D = B.build_building(rec)
				var corners := vertices_of(n)
				n.free()
				if corners == last:
					same.append("%s%s+%d" % [t, "/lite" if lite else "", lv])
				last = corners
				if lv < 2:
					rec["gpx"] = {"t": GrandProjects.ext_len(t, lv) * 0.5, "k": 0}
					B.build_building(rec).free()
	check("extend.every_step_shows", same.is_empty(), str(same))

func vertices_of(n: Node) -> int:
	var out := 0
	for m in n.find_children("*", "MeshInstance3D", true, false) + n.find_children("*", "MultiMeshInstance3D", true, false):
		var mesh: Mesh = m.mesh if m is MeshInstance3D else (m.multimesh.mesh if m.multimesh != null else null)
		var times: int = 1 if m is MeshInstance3D else (m.multimesh.instance_count if m.multimesh != null else 0)
		if mesh != null:
			for s in range(mesh.get_surface_count()):
				out += (mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() * times
	return out

# v2.1: which factories make which homes ill, and what filters change
func clean_air() -> void:
	var sim := demo()
	run_days(sim, 1)
	sim.state["treasury"] = 200000
	# a street of homes right beside the factories
	var inds := sim.buildings.filter(func(b): return b["type"] == "ind")
	var sick := CleanAir.homes(sim)
	var plan := CleanAir.plan(sim, sick)
	var poor := int(sim.state["treasury"])
	sim.state["treasury"] = 10
	var no_money := CleanAir.fit(sim, plan["fit"])
	sim.state["treasury"] = poor
	var capped := CleanAir.plan(sim, sick, int(plan["cost"]) / 2)
	var err := CleanAir.fit(sim, plan["fit"])
	run_days(sim, 0.5)
	var ids := {}
	for b in sick:
		ids[b["id"]] = true
	var still := CleanAir.homes(sim).filter(func(b): return ids.has(b["id"])).size()
	check("air.filters_help", sick.size() >= 4 and err == "" and no_money != "" and (plan["fit"] as Array).size() > 0 and (plan["fit"] as Array).size() < inds.size() and int(plan["solved"]) > 0
		and still <= sick.size() - int(plan["solved"]) + 1 and int(capped["cost"]) <= int(plan["cost"]) / 2 and poor - int(plan["cost"]) - int(sim.state["treasury"]) < 100000,
		"%d homes, %d of %d factories for ₩%d, %d promised, %d left" % [sick.size(), (plan["fit"] as Array).size(), inds.size(), plan["cost"], plan["solved"], still])
	var s2 := CitySimulation.new()
	s2.load_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))
	var B := BuildingBuilder.new()
	var f := sim.get_building(int(plan["fit"][0]))
	var with_n: Node3D = B.build_building(f)
	var g := f.duplicate()
	g.erase("filt")
	var without: Node3D = B.build_building(g)
	check("air.filters_saved_and_seen", bool(s2.get_building(int(f["id"])).get("filt", false)) and vertices_of(with_n) > vertices_of(without) and is_equal_approx(sim._poll_mult(f) / CleanAir.FILTER, sim._poll_mult(g)))
	with_n.free()
	without.free()

# v2.1: warnings on the map: neighbours with the same trouble share a badge, a click names cause and cure
func map_alerts() -> void:
	var sim := demo()
	run_days(sim, 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var list: Array = []
	for i in range(300):
		var mid: Vector3 = [Vector3(8000, 20, 8000), Vector3(9200, 20, 8100), Vector3(8300, 20, 9400)][i % 3]
		list.append([["pollution", "goods"][int(i % 5 == 0)], mid + Vector3(rng.randf_range(-90, 90), 0, rng.randf_range(-90, 90)), i])
	var sizes: Array = []
	var whole := true
	for cell in [0.0, 56.0, 224.0, 896.0]:
		var gs := CityAlerts.group(list, cell)
		var seen := {}
		for g in gs:
			whole = whole and int(g["n"]) == (g["ids"] as Array).size()
			for id in g["ids"]:
				whole = whole and not seen.has(id) and list[id][0] == g["kind"]
				seen[id] = true
			whole = whole and list.any(func(e): return e[1] == g["pos"])
		whole = whole and seen.size() == 300
		sizes.append(gs.size())
	check("alerts.neighbours_share_a_badge", whole and sizes[0] == 300 and sizes[1] < 150 and sizes[2] <= 14 and sizes[3] <= 6, str(sizes))
	var h := SkylinesHUD.new()
	h.setup(sim)
	root.add_child(h)
	# every kind of trouble has a cause and something to do about it, and the tools it names exist
	var bad: Array = []
	var homes := sim.buildings.filter(func(b): return b["zoned"] and b["status"] == "active").slice(0, 6)
	for kind in CityAlerts.KINDS:
		var was := homes.map(func(b): return [b["status"], b["has_power"], b["has_water"], b["problems"]])
		for b in homes:
			b["problems"] = [kind] if kind in ["goods", "pollution", "garbage"] else []
			b["status"] = {"fire": "burning", "flood": "flooded", "abandoned": "abandoned"}.get(kind, "active")
			b["has_power"] = kind != "power"
			b["has_water"] = kind != "water"
		var e := CityAlerts.explain(sim, kind, homes.map(func(b): return b["id"]))
		if int(e["n"]) != 6 or (e["lines"] as Array).is_empty() or (e["acts"] as Array).is_empty():
			bad.append(kind)
		for a in e["acts"]:
			if a.has("go") and (a["go"] as Dictionary).has("tool"):
				var t: Array = a["go"]["tool"]
				if not has_tool(h, t):
					bad.append("%s: %s" % [kind, str(t)])
		for i in range(homes.size()):
			homes[i]["status"] = was[i][0]
			homes[i]["has_power"] = was[i][1]
			homes[i]["has_water"] = was[i][2]
			homes[i]["problems"] = was[i][3]
	# a part of the city with a grid of its own is short although the city as a whole has plenty: other words, another cure
	for e in [["power", "has_power", "송전선"], ["water", "has_water", "상수도관"]]:
		var b: Dictionary = homes[0]
		var keep := [b[e[1]], b.get("util_why", ""), sim.state[e[0] + "_prod"]]
		b[e[1]] = false
		b["util_why"] = ""
		var said: Array = []
		for k in [0.5, 2.0]:
			sim.state[e[0] + "_prod"] = float(sim.state[e[0] + "_use"]) * float(k)
			var x := CityAlerts.explain(sim, e[0], [b["id"]])
			said.append([(x["lines"][0] as String).contains("가운데"), (x["acts"][0]["text"] as String).begins_with(e[2]), x["acts"].filter(func(a): return a.get("main", false)).size()])
		if said != [[true, false, 1], [false, true, 1]]:
			bad.append("%s: %s" % [e[0], str(said)])
		b[e[1]] = keep[0]
		b["util_why"] = keep[1]
		sim.state[e[0] + "_prod"] = keep[2]
	check("alerts.cause_and_cure", bad.is_empty(), str(bad))
	# on the screen: badges do not cover each other, a tap opens the card, its button does the work and the badge goes
	h.council.start_screen.visible = false
	var cam := SkylinesCamera.new()
	root.add_child(cam)
	cam.make_current()
	cam.target = Vector3(TerrainField.WORLD_CENTER, 24.0, TerrainField.WORLD_CENTER)
	cam.distance = 1500.0
	cam.pitch_deg = 55.0
	cam.snap_immediately()
	var r := CityRenderer.new()
	root.add_child(r)
	var al := AlertLayer.new()
	al.setup(h, sim, cam, r)
	al.set_anchors_preset(Control.PRESET_TOP_LEFT)
	al.size = h._root.get_viewport_rect().size
	sim.state["treasury"] = 300000
	al.look(0)
	al.place(true)
	var close_by := false
	for i in range(al._shown.size()):
		for j in range(i):
			close_by = close_by or (al._shown[i]["at"] as Vector2).distance_to(al._shown[j]["at"]) < al.radius * 1.7
	var spoken := 0
	for s in al._shown:
		spoken += (s["ids"] as Array).size()
		for m in s["more"]:
			spoken += (m as Array).size()
	var smoke := al._shown.filter(func(s): return s["kind"] == "pollution")
	var opened: bool = not smoke.is_empty() and al.tap((smoke[0] if not smoke.is_empty() else {"at": Vector2.ZERO})["at"]) and al.card.visible
	var missed := al.tap(Vector2(-500, -500))
	var acts := al.card.find_children("*", "Button", true, false).filter(func(b): return (b as Button).text.find("저감장치") >= 0)
	var before := inds_with_filter(sim)
	if not acts.is_empty():
		(acts[0] as Button).pressed.emit()
	big_blackout(al, cam)
	check("alerts.badge_card_button", al._shown.size() >= 1 and al._shown.size() < maxi(2, al._list.size()) and spoken <= al._list.size() and not close_by and opened and not missed and not acts.is_empty() and inds_with_filter(sim) > before and not al.card.visible,
		"%d badges for %d houses, filters %d>%d" % [al._shown.size(), al._list.size(), before, inds_with_filter(sim)])
	# a banner stands in the middle of the screen, whatever the length of the one before it
	var off := 0.0
	var wide: Array = []
	for s in ["짧은 배너", "앞의 것보다 훨씬 긴 배너 · 득표율 56.2%로 당선되었습니다", "다시 짧게"]:
		h.goals._ban.visible = false
		h.goals._ban_queue.clear()
		h.goals.banner("vote", GoalsUI.GOLD, "", s, "")
		var ban := h.goals._ban.get_global_rect()
		off = maxf(off, absf(ban.get_center().x - h._root.get_global_rect().get_center().x))
		wide.append(roundi(ban.size.x) if h.goals._ban.visible else 0)
	check("front.banner_in_the_middle", off < 1.0 and wide[0] > 0 and wide[1] > wide[0] + 50 and wide[2] < wide[1] - 50, "%.1f px off, widths %s" % [off, wide])
	# ... and makes room for the card of a warning; what follows waits until that is closed
	var was_up := h.goals._ban.visible
	al._list.append(["garbage", homes[0]["pos"], int(homes[0]["id"])])
	homes[0]["problems"] = ["garbage"]
	al.open("garbage", [int(homes[0]["id"])], homes[0]["pos"])
	h.goals.banner("vote", GoalsUI.GOLD, "", "기다리는 배너", "")
	var waits: bool = al.card.visible and not h.goals._ban.visible and h.goals._ban_queue.size() == 1
	al.close()
	h.goals._next_banner()
	check("front.banner_waits_for_card", was_up and waits and h.goals._ban.visible and h.goals._ban_title.text == "기다리는 배너", "before %s, waits %s, after %s" % [was_up, waits, h.goals._ban.visible])
	for n in [h, cam, r]:
		n.free()

func inds_with_filter(sim: CitySimulation) -> int:
	return sim.buildings.filter(func(b): return bool(b.get("filt", false))).size()

# Half a metropolis in the dark: grouped on another thread, nothing that is in the picture is passed over, and no more
# badges than one can read. Afterwards the layer has its own list back.
func big_blackout(al: AlertLayer, cam: SkylinesCamera) -> void:
	var keep := al._list
	var was := [cam.target, cam.distance]
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var list: Array = []
	for i in range(6000):
		list.append(["power", Vector3(rng.randf_range(1000, 15000), 40.0, rng.randf_range(1000, 15000)), i])
	al._list = list
	var whole := true
	var most := 0
	var early := 0
	for d in [170.0, 900.0, 2600.0, 9000.0]:
		cam.distance = d
		cam.snap_immediately()
		al._regroup = true
		al.place(true)
		early += int(al._work >= 0)
		for i in range(60):                 # until it has settled
			OS.delay_msec(5)
			al.place()
			if al._work < 0 and not al._regroup:
				break
		whole = whole and al._work < 0 and not al._regroup
		var n := 0
		for g in al._groups:
			n += int(g["n"])
		whole = whole and (n == 6000 or al._level + al._coarser == 0)
		var sight := {}
		for i in al._in_sight():
			sight[i] = true
		for i in range(al._groups.size()):
			var p: Vector3 = al._groups[i]["pos"]
			if not cam.is_position_behind(p) and Rect2(Vector2.ZERO, al.size).has_point(cam.unproject_position(p)) and not sight.has(i):
				whole = false
		most = maxi(most, al._shown.size())
		al.place(true)                      # standing still: no new work
		whole = whole and al._work < 0 and not al._regroup
	al._list = keep
	al._coarser = 0
	cam.target = was[0]
	cam.distance = was[1]
	cam.snap_immediately()
	al._regroup = true
	al.place(true)
	check("alerts.big_blackout", whole and early == 4 and most <= AlertLayer.CROWD and most > 3, "at most %d badges, %d times on another thread" % [most, early])

# [category, item, tab] as the tool dock knows them
func has_tool(h: SkylinesHUD, t: Array) -> bool:
	h._active_cat = ""
	h.select_tool_item(t[0])
	return h._item_buttons.has(t[1])

# v2.1: phones show the real models round the place looked at; the same houses are folded away in the merged blocks
func near_models() -> void:
	var sim := demo()
	run_days(sim, 0.2)
	var r := CityRenderer.new()
	r._ready()
	r.B.mobile_simple = true
	r.B.no_labels = true
	r.near_models = true
	r.batched_roads = true
	r.road_detail = 0
	r.forest_scale = 0.0
	r.shadow_proxies = false
	r.rebuild_world(sim)
	var n := r.near
	# the spans of the houses cover every merged mesh exactly once
	var whole: bool = n.on and r._schunks.size() > 0
	for k in r._schunks:
		var ch: Dictionary = r._schunks[k]
		var got: Array = (ch["verts"] as Array).map(func(_v): return [])
		for bid in ch["spans"]:
			var sp: PackedInt32Array = ch["spans"][bid]
			for i in range(0, sp.size(), 3):
				(got[sp[i]] as Array).append([sp[i + 1], sp[i + 2]])
		for s in range(got.size()):
			(got[s] as Array).sort_custom(func(a, b): return a[0] < b[0])
			var next := 0
			for e in got[s]:
				whole = whole and int(e[0]) == next
				next += int(e[1])
			whole = whole and next == (ch["verts"][s] as PackedVector3Array).size()
	check("near.every_corner_has_its_house", whole, "%d merged areas" % r._schunks.size())
	var at := PerfCheck._middle(sim)
	n.radius = 165.0
	n.from_dist = 380.0
	settle(n, at)
	var inside := sim.buildings.filter(func(b): return r._schunk_of.has(b["id"]) and NearView.gap(NearView.cell_at(b["pos"]), at) <= n.radius)
	var shown := inside.filter(func(b): return n.cells.has(NearView.cell_at(b["pos"])) and n.cells[NearView.cell_at(b["pos"])]["ids"].has(b["id"])).size()
	var gone: Dictionary = inside[0]
	var k0 := NearView.cell_at(gone["pos"])
	r.remove_building(gone["id"])
	var stale: bool = n.cells[k0]["stale"]
	r._flush_schunks(true)
	settle(n, at)
	var out: bool = n.cells.has(k0) and not n.cells[k0]["ids"].has(gone["id"]) and not n.cells[k0]["stale"]
	var cells := n.cells.size()
	n.update(at + Vector3(900, 0, 0), 200.0, 0)
	var left := n.cells.size()
	n.update(at, 2500.0)
	check("near.models_come_and_go", inside.size() >= 20 and shown == inside.size() and stale and out and cells > 2 and left < cells and n.cells.is_empty() and not n.pending(), "%d of %d houses, %d cells" % [shown, inside.size(), cells])
	# a block is as tall as the model it stands for
	var off := {}
	var seen := {}
	for b in sim.buildings:
		var kind := "%s/%d" % [b["type"], int(b["style"]) % 12]
		if not b["zoned"] or not BuildingBuilder.SIMPLE_TYPES.has(b["type"]) or int(seen.get(kind, 0)) >= 2 or b["status"] != "active":
			continue
		seen[kind] = int(seen.get(kind, 0)) + 1
		var tops: Array = []
		for simple in [true, false]:
			r.B.mobile_simple = simple
			r.B.simple = simple
			var m := r.B.build_building(b)
			tops.append(top_of(m))
			m.free()
		if absf(tops[0] - tops[1]) > maxf(4.0, tops[1] * 0.25):
			off["%s #%d" % [kind, b["id"]]] = "%.0f/%.0f" % tops
	check("near.blocks_as_tall_as_models", off.size() <= seen.size() / 12 and seen.size() > 12, "%d kinds, off: %s" % [seen.size(), str(off)])
	r.free()

func settle(n: NearView, at: Vector3) -> void:
	for i in range(400):
		if n.update(at, 200.0, 50000):
			return

func top_of(n: Node3D) -> float:
	var y := 0.0
	for m in n.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null:
			continue
		var t := Transform3D()
		var p: Node = m
		while p != n and p is Node3D:
			t = (p as Node3D).transform * t
			p = p.get_parent()
		y = maxf(y, (t * m.mesh.get_aabb()).end.y)
	return y

# v2.1: the picture of a phone follows what it can do: sharper while there is room, coarser when frames come late, and
# it settles. The phones here are made of numbers: milliseconds of the graphics chip (fixed, and at the full resolution)
# and of the processor for each quality level, and how much slower it gets when it is hot.
func auto_picture() -> void:
	var phones := [
		# name, starts at, chip fixed, chip per full picture, processor, hot, may end at, frames per second at the end
		["strong", 2, [2.0, 2.5, 3.5, 5.0], [3.0, 4.0, 6.0, 9.0], [4.0, 5.0, 6.0, 7.0], 1.0, [2, 2], 57.0],
		["strong, gets hot", 2, [2.0, 2.5, 3.5, 5.0], [6.0, 8.0, 12.0, 18.0], [4.0, 5.0, 6.0, 7.0], 2.0, [2, 2], 48.0],
		["guessed too low", 0, [2.0, 2.5, 3.5, 5.0], [5.0, 7.0, 11.0, 18.0], [4.0, 5.0, 6.0, 7.0], 1.0, [0, 0], 28.5],
		["middle", 1, [6.0, 9.0, 13.0, 20.0], [12.0, 18.0, 30.0, 50.0], [8.0, 10.0, 14.0, 20.0], 1.0, [1, 1], 42.0],
		["weak", 0, [8.0, 14.0, 24.0, 40.0], [60.0, 80.0, 120.0, 200.0], [18.0, 24.0, 40.0, 60.0], 1.0, [0, 0], 26.0],
		["weak, guessed too high", 1, [12.0, 26.0, 40.0, 60.0], [60.0, 90.0, 120.0, 200.0], [18.0, 24.0, 40.0, 60.0], 1.0, [0, 0], 26.0],
		["slow processor", 0, [4.0, 6.0, 8.0, 12.0], [8.0, 12.0, 20.0, 30.0], [46.0, 60.0, 80.0, 90.0], 1.0, [0, 0], 19.0],
		# held at 30 (or 40) frames per second by a battery saver until so many seconds have passed: the picture stays as it is
		["strong, battery saver", 2, [2.0, 2.5, 3.5, 5.0], [3.0, 4.0, 6.0, 9.0], [4.0, 5.0, 6.0, 7.0], 1.0, [2, 2], 29.0, 9999.0, 30.0],
		["middle, battery saver", 1, [4.0, 6.0, 8.0, 12.0], [8.0, 12.0, 20.0, 30.0], [8.0, 10.0, 14.0, 20.0], 1.0, [1, 1], 29.0, 9999.0, 30.0],
		["strong, saver goes off", 2, [2.0, 2.5, 3.5, 5.0], [3.0, 4.0, 6.0, 9.0], [4.0, 5.0, 6.0, 7.0], 1.0, [2, 2], 57.0, 300.0, 40.0],
	]
	var bad: Array = []
	var told: Array = []
	for d in phones:
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var t := AutoTune.new()
		t.on = true
		t.begin(d[1])
		var now := 0.0
		var late_steps := 0
		while now < 1200.0:
			var hot: float = d[5] if now > 360.0 else 1.0
			var ms := maxf((d[2][t.level] + d[3][t.level] * t.scale * t.scale) * hot, d[4][t.level] * (1.0 + (hot - 1.0) * 0.4)) * rng.randf_range(0.93, 1.07)
			var saver: bool = d.size() > 8 and now < float(d[8])
			ms = maxf(ms, 1000.0 / AutoTune.CAP[t.level]) + (rng.randf_range(20.0, 90.0) if rng.randf() < 0.01 else 0.0)
			if saver:
				ms = maxf(ms, 1000.0 / float(d[9]) * rng.randf_range(0.96, 1.04))
				if now > 60.0 and t.scale < AutoTune.START[t.level] - 0.01:
					bad.append("%s: %d%%" % [d[0], roundi(t.scale * 100.0)])
					break
			now += ms / 1000.0
			if not t.frame(ms / 1000.0).is_empty() and now > 600.0:
				late_steps += 1
		if t.level < d[6][0] or t.level > d[6][1] or t.fps < float(d[7]) or t.scale < AutoTune.LO[t.level] - 0.01 or t.scale > AutoTune.HI[t.level] + 0.01 or late_steps > 6:
			bad.append(d[0])
		told.append("%s: %d/%d%% %dfps" % [d[0], t.level, roundi(t.scale * 100.0), roundi(t.fps)])
		if d[0] == "guessed too low" and t.want != 1:
			bad.append("no better level next time")
	check("picture.settles", bad.is_empty(), "%s %s" % [str(bad), "; ".join(told)])
	var wrong: Array = []
	for g in [["Adreno (TM) 740", 2], ["Adreno (TM) 610", 0], ["Adreno (TM) 642L", 1], ["Adreno (TM) 650", 1], ["Adreno (TM) 830", 2], ["Adreno (TM) 810", 1], ["Adreno (TM) 702", 0], ["Mali-G710", 2], ["Mali-G71", 0],
			["Mali-G78", 1], ["Mali-G57", 0], ["Mali-G610", 1], ["Mali-G715-Immortalis MC11", 2], ["Samsung Xclipse 940", 2], ["Samsung Xclipse 530", 1], ["PowerVR Rogue GE8320", 0], ["Something new", 1]]:
		if AutoTune.tier(g[0]) != g[1]:
			wrong.append(g[0])
	check("picture.first_guess", wrong.is_empty() and AutoTune.tier("Adreno (TM) 740", 4000000000) == 1 and AutoTune.tier("Mali-G78", 2800000000) == 0, str(wrong))
	var frames := PackedFloat32Array()
	frames.resize(200)
	frames.fill(0.01)
	frames[50] = 0.1
	frames[90] = 0.2
	var m := PerfCheck.measure(frames)
	check("picture.measured", absf(m[0] - 200.0 / 2.28) < 0.1 and absf(m[1] - 2.0 / 0.3) < 0.1 and PerfCheck.measure(PackedFloat32Array())[0] == 0.0, "%.1f %.1f" % m)

# The palace takes 150 x 190 m: the ground is graded to the street in front, undo gives the slope back, no road runs through
func wide_sites() -> void:
	var sim := demo()
	sim.state["unlock_all"] = true
	sim.state["treasury"] = 9000000
	var spec: Dictionary = CitySimulation.BUILDING_SPECS["gp_palace"]
	var w: float = spec["w"]
	var d: float = spec["d"]
	# the most sloping site beside a street that can still be built on
	var site := {}
	var fall := 0.0
	for i in range(900):
		var r := 90.0 * sqrt(float(i))
		var ev := sim.evaluate_placement("gp_palace", Vector3(TerrainField.WORLD_CENTER + cos(float(i) * 2.4) * r, 0.0, TerrainField.WORLD_CENTER + sin(float(i) * 2.4) * r), 0.0)
		if not ev["valid"] or not ev["snapped"]:
			continue
		var ys := CitySimulation._rect_points(ev["pos"], ev["yaw"], w, d, 7).map(func(p): return TerrainField.sample_height(p.x, p.z))
		if ys.max() - ys.min() > fall:
			fall = ys.max() - ys.min()
			site = ev
	var pos: Vector3 = site.get("pos", Vector3.ZERO)
	var yaw: float = site.get("yaw", 0.0)
	var inside := CitySimulation._rect_points(pos, yaw, w, d, 9)
	var around := CitySimulation._rect_points(pos, yaw, w + 60.0, d + 60.0, 13)
	var heights := func(at: Array) -> Array: return at.map(func(p): return TerrainField.sample_height(p.x, p.z))
	var before: Array = heights.call(around)
	var apart := func(a: Array, b: Array) -> float:
		var m := 0.0
		for i in range(a.size()):
			m = maxf(m, absf(a[i] - b[i]))
		return m
	var undo := UndoStack.new(sim)
	var c := Vector2(pos.x, pos.z)
	var built: bool = undo.single("왕궁 복원 건설", Rect2(c, Vector2.ZERO).grow(230.0), func(): return sim.place_service("gp_palace", pos, yaw), true)
	var b := GrandProjects.site(sim, "gp_palace")
	var level: Array = heights.call(inside)
	var after: Array = heights.call(around)
	var above := 0
	for y in level:
		if y > pos.y + 0.25:      # (ground above the paving; below it the foundation shows)
			above += 1
	var front := pos + Vector3(sin(yaw), 0.0, cos(yaw)) * d * 0.5
	var street := sim.roads.nearest_on_segments(front, 40.0)
	var step: float = absf(street["pos"].y - pos.y) if not street.is_empty() else 99.0
	check("sites.graded", built and fall > 2.0 and above == 0 and absf(b["pos"].y - pos.y) < 0.1 and step < maxf(1.5, fall - 12.0) and apart.call(before, after) > 1.0,
		"fall=%.1fm, %d points above the pad, %.1fm from the street, ground moved by up to %.1fm" % [fall, above, step, apart.call(before, after)])
	undo.undo()
	var back: float = apart.call(before, heights.call(around))
	var gone := GrandProjects.site(sim, "gp_palace").is_empty()
	undo.redo()
	var again: float = apart.call(after, heights.call(around))
	check("sites.undo_ground", gone and back < 0.01 and again < 0.01 and not GrandProjects.site(sim, "gp_palace").is_empty(), "%.3f %.3f" % [back, again])
	undo.undo()
	var free := not sim.roads.crosses_site(pos, yaw, w, d, float(spec["base_h"]))
	var side := Vector3(cos(yaw), 0.0, -sin(yaw))
	var road := sim.build_road(pos - side * (w * 0.5 + 40.0), pos + side * (w * 0.5 + 40.0), RoadNetwork.RoadType.TWO_LANE)
	check("sites.no_road_through", free and not road.is_empty() and sim.roads.crosses_site(pos, yaw, w, d, float(spec["base_h"])))
	TerrainField.reset_edits()

# Achievements, the seasonal report card and the national ranking
func awards_and_rank() -> void:
	check("text.particles", Josa.on("은하항시", "을/를") == "은하항시를" and Josa.on("왕궁", "이/가") == "왕궁이" and Josa.on("서울", "으로/로") == "서울로"
		and Josa.on("도심", "으로/로") == "도심으로" and Josa.on("6", "이/가") == "6이" and Josa.on("2", "이/가") == "2가" and Josa.on("GPT-4", "과/와") == "GPT-4와" and Josa.on("버스(광역)", "은/는") == "버스(광역)은")
	var dead: Array = []
	var sim := demo()
	run_days(sim, 1)
	for id in CityAwards.LIST.keys():
		var a: Array = CityAwards.LIST[id]
		if str(a[0]) == "" or str(a[1]) == "" or absf(float(a[3])) <= 0.0:
			dead.append(id)
		CityAwards.progress(sim, id)
	var d := CityAwards.data(sim)
	check("awards.list", dead.is_empty() and CityAwards.LIST.size() >= 30 and int(d["t0"]) > 0, "%d awards" % CityAwards.LIST.size())
	# an example city hands nothing to the player on its first day
	var free := CityGrowth.points(sim)
	run_days(sim, 1)
	check("awards.nothing_for_free", free <= 14 and CityGrowth.points(sim) - free <= 4, "%d then %d points, %d inherited" % [free, CityGrowth.points(sim), (d["have"] as Array).size()])
	var before: int = (d["have"] as Array).size()
	var won: Array = []
	sim.award_won.connect(func(id, _f): won.append(id))
	var pts := CityGrowth.points(sim)
	CityAwards.count(sim, "photos", 50)
	CityAwards.count(sim, "issues", 50)
	CityAwards.check(sim)
	CityAwards.check(sim)
	check("awards.earned_once", won.size() >= 1 and (d["have"] as Array).size() == before + won.size() and CityGrowth.points(sim) == pts + won.size(), str(won))
	# twelve days later the report card is there
	var reps := [0]
	sim.report_ready.connect(func(_r): reps[0] += 1)
	for i in range(CityAwards.REPORT_DAYS + 1):
		sim.state["day"] = int(sim.state["day"]) + 1
		CityAwards.on_day(sim)
	var sc: Array = CityAwards.scores(sim)
	var span := true
	for v in sc:
		span = span and float(v) >= 0.0 and float(v) <= 100.0
	var list := CityAwards.ranking(sim)
	check("awards.report_and_rank", reps[0] == 1 and sc.size() == CityAwards.FIELDS.size() and span and list.size() == 12 and int(d["rank"]) >= 1 and int(d["rank"]) <= 12 and CityAwards.grade(100.0) == "S" and CityAwards.grade(0.0) == "D",
		"avg %.0f rank %d" % [CityAwards.average(sc), d["rank"]])
	var tips := CityAdvisor.tips(sim, 5)
	var poor := CitySimulation.new()
	poor.new_city()
	var first := CityAdvisor.tips(poor, 3)
	var good := not first.is_empty()
	var icons := icon_names()
	for t in tips + first:
		good = good and str(t["title"]) != "" and str(t["line"]) != "" and t["go"] is Dictionary and icons.has(str(t["icon"]))
	check("advisor.tips", good, "%d for the demo, first step: %s" % [tips.size(), first[0]["title"] if not first.is_empty() else "-"])

# Difficulty, creative cities and the challenge of the day
func modes_and_daily() -> void:
	var money := {}
	for lv in GameModes.LEVELS.keys():
		var c := CitySimulation.new()
		c.new_city()
		GameModes.pending = {"level": lv, "name": "시험시"}
		GameModes.apply_pending(c)
		money[lv] = int(c.state["treasury"])
		if lv == "creative":
			c.state["treasury"] = -500000
			run_days(c, 2)
			check("modes.creative", int(c.state["treasury"]) > 1000000 and c.is_building_unlocked("gp_space") and not bool(c.state["dismissed"]) and (CityAwards.data(c)["have"] as Array).is_empty()
				and str(c.state["city_name"]) == "시험시" and GameModes.pending.is_empty())
	check("modes.start_money", money["easy"] > money["normal"] and money["normal"] > money["hard"], str(money))
	var a := demo()
	var h := demo()
	GameModes.start(h, "hard")
	run_days(a, 1)
	run_days(h, 1)
	check("modes.hard_costs_more", int(h.state["daily_net"]) < int(a.state["daily_net"]), "%d < %d" % [h.state["daily_net"], a.state["daily_net"]])
	# the same for everybody, different every day
	var d1 := GameModes.daily("2027-03-02")
	var kinds := {}
	var sane := JSON.stringify(d1) == JSON.stringify(GameModes.daily("2027-03-02"))
	for i in range(1, 29):
		var d := GameModes.daily("2027-02-%02d" % i)
		kinds["%s%s" % [d["base"], str(d["twists"])]] = true
		sane = sane and (d["twists"] as Array).size() == 2 and d["twists"][0] != d["twists"][1] and (d["goals"] as Array).size() == 3 and int(d["days"]) >= 28
	check("daily.same_for_all", sane and kinds.size() >= 20, "%d kinds in 28 days" % kinds.size())
	var s := CitySimulation.new()
	s.start_scenario("daily")
	var on: bool = str(s.state["scenario"]) == "daily" and not (s.state["daily"] as Dictionary).is_empty() and s.perks.size() > 0
	s.state["sc_result"] = "win"
	s.state["day"] = int(s.state["sc_start"]) + 5
	var again := CitySimulation.new()
	again.load_dict(JSON.parse_string(JSON.stringify(s.to_dict())))
	check("daily.runs_and_saves", on and GameModes.stars(s) == 3 and GameModes.stars(again) == 3 and str(again.scenario_now()["name"]) == str(s.scenario_now()["name"]), str(s.state["daily"].get("name", "")))
	var path := "user://ci_daily.cfg"
	DirAccess.remove_absolute(path)
	var f1 := GameModes.store_daily("2027-01-01", 2, 30, path)
	var worse := GameModes.store_daily("2027-01-01", 1, 20, path)
	GameModes.store_daily("2027-01-02", 3, 25, path)
	check("daily.records", f1 and not worse and int(GameModes.daily_best("2027-01-01", path)["stars"]) == 2 and GameModes.streak("2027-01-03", path) == 2 and GameModes.streak("2027-01-05", path) == 0)
	DirAccess.remove_absolute(path)

# Title screen, goals window, search, icons, film looks
func front_end() -> void:
	var sim := demo()
	var h := SkylinesHUD.new()
	h.setup(sim)
	h.model_builder = BuildingBuilder.new()
	h.goals.bind(sim)
	CityPolitics.on_day(sim)
	var pages := 0
	for t in range(5):
		h.goals.open(t)
		h.goals.refresh(sim)
		if h.goals.is_open() and h.goals.tab == t and (h.goals._pages[t] as Control).visible and h.goals._pages[t].find_children("*", "Button", true, false).size() + h.goals._pages[t].find_children("*", "Label", true, false).size() > 5:
			pages += 1
	h.goals.toggle(4)
	check("front.goals_window", pages == 5 and h.goals._pages.size() == 5 and not h._has_blocking_panel_open(), "%d pages" % pages)
	var st := h.council.start
	st.show_title()
	var hidden: bool = not h._root.visible
	for p in ["new", "daily", "scenario"]:
		st.show_page(p)
	var asked := [{}]
	st.found_requested.connect(func(o): asked[0] = o)
	st.show_page("new")
	st._level = "hard"
	st._map = "coastal"
	st._found()
	check("front.title_screen", hidden and h._root.visible and not st.title and str(asked[0].get("level", "")) == "hard" and str(asked[0].get("map", "")) == "coastal" and str(asked[0].get("name", "")) != "", str(asked[0]))
	# the news behind the line at the top: all of them, and a click goes to the place
	for i in range(4):
		sim.push_news("소식 %d" % i, Vector3(8000.0 + i, 20.0, 8100.0), -1, ["info", "warn", "milestone", "chirp"][i])
	h.feed.refresh(sim)
	h.feed.toggle()
	var went := [Vector3.ZERO]
	h.event_clicked.connect(func(p, _b): went[0] = p)
	var rows := h.feed._rows.get_child_count()
	(h.feed._rows.get_child(1) as Button).pressed.emit()
	h.clear_toasts()
	h._on_notify("소식 3", "warn")        # on the open list already
	h._on_notify("저장했습니다", "milestone")
	var popped := h._toast_box.get_child_count()
	check("front.news_list", h.feed.list.visible and rows == sim.news.size() and h.feed._line.text == "소식 3" and is_equal_approx((went[0] as Vector3).x, 8002.0) and popped == 1, "%d rows, went to %s, %d pop-ups" % [rows, went[0], popped])
	h.feed.toggle()
	# news waits while the goals window is being read, answers to a click there stay off its tabs, and what a banner says
	# is not said a second time below it
	h.clear_toasts()
	h.goals.open(4)
	sim.push_news("창이 열린 동안 온 소식", Vector3(8000, 20, 8000), -1, "warn")
	var waits: bool = h._toast_box.get_child_count() == 0
	h.toast("공약은 3개까지 고를 수 있습니다")
	var low: bool = h._toast_box.get_child_count() == 1 and h._toast_cc.offset_top > h.goals.window.position.y + h.goals.window.size.y - 100.0
	h.goals.toggle(4)
	var said := h._toast_box.find_children("*", "Label", true, false).map(func(l): return l.text)
	var high: bool = h._toast_cc.offset_top < 110.0
	h.clear_toasts()
	h.goals._ban_queue.clear()
	sim.push_news("시장 선거: 당선", Vector3(8000, 20, 8000), -1, "milestone")
	sim.vote_held.emit({"year": 2027, "share": 61.0, "win": true, "rival": "한가람", "kept": 1, "of": 2})
	check("front.messages_keep_clear", waits and low and high and said.has("창이 열린 동안 온 소식") and h._toast_box.get_child_count() == 0 and (h.goals._ban.visible or h.goals._ban_queue.size() == 1),
		"waits %s, low %s, high %s, %s, %d left" % [waits, low, high, str(said), h._toast_box.get_child_count()])
	h.goals._ban_queue.clear()
	# every icon that is asked for by name exists
	var icons := icon_names()
	var missing := {}
	var names := RegEx.create_from_string("\"icon\": \"([a-z_]+)\"")
	for f in ["game_modes", "grand_projects", "city_growth", "goals_ui", "start_ui", "city_council", "city_awards"]:
		for m in names.search_all(FileAccess.get_file_as_string("res://scripts/%s.gd" % f)):
			if not icons.has(m.get_string(1)):
				missing[m.get_string(1)] = f
	for m in RegEx.create_from_string("_tip\\(\"[a-z_]+\".*?, \"([a-z_]+)\", [A-Z]+[ ,]").search_all(FileAccess.get_file_as_string("res://scripts/city_advisor.gd")):
		if not icons.has(m.get_string(1)):
			missing[m.get_string(1)] = "advice"
	for k in CityPolitics.KINDS:
		if not icons.has(str(CityPolitics.KINDS[k][0])):
			missing[str(CityPolitics.KINDS[k][0])] = "pledge " + str(k)
	for t in QuickTools.TOOLS:
		if not icons.has(str(t[5])):
			missing[str(t[5])] = "tool " + str(t[3])
	check("front.icons_exist", missing.is_empty(), str(missing))
	# search: by words, by first consonants, and every entry points at something that is there
	check("front.search", QuickTools.initials("소방서") == "ㅅㅂㅅ" and QuickTools.score("소방", "소방서", "불 119") > QuickTools.score("ㅅㅂ", "소방서", "불 119") and QuickTools.score("ㅅㅂ", "소방서", "불 119") > QuickTools.score("119", "소방서", "불 119")
		and QuickTools.score("119", "소방서", "불 119") > 0 and QuickTools.score("바다", "소방서", "불 119") == 0)
	h.free()
	var films := {}
	for f in PhotoMode.FILMS:
		for k in (f[2] as Dictionary).keys():
			if not PhotoMode.BASE.has(k):
				films[k] = f[0]
	var code := FileAccess.get_file_as_string("res://shaders/photo.gdshader")
	for k in PhotoMode.BASE.keys():
		if code.find("uniform") < 0 or code.find(" %s =" % k) < 0:
			films[k] = "shader"
	check("front.photo_looks", films.is_empty() and is_equal_approx(PhotoMode.mm_of(PhotoMode.fov_of(50.0)), 50.0), str(films))
	# what floats through the air each month, and fireflies only where there is grass
	sim.state["rain"] = 0.0
	sim.state["snow"] = 0.0
	var air := [SeasonAir.kind_of(sim, 4, 0.0), SeasonAir.kind_of(sim, 7, 1.0), SeasonAir.kind_of(sim, 7, 0.0), SeasonAir.kind_of(sim, 10, 1.0)]
	sim.state["rain"] = 1.0
	air.append(SeasonAir.kind_of(sim, 7, 1.0))
	sim.state["rain"] = 0.0
	var town: Vector3 = sim.buildings[0]["pos"]
	var astray := 0
	var spots := SeasonAir.grass_near(sim, town, 400.0)
	for q in spots:
		if sim.roads.distance_to_roads(town + q, 24.0) < 24.0 or TerrainField.is_water(town.x + q.x, town.z + q.z):
			astray += 1
	check("front.season_air", air == ["petal", "firefly", "", "leaf", ""] and spots.size() > 10 and astray == 0, "%s %d places" % [air, spots.size()])

func icon_names() -> Dictionary:
	var out := {}
	var src := FileAccess.get_file_as_string("res://scripts/ui_icons.gd")
	src = src.substr(src.find("static func draw_icon"))
	for m in RegEx.create_from_string("(?m)^\\t\\t((?:\"[a-z_0-9]+\"(?:, )?)+):").search_all(src):
		for k in m.get_string(1).split(","):
			out[k.strip_edges().trim_prefix("\"").trim_suffix("\"")] = true
	return out

# The icon of the Windows program and its installer: every size a picture of its own, drawn from icon.svg
func windows_icon() -> void:
	var ico: PackedByteArray = load("res://tools/make_icon.gd").make(FileAccess.get_file_as_string("res://icon.svg"))
	var sizes: Array = []
	if ico.size() > 6 and ico.decode_u16(2) == 1:
		for i in range(ico.decode_u16(4)):
			var at := 6 + 16 * i
			var from := ico.decode_u32(at + 12)
			var img := Image.new()
			if img.load_png_from_buffer(ico.slice(from, from + ico.decode_u32(at + 8))) == OK and not img.is_invisible() and img.get_width() == img.get_height() and img.get_width() % 256 == ico[at]:
				sizes.append(img.get_width())
	check("release.windows_icon", sizes == [16, 32, 48, 64, 128, 256], str(sizes))

# The camera keeps hold of the ground: what is under the pointer stays there while zooming and dragging
func camera_feel() -> void:
	TerrainField.set_map("default")
	TerrainField.ensure_grid()
	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	root.add_child(sv)
	var cam := SkylinesCamera.new()
	sv.add_child(cam)
	cam.make_current()
	cam.snap_immediately()
	var worst := 0.0
	for at in [Vector2(300, 420), Vector2(980, 520), Vector2(640, 360)]:
		for f in [0.7, 1.35]:
			cam.distance = 500.0
			cam.target = Vector3(TerrainField.WORLD_CENTER, 24.0, TerrainField.WORLD_CENTER)
			cam.snap_immediately()
			var g := cam.ground_at(at)
			cam._zoom_at(at, f)
			cam.target.y = maxf(TerrainField.WATER_LEVEL, TerrainField.sample_height(cam.target.x, cam.target.z))
			cam.snap_immediately()
			worst = maxf(worst, cam.unproject_position(g).distance_to(at))
	check("camera.zoom_to_cursor", worst < 26.0, "%.1f px off" % worst)
	cam.fly_to(Vector3(TerrainField.WORLD_CENTER + 900.0, 24.0, TerrainField.WORLD_CENTER), 300.0)
	var far0 := cam._cur_target.distance_to(cam.target)
	for i in range(200):
		cam._process(0.02)
	check("camera.flight_arrives", far0 > 500.0 and not cam.flying() and cam._cur_target.distance_to(cam.target) < 1.0 and absf(cam.current_distance() - 300.0) < 1.0)
	cam.frozen = true
	var y0 := cam.yaw_deg
	var mm := InputEventMouseMotion.new()
	mm.relative = Vector2(80, 0)
	mm.button_mask = MOUSE_BUTTON_MASK_RIGHT
	cam._unhandled_input(mm)
	check("camera.frozen_ignores_hands", is_equal_approx(cam.yaw_deg, y0))
	sv.queue_free()

func ai_tools() -> void:
	var sim := demo()
	var tools := CityAITools.new(sim, null)
	var st: Dictionary = tools.execute("get_city_status", {})
	check("ai.status", st.get("ok", false) and st.has("utility_networks") and st.has("traffic") and st.has("service_vehicles"))
	var bad: Dictionary = tools.execute("manage_district", {"action": "policy", "name": "없는동", "policy": "noise"})
	check("ai.error_path", not bad.get("ok", true))
	check("ai.definitions", CityAITools.definitions().size() >= 19, str(CityAITools.definitions().size()))

# Metropolis map: coastal terrain and the baked Manhattan snapshot (towers at real heights, subway, neighbourhoods)
func newyork_map() -> void:
	TerrainField.set_map("newyork")
	TerrainField.ensure_grid()
	var hudson := RealCities.to_world(-1900, 1500)
	var midtown := RealCities.to_world(-760, -1700)
	check("newyork.terrain", TerrainField.is_water(hudson.x, hudson.y) and not TerrainField.is_water(midtown.x, midtown.y))
	var sim := CitySimulation.new()
	RealCities.build(sim)
	var towers := 0
	var tallest := 0.0
	for b in sim.buildings:
		if b["type"] == "tower" or b["type"] == "tower_res":
			towers += 1
			tallest = maxf(tallest, float(b["h"]))
	var pop := int(sim.state["population"])
	check("newyork.city", pop > 1000000 and pop < 3000000 and towers > 3000 and tallest > 400.0,
		"pop=%d towers=%d tallest=%dm" % [pop, towers, int(tallest)])
	check("newyork.transit_districts", sim.metro_lines.size() >= 15 and sim.districts.list.size() >= 20,
		"lines=%d districts=%d" % [sim.metro_lines.size(), sim.districts.list.size()])
	TerrainField.set_map("default")

# Korean metropolis: central Seoul with the 한강, apartment complexes, offices at real heights, subway, 자치구
func seoul_map() -> void:
	TerrainField.set_map("seoul")
	TerrainField.ensure_grid()
	var han := RealCities.to_world(0, -2500)
	var namsan := RealCities.to_world(-1088, 1296)
	var gwanghwamun := RealCities.to_world(-1768, 3330)
	check("seoul.terrain", TerrainField.is_water(han.x, han.y) and TerrainField.sample_height(namsan.x, namsan.y) > 150.0
		and not TerrainField.is_water(gwanghwamun.x, gwanghwamun.y))
	var sim := CitySimulation.new()
	RealCities.build(sim)
	var complexes := 0
	var towers := 0
	for b in sim.buildings:
		if b["type"] == "apt_complex":
			complexes += 1
		elif b["type"] == "tower" or b["type"] == "tower_res":
			towers += 1
	var pop := int(sim.state["population"])
	check("seoul.city", pop > 1500000 and complexes > 500 and towers > 500, "pop=%d complexes=%d towers=%d" % [pop, complexes, towers])
	check("seoul.transit_districts", sim.metro_lines.size() >= 8 and sim.districts.list.size() >= 10,
		"lines=%d districts=%d" % [sim.metro_lines.size(), sim.districts.list.size()])
	# Mobile mega-city simulator benchmark on 4.5M Seoul: binary baseline + macro fast-forward + OD cache + Min-Heap isochrone
	var slab := SimLab.new()
	var d0 := int(sim.state["day"])
	var t_b0 := Time.get_ticks_msec()
	slab.capture_baseline(sim, "서울 기준선")
	var base_ms := Time.get_ticks_msec() - t_b0
	var t_ff0 := Time.get_ticks_msec()
	var scmp := slab.fast_forward(sim, 10, 1394)
	var ff_ms := Time.get_ticks_msec() - t_ff0
	var t_c0 := Time.get_ticks_msec()
	var od_cached := TransportAnalytics.compute_od_and_vc(sim)
	var od_ms := Time.get_ticks_msec() - t_c0
	var t_iso0 := Time.get_ticks_msec()
	var s_iso := TransportAnalytics.compute_isochrone(sim, Vector3(gwanghwamun.x, 24.0, gwanghwamun.y), "transit", 30.0)
	var iso_ms := Time.get_ticks_msec() - t_iso0
	var rerr := slab.restore_baseline(sim)
	SimLab.delete_baseline()
	check("simlab.mobile_seoul_fast_sim",
		bool(scmp.get("has_baseline", false)) and int(scmp["day_after"]) == d0 + 10
		and (rerr == "" or rerr == "OK_TERRAIN") and int(sim.state["day"]) == d0
		and od_ms < 25 and bool(s_iso.get("ok", false)) and int(s_iso["population"]) > 10000 and not od_cached.is_empty(),
		"base=%dms ff10d=%dms od_cache=%dms iso=%dms(pop=%d)" % [base_ms, ff_ms, od_ms, iso_ms, int(s_iso.get("population", 0))])
	TerrainField.set_map("default")

# Stage 4: terraforming + road/building protection, tree brush, waterfront quays, new power & park variety
func stage4_landscape_and_variety() -> void:
	TerrainField.set_map("default")
	var sim := demo()
	sim.state["unlock_all"] = true
	sim.state["treasury"] = 1000000

	# 1) Terraforming raise/lower/flatten/smooth + road protection + sparse edit roundtrip
	var open_p := CityAITools.to_world(620, 140)
	var h0 := TerrainField.sample_height(open_p.x, open_p.z)
	var ch_up := sim.terraform(open_p, 48.0, "raise", 0.0, 4.0)
	var h1 := TerrainField.sample_height(open_p.x, open_p.z)
	sim.terraform(open_p, 48.0, "flatten", h0 + 1.5, 4.0)
	var h2 := TerrainField.sample_height(open_p.x, open_p.z)
	sim.terraform(open_p, 48.0, "smooth", 0.0, 2.0)
	# Verify road protection: sculpt right on top of an existing road segment midpoint
	var prot_ok := true
	if not sim.roads.segments.is_empty():
		var sg: Dictionary = sim.roads.segments[sim.roads.segments.keys()[0]]
		var rmid := sim.roads.sample_pos(sg, 0.5)
		var rh0 := TerrainField.sample_height(rmid.x, rmid.z)
		sim.terraform(rmid, 24.0, "raise", 0.0, 6.0)
		var rh1 := TerrainField.sample_height(rmid.x, rmid.z)
		prot_ok = absf(rh1 - rh0) < 0.05
	var edits := TerrainField.export_edits()
	TerrainField.reset_edits()
	var h_reset := TerrainField.sample_height(open_p.x, open_p.z)
	TerrainField.apply_edits(edits)
	var h_reapplied := TerrainField.sample_height(open_p.x, open_p.z)
	check("stage4.terraform_and_protect",
		ch_up > 0 and h1 > h0 + 1.0 and absf(h2 - (h0 + 1.5)) < 1.5 and prot_ok and edits.size() > 0 and absf(h_reset - h0) < 0.05 and h_reapplied > h0 + 0.2,
		"h0=%.1f h1=%.1f h2=%.1f edits=%d prot=%s" % [h0, h1, h2, edits.size(), str(prot_ok)])

	# 2) Tree planting/erasing + Waterfront Quay + Save/Load roundtrip + legacy save compatibility
	var t_pos := CityAITools.to_world(560, 220)
	var planted := sim.plant_trees(t_pos, 42.0, 2)
	var qa := CityAITools.to_world(500, -180)
	var qb := CityAITools.to_world(500, -80)
	var qres := sim.build_quay(qa, qb)
	var saved := sim.to_dict()
	var sim2 := CitySimulation.new()
	sim2.load_dict(saved)
	var rt_ok: bool = sim2.planted_trees.size() == sim.planted_trees.size() and sim2.quays.size() == 1 and TerrainField.export_edits().size() > 0
	var erased := sim2.erase_trees(t_pos, 50.0)
	var bq_ok := sim2.bulldoze_quay_near((qa + qb) * 0.5, 20.0)
	# Legacy save (missing trees/quays/terrain_edits keys) still loads cleanly
	saved.erase("trees"); saved.erase("quays"); saved.erase("terrain_edits")
	var sim3 := CitySimulation.new()
	sim3.load_dict(saved)
	var legacy_ok := sim3.planted_trees.is_empty() and sim3.quays.is_empty()
	check("stage4.trees_and_quays",
		planted > 0 and not qres.is_empty() and rt_ok and erased == planted and bq_ok and sim2.quays.is_empty() and legacy_ok,
		"planted=%d quays=%d erased=%d bq=%s legacy=%s" % [planted, sim.quays.size(), erased, str(bq_ok), str(legacy_ok)])

	# 3) New Power Plants (coal_plant, gas_plant) & Parks (plaza, sports_park, botanical)
	TerrainField.reset_edits()
	var sim4 := demo()
	sim4.state["unlock_all"] = true
	sim4.state["treasury"] = 2000000
	var ra := CityAITools.to_world(480, 200)
	var rb := CityAITools.to_world(800, 200)
	sim4.build_road(ra, rb, RoadNetwork.RoadType.FOUR_LANE)
	var ok_coal := sim4.place_service("coal_plant", CityAITools.to_world(530, 232), PI)
	var b_coal: Dictionary = sim4.buildings[-1] if ok_coal else {}
	var ok_gas := sim4.place_service("gas_plant", CityAITools.to_world(640, 234), PI)
	var b_gas: Dictionary = sim4.buildings[-1] if ok_gas else {}
	var ok_plaza := sim4.place_service("plaza", CityAITools.to_world(520, 172), 0.0)
	var b_plaza: Dictionary = sim4.buildings[-1] if ok_plaza else {}
	var ok_sport := sim4.place_service("sports_park", CityAITools.to_world(600, 170), 0.0)
	var b_sport: Dictionary = sim4.buildings[-1] if ok_sport else {}
	var ok_bot := sim4.place_service("botanical", CityAITools.to_world(700, 166), 0.0)
	var b_bot: Dictionary = sim4.buildings[-1] if ok_bot else {}
	sim4._recompute_maps()
	var poll_near_coal := sim4.sample_map("poll", b_coal.get("pos", Vector3.ZERO))
	var park_near_bot := sim4.sample_map("park", b_bot.get("pos", Vector3.ZERO))
	var all_placed: bool = ok_coal and ok_gas and ok_plaza and ok_sport and ok_bot
	check("stage4.power_and_parks",
		all_placed and poll_near_coal > 0.25 and park_near_bot > 0.4,
		"placed=%s coal_poll=%.2f bot_park=%.2f" % [str(all_placed), poll_near_coal, park_near_bot])

	# 4) BuildingBuilder procedural mesh instantiation for all 5 new building types (normal + mobile_simple)
	var bb := BuildingBuilder.new()
	bb.particles_enabled = false
	var mesh_ok := true
	for b in [b_coal, b_gas, b_plaza, b_sport, b_bot]:
		if b.is_empty():
			mesh_ok = false
			continue
		bb.mobile_simple = false
		var n1 := bb.build_building(b)
		if n1 == null or n1.get_child_count() == 0:
			mesh_ok = false
		n1.free()
		bb.mobile_simple = true
		var n2 := bb.build_building(b)
		if n2 == null or n2.get_child_count() == 0:
			mesh_ok = false
		n2.free()
	check("stage4.building_meshes", mesh_ok, "5 types x (normal + mobile_simple)")
	TerrainField.reset_edits()

# Sign anchoring & city-scale skyscraper balance regression checks
# Facades: every box wall knows its own size (the shader lays windows out from it), the phone shader builds exist and
# keep their parameters, and the long-range sun shadows stay on the filter that works
func surface_shading() -> void:
	var bb := BuildingBuilder.new()
	bb.particles_enabled = false
	var b := {"id": 7, "type": "res_high", "pos": Vector3.ZERO, "yaw": 0.6, "w": 24.0, "d": 18.0, "h": 60.0,
		"level": 3, "style": 0, "status": "active", "zoned": true, "name": ""}
	var n := bb.build_building(b)
	var walls := 0
	var whole := true
	var am: ArrayMesh = (n.get_meta("merged") as MeshInstance3D).mesh
	for i in range(am.get_surface_count()):
		var fm := am.surface_get_material(i) as ShaderMaterial
		if fm == null or not bb.facade_mats.has(fm):
			continue
		var arr := am.surface_get_arrays(i)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var dim: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
		for q in range(vs.size() - 2):
			# box meshes interleave opposite faces: corner q + 2 lies on the same wall
			if absf(ns[q].y) > 0.5 or dim[q].x < 0.5 or not ns[q].is_equal_approx(ns[q + 2]) or absf((vs[q + 2] - vs[q]).dot(ns[q])) > 0.01:
				continue
			walls += 1
			# metres between two corners must match the baked size
			var duv := (uv[q + 2] - uv[q]) * Vector2(dim[q].x, absf(dim[q].y))
			if absf(duv.length() - vs[q].distance_to(vs[q + 2])) > 0.05:
				whole = false
	check("gfx.facade_wall_coordinates", walls >= 4 and whole, "walls=%d" % walls)
	n.free()
	bb.mobile_simple = true
	bb.collect_out = {}
	bb.collect_xf = Transform3D(Basis(Vector3.UP, 0.6), Vector3(100, 0, 50))
	for i in range(6):
		b["id"] = 10 + i
		b["style"] = i
		bb.build_building(b).free()
	var tints := {}
	var baked := true
	for mat in bb.collect_out.keys():
		if mat is ShaderMaterial and bb.facade_mats.has(mat):
			var arr := BuildingBuilder.arrays_of(bb.collect_out[mat])
			baked = baked and arr[Mesh.ARRAY_TEX_UV2] != null and (arr[Mesh.ARRAY_TEX_UV2] as PackedVector2Array).size() == (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			for c in arr[Mesh.ARRAY_COLOR]:
				tints[Color(c.r, c.g, c.b).to_html(false)] = true
	check("gfx.mobile_chunk_variety", baked and tints.size() >= 4 and bb.collect_out.size() <= 2, "tints=%d materials=%d" % [tints.size(), bb.collect_out.size()])
	bb.collect_out = null
	bb.mobile_simple = false
	var m: ShaderMaterial = bb.mat_brick_red
	bb.set_lite_shaders(true, true)
	var lite_ok: bool = m.shader.resource_path.ends_with("skyscraper_interior_lite.gdshader") and m.get_shader_parameter("brick") == 1.0
	var road_lite: bool = (bb.mat_road_2 as ShaderMaterial).shader.resource_path.ends_with("road_pbr_lite.gdshader")
	bb.set_lite_shaders(false, false)
	check("gfx.phone_shader_swap", lite_ok and road_lite and m.shader.resource_path.ends_with("skyscraper_interior.gdshader"))
	var crown := DetailMeshes.crown("round", 1.0, 1.7)
	var cb := crown.get_aabb()
	check("gfx.leaf_card_crown", crown == DetailMeshes.crown("round", 1.0, 1.7) and cb.size.x > 1.4 and cb.size.x < 3.4 and cb.size.y > 1.2, "size=%s" % cb.size)
	var src := FileAccess.get_file_as_string("res://scripts/main_city.gd")
	var ang_ok := true
	for line in src.split("\n"):
		if line.contains("light_angular_distance =") and not line.strip_edges().ends_with("= 0.0"):
			ang_ok = false
	check("gfx.sun_shadow_filter", ang_ok and src.contains("light_angular_distance = 0.0"))

# Networks, water and ground drawn in squares of the map, and the plain colours that phones draw in one go
func map_pieces() -> void:
	var mat := BuildingBuilder.std_mat(Color(0.5, 0.5, 0.5), 0.8, 0.0)
	var counts: Array = []
	var outward := true
	for shape in [BoxTiles.BOX, BoxTiles.STRIP, BoxTiles.WIRE]:
		var from := Vector3(300.0, 20.0, 500.0)
		var to := Vector3(330.0, 28.0, 460.0)
		var far := Vector3(5000.0, 0.0, 0.0)
		var tiles := BoxTiles.new(2048.0, BoxTiles.THIN)
		tiles.beam(mat, from, to, 2.0, shape)
		tiles.beam(mat, from + far, to + far, 2.0, shape)
		var holder := Node3D.new()
		tiles.commit(holder, "T")
		var arr := ((holder.get_child(0) as MeshInstance3D).mesh as ArrayMesh).surface_get_arrays(0)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for t in range(0, ix.size(), 3):
			var a := vs[ix[t]]
			var b := vs[ix[t + 1]]
			var c := vs[ix[t + 2]]
			var n := (c - a).cross(b - a).normalized()      # (front faces run clockwise)
			if n.dot(ns[ix[t]]) < 0.99 or n.dot((a + b + c) / 3.0 - (from + to) * 0.5) <= 0.0:
				outward = false
		counts.append([holder.get_child_count(), ix.size() / 3, (holder.get_child(0) as MeshInstance3D).visibility_range_end > BoxTiles.THIN])
		holder.free()
	check("pieces.boxes", outward and counts == [[2, 12, true], [2, 6, true], [2, 6, true]], str(counts))
	# the same plain model with a draw for every colour, and painted
	var was := PlainPaint.on
	var surfaces := [0, 0]
	var triangles := [0, 0]
	var painted := true
	for k in range(2):
		PlainPaint.on = k == 1
		var bb := BuildingBuilder.new()
		bb.particles_enabled = false
		var n := bb.build_building({"id": 5, "type": "cargo_terminal", "pos": Vector3.ZERO, "yaw": 0.0, "w": 46.0, "d": 34.0, "h": 11.0,
			"level": 1, "style": 0, "status": "active", "zoned": false, "name": ""})
		var am: ArrayMesh = (n.get_meta("merged") as MeshInstance3D).mesh
		surfaces[k] = am.get_surface_count()
		for i in range(surfaces[k]):
			var arr := am.surface_get_arrays(i)
			triangles[k] += (arr[Mesh.ARRAY_INDEX].size() if arr[Mesh.ARRAY_INDEX] != null else arr[Mesh.ARRAY_VERTEX].size()) / 3
			if k == 1 and am.surface_get_material(i) == PlainPaint.material():
				painted = painted and arr[Mesh.ARRAY_COLOR] != null and arr[Mesh.ARRAY_COLOR].size() == arr[Mesh.ARRAY_VERTEX].size()
		n.free()
	var off := 0.0
	for k in range(24):
		var m := BuildingBuilder.std_mat(Color.WHITE, 1.0 - float(k) / 23.0, float(k) / 23.0)
		var a := roundi(PlainPaint.tone(m).a * 255.0)
		off = maxf(off, maxf(absf(float(a / 32) / 7.0 - m.metallic), absf(float(a % 32) / 31.0 - m.roughness)))
	var glow := BuildingBuilder.std_mat(Color.WHITE, 0.5, 0.0)
	glow.emission_enabled = true
	var glass := BuildingBuilder.std_mat(Color(1, 1, 1, 0.4), 0.1, 0.0)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var own_draw := PlainPaint.tone(glow).a < 0.0 and PlainPaint.tone(glass).a < 0.0
	PlainPaint.on = was
	check("pieces.plain_paint", painted and own_draw and off < 0.08 and surfaces[1] < surfaces[0] - 2 and triangles[0] == triangles[1],
		"%d draws -> %d, %d triangles" % [surfaces[0], surfaces[1], triangles[1]])
	# phones' water: coarser where the bed is even, but the same surface
	var area := func(meshes: Array) -> float:
		var sum := 0.0
		for me in meshes:
			var arr := (me as ArrayMesh).surface_get_arrays(0)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			for t in range(0, ix.size(), 3):
				sum += (vs[ix[t + 1]] - vs[ix[t]]).cross(vs[ix[t + 2]] - vs[ix[t]]).length() * 0.5
		return sum / 1e6
	var water := TerrainField.build_water(4)
	var shelf := TerrainField.build_water(4, 0.0, 5.0)
	var km2: float = area.call(water)
	check("pieces.water", water.size() > 4 and km2 > 1.0 and absf(km2 - float(area.call(shelf))) < 0.001, "%d pieces, %.2f km2" % [water.size(), km2])

func signs_and_city_scale() -> void:
	# 1) Verify Korean vertical signs are strictly anchored to actual podium/wall heights & Z planes (zero floating)
	var bb := BuildingBuilder.new()
	bb.particles_enabled = false
	var anchor_ok := true
	var checked_labels := 0
	for spec in [
		["com_low", 14.6, 14.6, 8.0, 9.8, 14.6 * 0.5],
		["mixed", 22.6, 22.6, 38.0, 8.0, 22.6 * 0.43 + 1.0],
		["com_high", 22.6, 22.6, 52.0, 9.0, 22.6 * 0.46 + 1.0]
	]:
		var b := {"id": 202, "type": spec[0], "pos": Vector3.ZERO, "yaw": 0.0, "w": spec[1], "d": spec[2], "h": spec[3],
			"level": 3, "style": 1, "status": "active", "zoned": true, "name": ""}
		var n := bb.build_building(b)
		var lbs := n.find_children("*", "Label3D", true, false)
		if lbs.is_empty():
			anchor_ok = false
		for c in lbs:
			var lb: Label3D = c as Label3D
			checked_labels += 1
			if lb.position.y > float(spec[4]) or lb.position.y < 2.0 or lb.position.z > float(spec[5]):
				anchor_ok = false
		n.free()
	check("signs.wall_anchored", anchor_ok and checked_labels >= 6, "labels=%d" % checked_labels)

	# 2) Verify city-scale economic gating: small town stays mid-rise; large city unlocks true high-rise skyline
	var sim := CitySimulation.new()
	sim._reset_state()
	sim.state["population"] = 3500
	var b_com := sim._make_building("com_high", Vector3(TerrainField.WORLD_CENTER, 0, TerrainField.WORLD_CENTER), 0.0, 1)
	b_com["zoned"] = true; b_com["hmul"] = 1.0
	var b_off := sim._make_building("office", Vector3(TerrainField.WORLD_CENTER, 0, TerrainField.WORLD_CENTER), 0.0, 1)
	b_off["zoned"] = true; b_off["hmul"] = 1.0
	sim._apply_level_stats(b_com)
	sim._apply_level_stats(b_off)
	var small_com_tgt := sim._target_level(b_com, 75.0)
	var small_off_tgt := sim._target_level(b_off, 75.0)
	var hint_small := sim.level_gate_hint(b_com)
	sim.state["population"] = 26000
	var big_com_tgt := sim._target_level(b_com, 75.0)
	var big_off_tgt := sim._target_level(b_off, 75.0)
	var zone_order_ok: bool = CitySimulation.ZONE_MS[ZoneGrid.Zone.COM_HIGH] == 4 and CitySimulation.ZONE_MS[ZoneGrid.Zone.MIXED] == 4 and CitySimulation.ZONE_MS[ZoneGrid.Zone.OFFICE] == 5
	check("balance.city_scale_skyline",
		float(b_com["h"]) <= 20.0 and float(b_off["h"]) <= 24.0 and small_com_tgt == 1 and small_off_tgt == 1 and big_com_tgt == 3 and big_off_tgt == 3 and hint_small != "" and zone_order_ok,
		"lv1_h=%.0f/%.0f small=%d/%d big=%d/%d" % [float(b_com["h"]), float(b_off["h"]), small_com_tgt, small_off_tgt, big_com_tgt, big_off_tgt])

# Save backup / restore (MV3D1 clipboard code + external .mvsave file export/import)
func backup_and_restore() -> void:
	var sim := demo()
	sim.state["unlock_all"] = true
	sim.state["city_name"] = "백업도시"
	run_days(sim, 0.5)
	sim.create_district(sim.buildings[8]["pos"], 90.0, "백업동")
	var extra_in := {"light": 2, "speed": 2.0}

	# 1) Clipboard backup code roundtrip + whitespace tolerance + invalid input rejection
	var code := SaveSystem.export_code(sim, extra_in)
	var wrapped := code.substr(0, 64) + "\n  " + code.substr(64, 64) + "\r\n" + code.substr(128)
	var st := SaveSystem.stage_code_to_slot(wrapped, "ci_backup_code")
	var s2 := CitySimulation.new()
	var ex2 := {}
	var lerr := SaveSystem.load_into(s2, "ci_backup_code", ex2) if bool(st.get("ok", false)) else "stage_fail"
	var bad1 := SaveSystem.stage_code_to_slot("NOT_A_CODE", "ci_backup_code")
	var bad2 := SaveSystem.stage_code_to_slot("MV3D1:@@@not_gzip@@@", "ci_backup_code")
	# Invalid imports must not clobber existing valid staged slot
	var still_ok := not SaveSystem.info("ci_backup_code").is_empty()
	SaveSystem.delete("ci_backup_code")
	check("backup.code_roundtrip",
		code.begins_with(SaveSystem.CODE_PREFIX) and bool(st.get("ok", false)) and (lerr == "" or lerr == "OK_TERRAIN")
		and s2.buildings.size() == sim.buildings.size() and str(s2.state["city_name"]) == "백업도시"
		and not s2.districts.find_by_name("백업동").is_empty() and int(ex2.get("light", -1)) == 2
		and not bool(bad1.get("ok", true)) and not bool(bad2.get("ok", true)) and still_ok,
		"code_kb=%d b=%d" % [int(ceil(float(code.length()) / 1024.0)), s2.buildings.size()])

	# 2) External .mvsave file export & import roundtrip
	var tmp_file := "/tmp/mv_ci_backup.mvsave"
	var eerr := SaveSystem.export_to_file(sim, tmp_file, extra_in)
	var stf := SaveSystem.stage_file_to_slot(tmp_file, "ci_backup_file")
	var s3 := CitySimulation.new()
	var ex3 := {}
	var lerr3 := SaveSystem.load_into(s3, "ci_backup_file", ex3) if bool(stf.get("ok", false)) else "stage_fail"
	var bad_file := SaveSystem.stage_file_to_slot("/tmp/mv_ci_missing_file.mvsave", "ci_backup_file")
	SaveSystem.delete("ci_backup_file")
	if FileAccess.file_exists(tmp_file):
		DirAccess.remove_absolute(tmp_file)
	check("backup.file_roundtrip",
		eerr == "" and bool(stf.get("ok", false)) and (lerr3 == "" or lerr3 == "OK_TERRAIN")
		and s3.buildings.size() == sim.buildings.size() and str(s3.state["city_name"]) == "백업도시"
		and int(ex3.get("light", -1)) == 2 and not bool(bad_file.get("ok", true)),
		"b=%d" % s3.buildings.size())

# City Simulator Lab (Stages 1-4): What-If, OD/V/C, Isochrone, Ordinances/Calibration, Shocks & MCP
func city_simulator_lab() -> void:
	var sim := demo()
	sim.state["unlock_all"] = true
	run_days(sim, 1)
	var lab := SimLab.new()

	# 1) What-If baseline capture, deterministic fast-forward, A/B compare, reports & revert
	var day0: int = int(sim.state["day"])
	lab.capture_baseline(sim, "CI 기준선")
	sim.set_policy("transit_free", true)
	var cmp := lab.fast_forward(sim, 8, 777)
	var exp_m := SimLab.explain_metrics(sim)
	var csv_r := lab.export_csv(sim, "/tmp/mv_ci_sim.csv")
	var gj_r := lab.export_geojson(sim, "/tmp/mv_ci_sim.geojson")
	var html_r := lab.export_html_report(sim, "/tmp/mv_ci_sim.html")
	var rev_err := lab.restore_baseline(sim)
	var rep_ok := bool(csv_r.get("ok", false)) and bool(gj_r.get("ok", false)) and bool(html_r.get("ok", false)) \
		and FileAccess.file_exists("/tmp/mv_ci_sim.csv") and FileAccess.file_exists("/tmp/mv_ci_sim.geojson") and FileAccess.file_exists("/tmp/mv_ci_sim.html")
	for p in ["/tmp/mv_ci_sim.csv", "/tmp/mv_ci_sim.geojson", "/tmp/mv_ci_sim.html"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	SimLab.delete_baseline()
	check("simlab.whatif_and_reports",
		bool(cmp.get("has_baseline", false)) and (cmp["rows"] as Array).size() >= 10
		and (exp_m["house_price"]["factors"] as Array).size() >= 4
		and rep_ok and (rev_err == "" or rev_err == "OK_TERRAIN") and int(sim.state["day"]) == day0,
		"day=%d->%d->%d" % [day0, int(cmp["day_after"]), int(sim.state["day"])])

	# 2) 4-Step Transport OD Matrix, Logit Mode Choice & BPR Link V/C Bottlenecks
	var od := TransportAnalytics.compute_od_and_vc(sim, 36)
	var osum: Dictionary = od.get("summary", {})
	var share_sum := float(osum.get("car_share", 0.0)) + float(osum.get("bus_share", 0.0)) + float(osum.get("metro_share", 0.0))
	check("simlab.od_and_bottlenecks",
		(od["zones"] as Array).size() >= 2 and (od["flows"] as Array).size() >= 2
		and absf(share_sum - 1.0) < 0.03 and float(osum.get("avg_commute_min", 0.0)) > 2.0
		and (od["bottlenecks"] as Array).size() >= 1,
		"zones=%d flows=%d commute=%.1fm bn=%d" % [(od["zones"] as Array).size(), (od["flows"] as Array).size(), float(osum.get("avg_commute_min", 0.0)), (od["bottlenecks"] as Array).size()])

	# 3) Multi-Modal Isochrone Accessibility Analysis (Walk 10m vs Transit 30m)
	var center := Vector3(TerrainField.WORLD_CENTER - 160.0, 24.0, TerrainField.WORLD_CENTER)
	var iso_w := TransportAnalytics.compute_isochrone(sim, center, "walk", 10.0)
	var iso_t := TransportAnalytics.compute_isochrone(sim, center, "transit", 30.0)
	check("simlab.isochrone",
		bool(iso_w.get("ok", false)) and bool(iso_t.get("ok", false))
		and int(iso_t["population"]) >= int(iso_w["population"]) and int(iso_t["population"]) > 0
		and (iso_t["polygon"] as Array).size() == 36,
		"walk=%d transit=%d" % [int(iso_w.get("population", 0)), int(iso_t.get("population", 0))])

	# 4) District Urban Planning Ordinances & CSV Public-Data Calibration
	var did := sim.create_district(center, 260.0, "조례동")
	sim.run_tick(0.0)
	var hp_before: float = float(sim.state["house_price"])
	var cal := SimLab.apply_calibration_csv(sim, "district,far_cap,height_cap,congestion_toll,public_housing,price_mult\n조례동,3.0,36,2000,0.4,0.85\n")
	var d_round := Districts.new()
	d_round.from_dict(sim.districts.to_dict())
	var hp_after: float = float(sim.state["house_price"])
	check("simlab.ordinances_and_calibration",
		did > 0 and bool(cal.get("ok", false)) and int(cal.get("updated_districts", 0)) == 1
		and is_equal_approx(d_round.ordinance(did, "far_cap"), 3.0)
		and is_equal_approx(d_round.ordinance(did, "height_cap"), 36.0)
		and int(d_round.ordinance(did, "congestion_toll")) == 2000
		and hp_after < hp_before,
		"hp=%.0f->%.0f toll_rev=%d" % [hp_before, hp_after, int(sim.state.get("income_toll", 0))])

	# 5) Resilience Shocks (Heatwave + Road Closure + Power Outage) & MCP Simulator Tools
	var pow_before: float = float(sim.state["power_use"])
	var tools := CityAITools.new(sim, null)
	var sh_heat: Dictionary = tools.execute("inject_shock", {"kind": "heatwave", "days": 7})
	var pow_heat: float = float(sim.state["power_use"])
	var sh_road: Dictionary = tools.execute("inject_shock", {"kind": "road_closure", "days": 7})
	var closed_sid: int = int(sim.state.get("closed_road_sid", -1))
	var road_closed_ok := closed_sid >= 0 and sim.roads.is_segment_closed(closed_sid)
	var mcp_od: Dictionary = tools.execute("get_od_matrix", {"limit": 5})
	var mcp_bn: Dictionary = tools.execute("get_bottlenecks", {})
	var mcp_iso: Dictionary = tools.execute("analyze_isochrone", {"x": -160, "y": 0, "mode": "transit", "minutes": 30})
	tools.execute("inject_shock", {"kind": "clear"})
	var reopened_ok := closed_sid >= 0 and not sim.roads.is_segment_closed(closed_sid)
	check("simlab.shocks_and_mcp",
		bool(sh_heat.get("ok", false)) and pow_heat > pow_before * 1.15
		and bool(sh_road.get("ok", false)) and road_closed_ok and reopened_ok
		and bool(mcp_od.get("ok", false)) and bool(mcp_bn.get("ok", false)) and bool(mcp_iso.get("ok", false))
		and CityAITools.definitions().size() >= 27,
		"pow=%.0f->%.0f tools=%d" % [pow_before, pow_heat, CityAITools.definitions().size()])

	# 6) Mobile 2D GIS ultralight mode toggle hides heavy 3D roots cleanly
	var cr := CityRenderer.new()
	cr.buildings_root = Node3D.new()
	cr.bshadow_root = Node3D.new()
	cr.forest_root = Node3D.new()
	cr.landscape_root = Node3D.new()
	cr.set_gis_mode(true)
	var hid_ok := cr.gis_mode and not cr.buildings_root.visible and not cr.forest_root.visible and not cr.bshadow_root.visible
	cr.set_gis_mode(false)
	var vis_ok := not cr.gis_mode and cr.buildings_root.visible and cr.forest_root.visible and cr.bshadow_root.visible
	for n in [cr.buildings_root, cr.bshadow_root, cr.forest_root, cr.landscape_root, cr]:
		n.free()
	check("simlab.gis_mode_toggle", hid_ok and vis_ok, "hidden=%s restored=%s" % [str(hid_ok), str(vis_ok)])

	# 7) City Simulator 2.0 — Multi-Scenario A/B/C (B/C·NPV), 5-Step Policy Sweep & SVG Timeline Report
	lab.capture_baseline(sim, "v2_base")
	sim.set_traffic_control("signal_opt", true)
	lab.fast_forward(sim, 6, 42)
	var sc_a := lab.save_scenario_slot(sim, "A", "신호최적화")
	sim.set_policy("transit_free", true)
	lab.fast_forward(sim, 6, 42)
	var sc_b := lab.save_scenario_slot(sim, "B", "무료대중교통")
	var sc_cmp := lab.compare_scenarios(sim)
	var sw_tax := lab.run_sensitivity_sweep(sim, "tax", 5)
	var svg_html := lab.export_html_report(sim, "/tmp/ci_sim_v2_report.html")
	var html_txt := FileAccess.get_file_as_string("/tmp/ci_sim_v2_report.html") if FileAccess.file_exists("/tmp/ci_sim_v2_report.html") else ""
	check("simlab.v2_scenarios_and_sweep",
		float(sc_a["bc_ratio"]) >= 0.0 and float(sc_b["bc_ratio"]) >= 0.0
		and (sc_cmp["slots"] as Array).size() >= 3 and str(sc_cmp["best_slot"]) in ["A", "B"]
		and bool(sw_tax.get("ok", false)) and (sw_tax["rows"] as Array).size() == 5
		and bool(svg_html.get("ok", false)) and html_txt.contains("<svg"),
		"best=%s bc=%.2f sweep_opt=%.0f%%" % [str(sc_cmp["best_slot"]), float(sc_cmp["best_bc"]), float(sw_tax.get("best", {}).get("value", 0.0))])

	# 8) Dynamic AM/PM/Off-Peak OD + HCM Intersection LOS A~F + Traffic Engineering Toggles
	sim.set_traffic_control("signal_opt", false)
	TransportAnalytics.invalidate_cache()
	var od_am := TransportAnalytics.compute_od_and_vc(sim, 18, "am_peak")
	var od_pm := TransportAnalytics.compute_od_and_vc(sim, 18, "pm_peak")
	var od_off := TransportAnalytics.compute_od_and_vc(sim, 18, "off_peak")
	var del_before := float(od_am["summary"]["avg_junction_delay_sec"])
	sim.set_traffic_control("signal_opt", true)
	TransportAnalytics.invalidate_cache()
	var od_am_opt := TransportAnalytics.compute_od_and_vc(sim, 18, "am_peak")
	var del_after := float(od_am_opt["summary"]["avg_junction_delay_sec"])
	check("simlab.v2_peak_od_and_los",
		str(od_am["period"]) == "am_peak" and str(od_pm["period"]) == "pm_peak"
		and float(od_am["summary"]["max_vc"]) >= float(od_off["summary"]["max_vc"])
		and (od_am["intersections"] as Array).size() > 0
		and del_after <= del_before,
		"am_vc=%.2f off_vc=%.2f delay=%.1f->%.1fs los=%s" % [
			float(od_am["summary"]["max_vc"]), float(od_off["summary"]["max_vc"]), del_before, del_after, str(od_am["summary"]["worst_los"])
		])

	# 9) Demographics Pyramid, Income 3-Tier, Gentrification & AI City Audit 1-Click Fix
	var demo := SimLab.analyze_demographics(sim)
	var audit := SimLab.audit_city(sim, od_am_opt)
	var applied_ok := true
	if not audit.is_empty():
		var ap := lab.apply_audit_action(sim, str(audit[0]["action_id"]))
		applied_ok = bool(ap.get("ok", false))
	check("simlab.v2_demographics_and_audit",
		(demo["pyramid"] as Array).size() == 4
		and float(demo["gentrification_index"]) >= 0.0
		and applied_ok,
		"school=%.0f%% gentri=%.1f audit=%d" % [float(demo["school_load_pct"]), float(demo["gentrification_index"]), audit.size()])

	# 10) Carbon Net-Zero Scorecard, 24h Energy Duck Curve & Impervious Pluvial Flood Risk
	var clim := SimLab.analyze_climate_energy(sim)
	var fl_grid := lab.diff_grid(sim, "flood_risk")
	check("simlab.v2_climate_and_flood",
		int(clim["total_co2_t"]) > 0 and (clim["hourly"] as Array).size() == 24
		and float(clim["impervious_pct"]) > 0.0 and not (fl_grid["cells"] as Dictionary).is_empty(),
		"grade=%s nz=%.1f imp=%.1f%% ramp=%.1fMW" % [str(clim["carbon_grade"]), float(clim["net_zero_score"]), float(clim["impervious_pct"]), float(clim["duck_ramp_mw"])])

	# 11) Hidden Built-in Real Cities, 4 Terrain Templates & In-App PNG/GeoJSON Importers
	var menu_rc := RealCities.menu_cities()
	var hidden_ok := not menu_rc.has("uiwang") and not menu_rc.has("seoul") and not menu_rc.has("newyork")
	var orig_map := TerrainField.map_id
	TerrainField.map_id = "coastal"; var h_coast := TerrainField.analytic_height(TerrainField.WORLD_CENTER, TerrainField.WORLD_CENTER + 2400.0)
	TerrainField.map_id = "basin"; var h_basin := TerrainField.analytic_height(TerrainField.WORLD_CENTER + 3600.0, TerrainField.WORLD_CENTER)
	TerrainField.map_id = "plains"; var h_plain := TerrainField.analytic_height(TerrainField.WORLD_CENTER, TerrainField.WORLD_CENTER)
	# Test PNG heightmap importer using a tiny generated 16x16 grayscale PNG
	var hm_img := Image.create(16, 16, false, Image.FORMAT_L8)
	hm_img.fill(Color(0.25, 0.25, 0.25))
	hm_img.save_png("/tmp/ci_test_hm.png")
	var hm_res := TerrainField.import_heightmap_png("/tmp/ci_test_hm.png")
	TerrainField.set_map(orig_map)
	TerrainField.ensure_grid()
	# Test GeoJSON importer round-trip
	var gj_exp := lab.export_geojson(sim, "/tmp/ci_test_roads.geojson")
	var sim_gj := CitySimulation.new()
	sim_gj.new_city()
	var gj_imp := SimLab.import_geojson_roads(sim_gj, "/tmp/ci_test_roads.geojson")
	check("simlab.v2_templates_and_importers",
		hidden_ok and h_coast < TerrainField.WATER_LEVEL and h_basin > 60.0 and h_plain > 20.0
		and bool(hm_res.get("ok", false)) and bool(gj_exp.get("ok", false)) and bool(gj_imp.get("ok", false)) and int(gj_imp["roads_added"]) > 0,
		"hidden=%s coast=%.1f basin=%.1f gj_roads=%d" % [str(hidden_ok), h_coast, h_basin, int(gj_imp.get("roads_added", 0))])

	# 12) New City Simulator 2.0 MCP Tools (total 32 tools)
	var t_sc := tools.execute("save_compare_scenario", {"action": "save", "slot": "C", "label": "MCP테스트"})
	var t_sw := tools.execute("run_policy_sweep", {"param": "transit_fare", "days": 5})
	var t_pk := tools.execute("analyze_peak_traffic", {"period": "pm_peak", "bus_priority": true})
	var t_au := tools.execute("audit_city_health", {})
	check("simlab.v2_mcp_tools",
		CityAITools.definitions().size() >= 32
		and bool(t_sc.get("ok", false)) and bool(t_sw.get("ok", false))
		and bool(t_pk.get("ok", false)) and bool(t_au.get("ok", false)),
		"tools=%d" % CityAITools.definitions().size())

	# 13) Marquee rectangular drag zoning + undo & Grid road block builder (v1.23.0)
	var sim_mg := CitySimulation.new()
	sim_mg.new_city()
	sim_mg.state["treasury"] = 500000
	var u_mg := UndoStack.new(sim_mg)
	var g_a := Vector3(TerrainField.WORLD_CENTER - 300.0, 22.0, TerrainField.WORLD_CENTER + 120.0)
	var g_b := Vector3(TerrainField.WORLD_CENTER - 140.0, 22.0, TerrainField.WORLD_CENTER + 280.0)
	var g_plan := sim_mg.plan_road_grid(g_a, g_b, RoadNetwork.RoadType.TWO_LANE, 0)
	var segs_before := sim_mg.roads.segments.size()
	var g_res: Dictionary = u_mg.single("격자 블록 도로 건설", (g_plan["rect"] as Rect2).grow(60.0), func(): return sim_mg.build_road_grid(g_a, g_b, RoadNetwork.RoadType.TWO_LANE, 0))
	var segs_after := sim_mg.roads.segments.size()
	var cells_after := sim_mg.zones.cells.size()
	check("roads.grid_block_builder",
		bool(g_plan["valid"]) and int(g_res.get("built", 0)) >= 8 and segs_after > segs_before + 6 and cells_after > 40,
		"nx=%d nz=%d built=%d cells=%d" % [int(g_plan["nx"]), int(g_plan["nz"]), int(g_res.get("built", 0)), cells_after])

	var z_cnt: int = int(u_mg.single("용도지역 지정", (g_plan["rect"] as Rect2).grow(8.0), func(): return sim_mg.paint_zone_rect(g_a, g_b, ZoneGrid.Zone.RES_LOW)))
	var zoned_now := 0
	for c in sim_mg.zones.cells.values():
		if int(c["zone"]) == ZoneGrid.Zone.RES_LOW:
			zoned_now += 1
	u_mg.undo()
	var zoned_after_undo := 0
	for c in sim_mg.zones.cells.values():
		if int(c["zone"]) == ZoneGrid.Zone.RES_LOW:
			zoned_after_undo += 1
	var z_cnt2 := sim_mg.paint_zone_rect(g_a, g_b, ZoneGrid.Zone.COM_LOW)
	var dz_cnt := sim_mg.paint_zone_rect(g_a, g_b, ZoneGrid.Zone.NONE)
	check("zones.marquee_rect_and_undo",
		z_cnt > 20 and zoned_now == z_cnt and zoned_after_undo == 0 and z_cnt2 > 20 and dz_cnt == z_cnt2,
		"zoned=%d after_undo=%d com=%d dezoned=%d" % [z_cnt, zoned_after_undo, z_cnt2, dz_cnt])

	# 14) Regional Logistics & Coastal/Air Hubs (v1.24.0 Track 3A)
	var sim_tr := CitySimulation.new()
	sim_tr.reset_and_build_demo()
	sim_tr.state["treasury"] = 2000000
	sim_tr.state["milestone"] = 8
	sim_tr.run_tick(0.0)
	var trade_before := int(sim_tr.state["income_trade"])
	var tour_before := int(sim_tr.state["income_tourism"])
	# Inland placement of waterfront seaport must be rejected
	var inland_ev := sim_tr.evaluate_placement("seaport", Vector3(TerrainField.WORLD_CENTER - 900.0, 25.0, TerrainField.WORLD_CENTER), 0.0)
	var cz_tr := TerrainField.WORLD_CENTER + 620.0
	var rx_tr := TerrainField.river_center_x(cz_tr)
	var sp_p := Vector3(rx_tr + TerrainField.river_half_width(cz_tr) + 52.0, 0.0, cz_tr); sp_p.y = TerrainField.sample_height(sp_p.x, sp_p.z)
	var cr_p := Vector3(sp_p.x + 100.0, 0.0, cz_tr + 20.0); cr_p.y = TerrainField.sample_height(cr_p.x, cr_p.z)
	var ap_p := Vector3(sp_p.x + 125.0, 0.0, cz_tr - 115.0); ap_p.y = TerrainField.sample_height(ap_p.x, ap_p.z)
	var ok_sp := sim_tr.place_service("seaport", sp_p, PI * 0.5)
	var ok_cr := sim_tr.place_service("cargo_rail", cr_p, 0.0)
	var ok_ap := sim_tr.place_service("airport", ap_p, 0.0)
	sim_tr.run_tick(0.0)
	var trade_after := int(sim_tr.state["income_trade"])
	var tour_after := int(sim_tr.state["income_tourism"])
	var rail_sh := float(sim_tr.state["freight_rail_share"])
	check("trade.seaport_rail_airport_economy",
		not bool(inland_ev["valid"]) and ok_sp and ok_cr and ok_ap
		and int(sim_tr.state["seaports"]) >= 1 and int(sim_tr.state["cargo_rails"]) >= 1 and int(sim_tr.state["airports"]) >= 1
		and trade_after > trade_before + 1500 and tour_after > tour_before and rail_sh >= 0.35,
		"inland_ok=%s sp=%s cr=%s ap=%s trade=%d->%d tour=%d->%d rail_sh=%.2f" % [str(inland_ev["valid"]), str(ok_sp), str(ok_cr), str(ok_ap), trade_before, trade_after, tour_before, tour_after, rail_sh])

	# 15) Dynamic City Events, Power/Tourism/Traffic Surge, Peak Phase & Save Round-trip (v1.24.0 Track 3B)
	var pow_pre := float(sim_tr.state["power_use"])
	var tour_pre := int(sim_tr.state["income_tourism"])
	sim_tr.state["time_hours"] = 18.2
	var ev_obj := sim_tr.trigger_city_event("airport")
	sim_tr.run_tick(0.0)
	var pow_ev := float(sim_tr.state["power_use"])
	var tour_ev := int(sim_tr.state["income_tourism"])
	var pk_ev := str(sim_tr.state["peak_phase"])
	var ev_dict := sim_tr.to_dict()
	var sim_ev_rt := CitySimulation.new()
	sim_ev_rt.load_dict(ev_dict)
	var rt_ev: Dictionary = sim_ev_rt.state.get("active_event", {})
	check("events.dynamic_city_event_and_peak",
		not ev_obj.is_empty() and pow_ev >= pow_pre + 20.0 and tour_ev > tour_pre
		and pk_ev == "퇴근 첨두" and str(rt_ev.get("btype", "")) == "airport" and rt_ev.get("color", null) is Color,
		"pow=%.1f->%.1f tour=%d->%d peak=%s rt=%s" % [pow_pre, pow_ev, tour_pre, tour_ev, pk_ev, str(rt_ev.get("btype", ""))])

	# 16) Single-vehicle remaining path line (no full-road highlight) (v1.25.0)
	var test_v: Dictionary = {}
	for v in sim_tr.vehicles:
		if (v.get("segs", []) as Array).size() >= 3:
			test_v = v
			break
	var v_sum := sim_tr.vehicle_summary(test_v) if not test_v.is_empty() else {}
	var v_path := sim_tr.vehicle_remaining_path(test_v) if not test_v.is_empty() else {"pts": PackedVector3Array(), "remain_m": 0}
	var v_pts: PackedVector3Array = v_path["pts"]
	check("routes.single_vehicle_remaining_path",
		not test_v.is_empty() and v_pts.size() >= 6
		and int(v_path["remain_m"]) > 0 and int(v_path["remain_m"]) <= int(v_sum["route_m"]) + 2,
		"pts=%d rem=%dm tot=%dm" % [v_pts.size(), int(v_path["remain_m"]), int(v_sum.get("route_m", 0))])

	# 17) Citizen (pedestrian) selection, status profile & sidewalk walking route (v1.25.0)
	var rend_c := CityRenderer.new()
	rend_c.ped_cap = 120
	rend_c.respawn_pedestrians(sim_tr.roads)
	var pick_ok := false
	var c_info := {}
	var c_path := {"pts": PackedVector3Array(), "remain_m": 0}
	if not rend_c._peds.is_empty():
		var p0: Dictionary = rend_c._peds[0]
		var wp0: Vector3 = p0["wpos"]
		var hit_p := rend_c.pick_pedestrian(wp0 + Vector3(0.0, 12.0, 12.0), (wp0 + Vector3(0.0, 0.95, 0.0) - (wp0 + Vector3(0.0, 12.0, 12.0))).normalized())
		pick_ok = not hit_p.is_empty() and int(hit_p["id"]) == int(p0["id"])
		c_info = sim_tr.citizen_summary(p0)
		c_path = sim_tr.citizen_walking_path(p0)
	rend_c.free()
	check("citizens.select_and_walking_profile",
		pick_ok and str(c_info.get("name", "")) != "" and int(c_info.get("age", 0)) >= 7
		and str(c_info.get("activity", "")) != "" and str(c_info.get("mood", "")) != ""
		and (c_path["pts"] as PackedVector3Array).size() >= 3,
		"pick=%s name=%s age=%d act=%s pts=%d" % [str(pick_ok), str(c_info.get("name", "")), int(c_info.get("age", 0)), str(c_info.get("activity", "")), (c_path["pts"] as PackedVector3Array).size()])

	# 18) Intuitive power line energized/partial/dead status detection (v1.26.0)
	var sim_pw := CitySimulation.new()
	sim_pw.new_city()
	sim_pw.state["treasury"] = 500000
	var cx_pw := TerrainField.WORLD_CENTER - 260.0
	var cz_pw := TerrainField.WORLD_CENTER + 220.0
	var r_a := Vector3(cx_pw - 80.0, 0.0, cz_pw); r_a.y = TerrainField.sample_height(r_a.x, r_a.z)
	var r_b := Vector3(cx_pw + 80.0, 0.0, cz_pw); r_b.y = TerrainField.sample_height(r_b.x, r_b.z)
	sim_pw.build_road(r_a, r_b, RoadNetwork.RoadType.TWO_LANE)
	var pl_p := Vector3(cx_pw - 60.0, 0.0, cz_pw + 130.0); pl_p.y = TerrainField.sample_height(pl_p.x, pl_p.z)
	sim_pw.place_service("wind", pl_p, 0.0)
	var l_live := sim_pw.util.add_line("power", pl_p, r_a + Vector3(20.0, 0.0, 0.0))
	var l_part := sim_pw.util.add_line("power", pl_p, Vector3(cx_pw + 110.0, pl_p.y, cz_pw + 180.0))
	var l_dead := sim_pw.util.add_line("power", Vector3(cx_pw + 260.0, pl_p.y, cz_pw + 260.0), Vector3(cx_pw + 360.0, pl_p.y, cz_pw + 260.0))
	sim_pw.run_tick(0.0)
	var st_live := sim_pw.util.line_power_status(sim_pw, int(l_live["id"]))
	var st_part := sim_pw.util.line_power_status(sim_pw, int(l_part["id"]))
	var st_dead := sim_pw.util.line_power_status(sim_pw, int(l_dead["id"]))
	var pt_live := sim_pw.util.point_power_status(sim_pw, r_b)
	check("utility.power_line_live_partial_dead_status",
		str(st_live["status"]) == "live" and bool(st_live["energized"])
		and str(st_part["status"]) == "partial" and bool(st_part["energized"]) and not bool(st_part["b_linked"])
		and str(st_dead["status"]) == "dead" and not bool(st_dead["energized"])
		and bool(pt_live["energized"]) and str(pt_live["target"]) == "road",
		"live=%s part=%s dead=%s pt=%s" % [str(st_live["status"]), str(st_part["status"]), str(st_dead["status"]), str(pt_live["label"])])

	# 19) Mobile collapsible tray + bottom dock fold-away UX (v1.26.0)
	var hud_m := SkylinesHUD.new()
	hud_m.setup(sim_pw)
	hud_m._touch_ui = true
	hud_m.select_tool_external("roads")
	var open_ok: bool = hud_m._tray.visible and hud_m._dock.visible and not hud_m._tray_pill.visible
	hud_m.auto_collapse_for_touch_work()
	var folded_ok: bool = hud_m.is_tray_collapsed() and not hud_m._tray.visible and not hud_m._dock.visible and hud_m._tray_pill.visible
	hud_m.set_tray_collapsed(false)
	var reopen_ok: bool = not hud_m.is_tray_collapsed() and hud_m._tray.visible and hud_m._dock.visible and not hud_m._tray_pill.visible
	hud_m.reset_tools()
	var reset_ok: bool = not hud_m._tray.visible and hud_m._dock.visible and not hud_m._tray_pill.visible
	hud_m.free()
	check("hud.mobile_tray_collapse_expand",
		open_ok and folded_ok and reopen_ok and reset_ok,
		"open=%s folded=%s reopen=%s reset=%s" % [str(open_ok), str(folded_ok), str(reopen_ok), str(reset_ok)])

	# 20) Interactive detailed tutorial: PC/mobile instructions, live progress, power connectivity, 3D beacon focus & HUD collapse (v1.27.0)
	var sim_tut := CitySimulation.new()
	sim_tut.new_city()
	sim_tut.state["treasury"] = 90000
	var hud_t := SkylinesHUD.new()
	hud_t.setup(sim_tut)
	var t_obj := Tutorial.new()
	var steps_ok := t_obj.steps.size() == 11
	for st_d in t_obj.steps:
		if (st_d.get("steps_pc", []) as Array).is_empty() or (st_d.get("steps_mobile", []) as Array).is_empty():
			steps_ok = false
	# Verify river focus finder returns a genuinely valid water pump spot
	var river_spot := Vector3.INF
	for dz_r in [160.0, 120.0, 200.0, 80.0, 240.0]:
		var wz_r: float = TerrainField.WORLD_CENTER + float(dz_r)
		var rcx_r: float = TerrainField.river_center_x(wz_r)
		for dx_r in range(25, 190, 8):
			for sx_r in [-1.0, 1.0]:
				var wx_r: float = rcx_r + float(sx_r) * float(dx_r)
				var cand_r := Vector3(wx_r, TerrainField.sample_height(wx_r, wz_r), wz_r)
				if bool(sim_tut.evaluate_placement("water", cand_r, 0.0).get("valid", false)):
					river_spot = cand_r
					break
			if river_spot != Vector3.INF:
				break
		if river_spot != Vector3.INF:
			break
	# Verify HUD tutorial step display, live checklist, collapse/expand, and target highlight registration
	hud_t._touch_ui = true
	hud_t.show_tutorial_step(1, t_obj.steps.size(), t_obj.steps[1], {"done": false, "ratio": 0.5, "checklist": [{"label": "도로 2구간", "ok": false, "detail": "1 / 2구간"}], "hint": "1구간 더 건설"})
	var tut_ui_open: bool = hud_t._tut_panel.visible and not hud_t._tut_mini.visible and hud_t._tut_targets.has("roads") and hud_t._tut_hint_box.visible
	hud_t.set_tutorial_collapsed(true)
	var tut_ui_fold: bool = not hud_t._tut_panel.visible and hud_t._tut_mini.visible and hud_t.is_tutorial_collapsed()
	hud_t.set_tutorial_collapsed(false)
	var tut_ui_reopen: bool = hud_t._tut_panel.visible and not hud_t._tut_mini.visible
	hud_t.hide_tutorial()
	var tut_ui_hide: bool = not hud_t._tut_panel.visible and not hud_t._tut_mini.visible
	hud_t.free()
	check("tutorial.interactive_steps_progress_and_nav",
		steps_ok and river_spot != Vector3.INF and tut_ui_open and tut_ui_fold and tut_ui_reopen and tut_ui_hide,
		"steps=%d river=%s ui=%s/%s/%s/%s" % [t_obj.steps.size(), str(river_spot != Vector3.INF), str(tut_ui_open), str(tut_ui_fold), str(tut_ui_reopen), str(tut_ui_hide)])

	# 21) v1.28.0 HUD Korean chart font, top-center toast, dialog blocking, side-panel exclusion, responsive mobile scaling & external tool sync
	var hud_v := SkylinesHUD.new()
	hud_v.setup(sim_tut)
	var font_ok: bool = hud_v._ui_font != null
	var toast_ok: bool = hud_v._toast_cc != null and hud_v._toast_box.get_parent() == hud_v._toast_cc and hud_v._toast_cc.z_index >= 50
	var dlg := Window.new()
	dlg.visible = true
	hud_v.register_dialog(dlg)
	var dlg_block_on: bool = hud_v.is_pointer_over_ui(Vector2(10.0, 10.0))
	dlg.visible = false
	var dlg_block_off: bool = not hud_v.is_pointer_over_ui(Vector2(10.0, 10.0))
	var sp_dummy := Control.new()
	sp_dummy.visible = true
	hud_v.add_side_panel(sp_dummy)
	var sp_closed: bool = hud_v.close_panels() and not sp_dummy.visible
	hud_v.show_tutorial_step(1, t_obj.steps.size(), t_obj.steps[1], {})
	hud_v._toggle_panel(hud_v._stats_panel)
	var tut_auto_fold: bool = hud_v._stats_panel.visible and not hud_v._tut_panel.visible and hud_v._tut_mini.visible
	hud_v._toggle_panel(hud_v._econ_panel)
	var mutual_excl: bool = hud_v._econ_panel.visible and not hud_v._stats_panel.visible
	hud_v._fit_responsive_panels(Vector2(800.0, 430.0))
	hud_v._econ_panel.size = Vector2(hud_v._econ_panel.offset_right - hud_v._econ_panel.offset_left, hud_v._econ_panel.offset_bottom - hud_v._econ_panel.offset_top)
	hud_v._econ_panel.position = Vector2((800.0 - hud_v._econ_panel.size.x) * 0.5, (430.0 - hud_v._econ_panel.size.y) * 0.5)
	hud_v._fit_panel(hud_v._econ_panel, Vector2(800.0, 430.0))
	var econ_h: float = hud_v._econ_panel.size.y
	var econ_sy: float = hud_v._econ_panel.scale.y
	var mob_fit_ok: bool = econ_h <= 422.0 and econ_sy >= 0.75
	hud_v.begin_external_tool("relocate", "school")
	var ext_tool_ok: bool = hud_v._cur_tool == "relocate" and hud_v._cur_sub == "school"
	dlg.free()
	hud_v.free()
	check("hud.v128_layout_fonts_and_panel_excl",
		font_ok and toast_ok and dlg_block_on and dlg_block_off and sp_closed and tut_auto_fold and mutual_excl and mob_fit_ok and ext_tool_ok,
		"font=%s toast=%s dlg=%s/%s sp=%s tut=%s excl=%s fit=%s(h=%.0f,k=%.2f) ext=%s" % [
			str(font_ok), str(toast_ok), str(dlg_block_on), str(dlg_block_off),
			str(sp_closed), str(tut_auto_fold), str(mutual_excl), str(mob_fit_ok),
			econ_h, econ_sy, str(ext_tool_ok)])

	# 22) v1.28.0 mobile_simple chunked InfoView MultiMesh & hover highlight fallback
	var rend_ms := CityRenderer.new()
	rend_ms._ready()
	rend_ms.B.mobile_simple = true
	rend_ms.rebuild_world(sim_tr)
	var chunk_cnt: int = rend_ms._schunk_of.size()
	rend_ms.set_infoview("power", sim_tr)
	var iv_on_ok: bool = rend_ms._chunk_iv_mmi != null and rend_ms._chunk_iv_mmi.visible and rend_ms._chunk_iv_mmi.multimesh != null and rend_ms._chunk_iv_mmi.multimesh.instance_count == chunk_cnt
	rend_ms.set_infoview("none", sim_tr)
	var iv_off_ok: bool = rend_ms._chunk_iv_mmi != null and not rend_ms._chunk_iv_mmi.visible
	var hv_on_ok := false
	var hv_off_ok := false
	if chunk_cnt > 0:
		var bid0: int = int(rend_ms._schunk_of.keys()[0])
		rend_ms.set_hover(sim_tr, bid0, -1)
		hv_on_ok = rend_ms._hover_box != null and rend_ms._hover_box.visible
		rend_ms.clear_hover(sim_tr)
		hv_off_ok = rend_ms._hover_box != null and not rend_ms._hover_box.visible
	rend_ms.free()
	check("renderer.v128_mobile_simple_infoview_and_hover",
		chunk_cnt > 0 and iv_on_ok and iv_off_ok and hv_on_ok and hv_off_ok,
		"chunks=%d iv=%s/%s hover=%s/%s" % [chunk_cnt, str(iv_on_ok), str(iv_off_ok), str(hv_on_ok), str(hv_off_ok)])

	# 23) v1.29.0 Stage 3: tabbed menu, save delete/disable, confirmation dialog, pause/infoview badges, inspector icons & tutorial colors
	var hud_s3 := SkylinesHUD.new()
	hud_s3.setup(sim_tut)
	var tabs_ok: bool = hud_s3._menu_tabs.size() == 3
	hud_s3.select_menu_tab(1)
	var tab_sw_ok: bool = hud_s3._menu_tabs[1].visible and not hud_s3._menu_tabs[0].visible
	var cf_ran := [false]
	hud_s3.ask_confirm("테스트", "확인 테스트", "실행", func(): cf_ran[0] = true)
	var cf_open: bool = hud_s3._confirm_modal.visible
	hud_s3._confirm_ok.pressed.emit()
	var cf_ok: bool = cf_ran[0] and not hud_s3._confirm_modal.visible
	cf_ran[0] = false
	hud_s3.ask_confirm("취소", "취소 테스트", "실행", func(): cf_ran[0] = true)
	var cf_cancel: bool = hud_s3.close_confirm() and not hud_s3._confirm_modal.visible and not cf_ran[0]
	hud_s3.set_speed_highlight(0.0)
	var pause_b_ok: bool = hud_s3._pause_badge.visible and hud_s3._toast_cc.offset_top >= 90.0
	hud_s3.set_speed_highlight(1.0)
	hud_s3.set_active_infoview("traffic")
	var iv_b_ok: bool = not hud_s3._pause_badge.visible and hud_s3._iv_badge.visible and hud_s3._iv_badge.text.contains("교통")
	hud_s3.set_active_infoview("none")
	var iv_b_off: bool = not hud_s3._iv_badge.visible
	var icons_ok := true
	var icon_cases := {"airport": "plane", "seaport": "port", "landfill": "recycle", "reservoir": "water", "ktx": "bus", "library": "edu"}
	for bt_k in icon_cases.keys():
		var fake_b := sim_tut._make_building(bt_k, Vector3(TerrainField.WORLD_CENTER, 20.0, TerrainField.WORLD_CENTER), 0.0, 1)
		hud_s3.show_inspector(fake_b)
		if hud_s3._insp_icon.icon != str(icon_cases[bt_k]):
			icons_ok = false
	var tut_col_ok: bool = str(t_obj.steps[2]["steps_pc"][0]).contains("노랑") and str(t_obj.steps[3]["steps_pc"][0]).contains("분홍") and str(t_obj.steps[3]["steps_pc"][1]).contains("보라")
	hud_s3.free()
	check("hud.v129_tabs_confirm_badges_and_icons",
		tabs_ok and tab_sw_ok and cf_open and cf_ok and cf_cancel and pause_b_ok and iv_b_ok and iv_b_off and icons_ok and tut_col_ok,
		"tabs=%s/%s cf=%s/%s/%s badges=%s/%s/%s icons=%s tut=%s" % [
			str(tabs_ok), str(tab_sw_ok), str(cf_open), str(cf_ok), str(cf_cancel),
			str(pause_b_ok), str(iv_b_ok), str(iv_b_off), str(icons_ok), str(tut_col_ok)])

	# 24) v1.29.0 Stage 4: >40m building click, oneway road split preservation, UHI parks, water outage, terrain_edits load order & monotonic citizen IDs
	var sim_s4 := CitySimulation.new()
	sim_s4.new_city()
	sim_s4.state["treasury"] = 900000
	sim_s4.state["unlock_all"] = true
	var c4x: float = TerrainField.WORLD_CENTER - 220.0
	var c4z: float = TerrainField.WORLD_CENTER + 220.0
	var ap_b := sim_s4._make_building("airport", Vector3(c4x, TerrainField.sample_height(c4x, c4z), c4z), 0.0, 1)
	sim_s4._register(ap_b)
	var hit_far := sim_s4.find_building_at(Vector3(c4x + 52.0, 0.0, c4z), 1.0)
	var big_hit_ok: bool = not hit_far.is_empty() and int(hit_far["id"]) == int(ap_b["id"])
	var ow_seg := sim_s4.roads.add_segment(Vector3(c4x - 100.0, 20.0, c4z - 120.0), Vector3(c4x + 100.0, 20.0, c4z - 120.0), RoadNetwork.RoadType.TWO_LANE)
	sim_s4.roads.set_oneway(int(ow_seg["id"]), 1)
	var split_ids: Array = []
	sim_s4.roads.split_segment(int(ow_seg["id"]), 0.5, split_ids)
	var ow_split_ok: bool = split_ids.size() == 2 and int(sim_s4.roads.segments[split_ids[0]].get("oneway", 0)) == 1 and int(sim_s4.roads.segments[split_ids[1]].get("oneway", 0)) == 1
	# Water outage & UHI park cooling
	var wp_b := sim_s4._make_building("water", Vector3(c4x, 12.0, c4z - 140.0), 0.0, 1)
	sim_s4._register(wp_b)
	sim_s4.run_tick(0.0)
	var wat_on: float = float(sim_s4.state["water_prod"])
	wp_b["status"] = "flooded"
	sim_s4.run_tick(0.0)
	var wat_off: float = float(sim_s4.state["water_prod"])
	var wat_out_ok: bool = wat_on > 400.0 and wat_off < 1.0
	sim_s4.planted_trees.clear()
	sim_s4.run_tick(0.0)
	var uhi_pre: float = float(sim_s4.state["uhi_delta"])
	for pi in range(6):
		var pk_b := sim_s4._make_building("park", Vector3(c4x + float(pi) * 28.0, 20.0, c4z - 170.0), 0.0, 1)
		sim_s4._register(pk_b)
	sim_s4.run_tick(0.0)
	var uhi_post: float = float(sim_s4.state["uhi_delta"])
	var uhi_park_ok: bool = uhi_pre >= 0.5 and uhi_post < uhi_pre
	# Terrain edits load-order roundtrip
	var tf_pt := Vector3(c4x - 180.0, 0.0, c4z + 180.0)
	var h_orig: float = TerrainField.sample_height(tf_pt.x, tf_pt.z)
	TerrainField.sculpt(tf_pt, 48.0, "raise", 4.5)
	var h_sculpt: float = TerrainField.sample_height(tf_pt.x, tf_pt.z)
	var saved_s4 := sim_s4.to_dict()
	TerrainField.reset_edits()
	var sim_s4_rt := CitySimulation.new()
	sim_s4_rt.load_dict(saved_s4)
	var h_rt: float = TerrainField.sample_height(tf_pt.x, tf_pt.z)
	var terrain_rt_ok: bool = (h_sculpt > h_orig + 1.0) and absf(h_rt - h_sculpt) < 0.25
	TerrainField.reset_edits()
	# Monotonic pedestrian IDs across respawns
	var rend_p := CityRenderer.new()
	rend_p.ped_cap = 30
	rend_p.respawn_pedestrians(sim_tr.roads)
	var max_p1 := 0
	for pd in rend_p._peds:
		max_p1 = maxi(max_p1, int(pd["id"]))
	rend_p.respawn_pedestrians(sim_tr.roads)
	var min_p2 := 99999999
	for pd in rend_p._peds:
		min_p2 = mini(min_p2, int(pd["id"]))
	rend_p.free()
	var ped_mono_ok: bool = max_p1 > 0 and min_p2 > max_p1
	check("sim.v129_large_click_oneway_split_uhi_terrain_ped_ids",
		big_hit_ok and ow_split_ok and wat_out_ok and uhi_park_ok and terrain_rt_ok and ped_mono_ok,
		"big=%s ow=%s wat=%.0f->%.0f uhi=%.1f->%.1f tf=%.1f/%.1f ped=%d<%d" % [
			str(big_hit_ok), str(ow_split_ok), wat_on, wat_off, uhi_pre, uhi_post, h_sculpt, h_rt, max_p1, min_p2])







