class_name ShotPresets
extends RefCounted

# More --preset=... views for the headless screenshots (see main_city.gd, _parse_cli_screenshot_args).
#   --preset=grand     one national project: MV_GRAND=<type>[:progress 0..1], MV_VIEW=yaw,pitch,distance, MV_LIGHT=night|sunset,
#                      MV_HOVER=1: with the pointer on it, MV_INFO=<info view>, MV_GPL=1|2: extended, 1+: the second being built
#   --preset=wonders   all seven finished, seen together
#   --preset=city      the sample city: MV_VIEW=dx,dz,yaw,pitch,distance, MV_LIGHT, MV_GLOW=1 (floodlit towers), MV_MONTH=1..12
#                      (what floats through the air)
#   --preset=news      after three days, with the list of past news open
#   --preset=goals<n>  page n (0..4) of the goals window; MV_POL=first|vote|term|joint: what the elections stand at

static func apply(main: Node3D, arg: String) -> void:
	match arg:
		"--preset=grand":
			_light(main)
			var a := (OS.get_environment("MV_GRAND") if OS.has_environment("MV_GRAND") else "gp_wheel").split(":")
			var b := build(main, a[0], float(a[1]) if a.size() > 1 else 1.0)
			if b.is_empty():
				return
			main.renderer.flush_build_queue(true)
			var h := GrandModels.top_of(a[0])
			var v := (OS.get_environment("MV_VIEW") if OS.has_environment("MV_VIEW") else "25,24,%d" % int(maxf(h * 1.7, 230.0))).split(",")
			main.cam.target = b["pos"] + Vector3(0, h * 0.42, 0)
			main.cam.yaw_deg = rad_to_deg(float(b["yaw"])) + float(v[0])
			main.cam.pitch_deg = float(v[1])
			main.cam.distance = float(v[2])
			main._speed_mult = 0.0
			if OS.has_environment("MV_HOVER"):
				main._shot_hover = b["pos"] + Vector3(0, 8, 0)
			if OS.has_environment("MV_INFO"):
				main._set_infoview(OS.get_environment("MV_INFO"))
		"--preset=wonders":
			_light(main)
			var c := Vector3.ZERO
			var n := 0
			for t in GrandProjects.TYPES:
				var b := build(main, t, 1.0)
				if not b.is_empty():
					c += b["pos"]
					n += 1
			main.renderer.flush_build_queue(true)
			var v := (OS.get_environment("MV_VIEW") if OS.has_environment("MV_VIEW") else "200,26,1500").split(",")
			main.cam.target = c / maxf(1.0, float(n)) + Vector3(0, 40, 0)
			main.cam.yaw_deg = float(v[0])
			main.cam.pitch_deg = float(v[1])
			main.cam.distance = float(v[2])
			main._speed_mult = 0.0

		"--preset=city":
			_light(main)
			main.cam.set_downtown_view()
			if OS.has_environment("MV_VIEW"):
				var v := OS.get_environment("MV_VIEW").split(",")
				var x := TerrainField.WORLD_CENTER + float(v[0])
				var z := TerrainField.WORLD_CENTER + float(v[1])
				main.cam.target = Vector3(x, TerrainField.sample_height(x, z), z)
				main.cam.yaw_deg = float(v[2])
				main.cam.pitch_deg = float(v[3])
				main.cam.distance = float(v[4])

		"--preset=news":
			main.cam.set_downtown_view()
			for i in range(int(CitySimulation.DAY_SECONDS * 3.0)):
				main.sim.step_frame(1.0, 1.0)
			if not main.hud.feed.list.visible:
				main.hud.feed.toggle()

static func _light(main: Node3D) -> void:
	main.fx.month_shown = int(OS.get_environment("MV_MONTH"))
	if OS.has_environment("MV_GLOW"):
		(CityGrowth.data(main.sim)["have"] as Array).append("culture3")
		CityGrowth.refresh(main.sim)
	match OS.get_environment("MV_LIGHT"):
		"night": main._light_mode = main.LightPreset.NIGHT
		"sunset": main._light_mode = main.LightPreset.SUNSET
	main._apply_lighting()

# Puts a project on the first free site around the centre, at the given stage of construction
static func build(main: Node3D, btype: String, progress: float = 1.0) -> Dictionary:
	var sim: CitySimulation = main.sim
	sim.state["unlock_all"] = true
	sim.state["treasury"] = maxi(int(sim.state["treasury"]), 5000000)
	var spot := free_site(sim, btype)
	if spot.is_empty():
		print("SHOT no site for ", btype)
		return {}
	var b := sim._place_building_at(btype, spot["pos"], spot["yaw"], 1, false)
	sim.level_site(b, true)
	if progress >= 1.0:
		b["status"] = "active"
		b["build_t"] = 1.0
	else:
		GrandProjects.begin(sim, b)
		var s := clampf(progress, 0.0, 0.999) * float(GrandProjects.STAGES.size())
		b["gp"]["s"] = int(s)
		b["gp"]["t"] = (s - floorf(s)) * GrandProjects.stage_len(b)
		b["gp"]["k"] = int(progress * 24.0)
	if OS.has_environment("MV_GPL"):      # extensions: 1, 2, or 1+ for "the second one is being built"
		b["gpl"] = int(OS.get_environment("MV_GPL"))
		if OS.get_environment("MV_GPL").ends_with("+"):
			b["gpx"] = {"t": 30.0, "k": 0}
	CityGrowth.refresh(sim)
	sim.building_added.emit(b)
	return b

static func free_site(sim: CitySimulation, btype: String) -> Dictionary:
	var c := Vector3(TerrainField.WORLD_CENTER, 0, TerrainField.WORLD_CENTER)
	for ring in range(0, 40):
		var r := 30.0 * float(ring)
		var steps := maxi(1, int(TAU * r / 40.0))
		for i in range(steps):
			var a := TAU * float(i) / float(steps)
			var ev := sim.evaluate_placement(btype, c + Vector3(cos(a) * r, 0, sin(a) * r), 0.0)
			if ev["valid"]:
				return ev
	return {}

# The goals window with a city that has something to show (tab 0..4), or just the card at the edge ("card")
static func goals(main: Node3D, arg: String) -> void:
	var sim: CitySimulation = main.sim
	main.cam.set_downtown_view()
	CityGrowth.data(sim)["pts"] = 5
	CityGrowth.data(sim)["have"] = ["move1", "move2", "green1", "biz1", "biz2", "biz3", "culture1"]
	CityGrowth.refresh(sim)
	var aw := CityAwards.data(sim)
	aw["have"] = ["neighbors", "town", "cityhood", "big", "rich", "planner"]
	for i in range(5):
		(aw["reports"] as Array).append({"day": 12 * (i + 1), "date": "%d년 %s" % [2026 + (i + 1) / 4, ["봄", "여름", "가을", "겨울"][(i + 1) % 4]],
			"sc": [55.0 + i * 6, 60.0 + i * 5, 58.0 + i * 3, 50.0 + i * 8, 62.0 + i * 4, 70.0 - i * 3], "avg": 59.0 + i * 5.2, "pop": 9000 + i * 3500})
	aw["rep_day"] = maxi(1, int(sim.state["day"]) - 4)
	aw["t0"] = 1
	sim.state["unlock_all"] = true
	var kind := arg.trim_prefix("--preset=goals")
	if OS.get_environment("MV_GRAND") != "":
		var gp := OS.get_environment("MV_GRAND").split(":")
		var g := build(main, gp[0], float(gp[1]) if gp.size() > 1 else 1.0)
		main.hud.goals._gp_sel = str(g.get("type", "gp_wheel"))
	main.hud.goals._next_scan = 0
	if OS.has_environment("MV_POL"):
		_politics(sim, OS.get_environment("MV_POL"))
	if kind.is_valid_int():
		main.hud.goals.open(int(kind))
	elif kind == "banner":
		main.hud.goals.banner("trophy", GoalsUI.GOLD, "", "업적 달성 · 스카이라인", "80m 넘는 건물 10동  ·  발전 점수 +1", {"goals": 2})
	main.hud.refresh_telemetry(sim)

# MV_POL=first (pledges to choose), vote (before an election), term (pledges to keep), joint (after a lost one)
static func _politics(sim: CitySimulation, how: String) -> void:
	CityPolitics.on_day(sim)
	var d := CityPolitics.data(sim)
	if how == "vote":
		sim.state["day"] = int(d["vote"]) - 3
		CityPolitics.on_day(sim)
	for i in [0, 3, 4]:
		CityPolitics.toggle(sim, i)
	if how in ["term", "joint"]:
		CityPolitics.confirm(sim)
		d["pledges"][0]["kept"] = true
		d["hist"] = [{"year": 2026, "share": 56.2, "win": true, "rival": "한가람", "kept": 2, "of": 3}, {"year": 2027, "share": 47.9, "win": false, "rival": "서다온", "kept": 0, "of": 3}]
	if how == "joint":
		d["joint"] = true
		(d["pledges"] as Array).append({"m": "flow", "target": 94.0, "from": 80.0, "lv": 1, "kept": false, "rival": true})

static func title(main: Node3D, arg: String) -> void:
	if arg == "--preset=newcard":
		main.hud.council.start.open_page("new")
		return
	main._show_title()
	main.hud.council.start.still = true
	main.hud.council.start.tick(0.0, main.cam)
	var p := arg.trim_prefix("--preset=title")
	if p != "":
		main.hud.council.start.show_page(p)

# MV_FILM=<film>  MV_HOUR=<h>  MV_SEASON=<n>  MV_SKY=<n>  MV_FX=fireworks|launch[:seconds]
static func photo(main: Node3D) -> void:
	main.photo.open()
	if OS.has_environment("MV_FILM"):
		main.photo.set_film(OS.get_environment("MV_FILM"))
	if OS.has_environment("MV_HOUR"):
		main.photo._hour_sl.value = float(OS.get_environment("MV_HOUR"))
	main.photo._season = int(OS.get_environment("MV_SEASON"))
	main.photo._sky = int(OS.get_environment("MV_SKY"))
	main.photo._ratio = int(OS.get_environment("MV_RATIO"))
	main.photo._apply_air()

static func effect(main: Node3D, what: String) -> void:
	var kind := what.get_slice(":", 0)
	var secs := float(what.get_slice(":", 1)) if what.contains(":") else 4.0
	var fx: CityFX = main.fx
	match kind:
		"fireworks", "":
			fx.celebrate(main.cam.target, 60.0, 110.0, 130.0)
			main._light_mode = 2
			main._apply_lighting()
		"launch":
			var b := build(main, "gp_space")
			main.renderer.flush_build_queue(true)
			fx.launch(b)
			main.cam.target = b["pos"] + Vector3(0, 70, 0)
			main.cam.yaw_deg = rad_to_deg(float(b["yaw"])) + 25.0
			main.cam.pitch_deg = 10.0
			main.cam.distance = 620.0
			main.cam.snap_immediately()
			main._speed_mult = 0.0
	var t := 0.0
	while t < secs:
		fx._update_fireworks(0.05)
		fx._update_launches(0.05)
		fx._update_puffs(0.05)
		t += 0.05
	fx.hold = true
