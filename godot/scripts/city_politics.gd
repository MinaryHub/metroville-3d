class_name CityPolitics
extends RefCounted

# 시장 선거와 공약. Every June the city votes. Before that the mayor chooses up to three pledges for the coming year:
# ambitious ones win votes at once and give more development points when they are kept, but cost votes when they are
# not. The rival is made up and picks on the weakest field of the report card. A lost election does not end the game:
# for a year the city hall is shared (공동 시정), with one of the rival's pledges on top and dearer administration.
# Everything lives in CitySimulation.state["politics"]; cities from before there were elections simply start now.

const ELECTION_MONTH := 6
const CAMPAIGN_DAYS := 4             # the pledges can be chosen this long before the vote
const FIRST_POP := 800               # the first pledges
const VOTE_POP := 2500               # smaller towns do not vote yet
const MAX_PLEDGES := 3
const LV_NAMES := ["쉬움", "보통", "도전"]
const LV_POINTS: Array[int] = [1, 2, 3]
const HOPE: Array[float] = [2.0, 3.0, 5.0]        # what a new pledge brings on election day
const KEPT: Array[float] = [3.0, 5.0, 8.0]
const BROKEN: Array[float] = [4.0, 6.0, 8.0]
const WIN_POINTS := 2
const JOINT_ADMIN := 0.15            # dearer administration while the city hall is shared
const TERM_POWER := 5.5              # what the rival gains with every term in a row (people want a change),
const TERM_MAX := 27.5               # up to this

# metric: [icon, op, text, unit]; the numbers come from CityAwards.metric and CityCouncil.metric
const KINDS := {
	"happy": ["happy", ">=", "시민 행복도 %s 달성", "%"],
	"flow": ["traffic", ">=", "교통 소통률 %s 달성", "%"],
	"transit": ["bus", ">=", "대중교통 분담률 %s 달성", "%"],
	"pm": ["park", "<=", "연평균 초미세먼지 %s 이하로", "㎍"],
	"unemp": ["office", "<=", "실업률 %s 이하로", "%"],
	"pop": ["person", ">=", "인구 %s 돌파", "명"],
	"jobs": ["ind", ">=", "일자리 %s 만들기", "개"],
	"parks": ["park", ">=", "공원·녹지 시설 %s으로 늘리기", "곳"],
	"unc_fire": ["fire", "<=", "소방 사각지대 %s 이하로", "%"],
	"unc_health": ["health", "<=", "의료 사각지대 %s 이하로", "%"],
	"unc_police": ["police", "<=", "치안 사각지대 %s 이하로", "%"],
	"degree": ["edu", ">=", "대학 졸업 인구 %s 달성", "%"],
	"grand": ["crane", ">=", "국책 사업 %s 완공", "곳"],
	"poll": ["ind", "<=", "공장 오염에 시달리는 집 %s 이하로", "%"],
	"tourism": ["landmark", ">=", "관광 수입 하루 ₩%s 달성", ""],
}
const PM_YEAR := 25.7                # mean of CitySimulation.PM_BASE
const RIVALS := ["한가람", "오누리", "남해솔", "서다온", "임하람", "윤슬빛", "도담희", "강마루"]
# What the rival attacks, in the order of CityAwards.FIELDS
const ATTACKS := ["시 살림이 새고 있습니다", "출퇴근 지옥을 끝내겠습니다", "숨 쉴 수 있는 도시를 만들겠습니다", "안전한 밤거리를 돌려드리겠습니다", "시민이 웃는 도시를 만들겠습니다", "멈춰 선 도시를 다시 뛰게 하겠습니다"]

static func init_state(st: Dictionary) -> void:
	st["politics"] = {"on": true, "pledges": [], "offer": [], "pick": [], "why": "", "vote": 0, "won": 0, "lost": 0, "streak": 0, "joint": false,
		"rival": "", "rv_pct": 0.0, "hist": [], "kept_all": 0, "base": {}}

static func data(sim: CitySimulation) -> Dictionary:
	if not sim.state.has("politics"):
		init_state(sim.state)
	return sim.state["politics"]

# Scenarios, the daily challenge and creative cities have goals of their own
static func allowed(sim: CitySimulation) -> bool:
	return str(sim.state.get("scenario", "")) == "" and bool(sim.state.get("council", true)) and not GameModes.creative(sim)

static func active(sim: CitySimulation) -> bool:
	return allowed(sim) and bool(data(sim)["on"])

static func set_on(sim: CitySimulation, on: bool) -> void:
	var d := data(sim)
	d["on"] = on
	if not on:
		d["offer"] = []
		d["pick"] = []
		d["why"] = ""
		d["joint"] = false
	CityGrowth.refresh(sim)
	sim.growth_changed.emit()

# The first day of the next June (strictly after today)
static func next_vote(sim: CitySimulation) -> int:
	var day := int(sim.state["day"])
	var per_year := CitySimulation.DAYS_PER_YEAR
	var at := (ELECTION_MONTH - 1) * CitySimulation.DAYS_PER_MONTH + 1
	var d := day - (day - 1) % per_year - 1 + at
	return d if d > day else d + per_year

static func days_to_vote(sim: CitySimulation) -> int:
	return maxi(0, int(data(sim)["vote"]) - int(sim.state["day"]))

static func choosing(sim: CitySimulation) -> bool:
	return active(sim) and not (data(sim)["offer"] as Array).is_empty()

# ---------------------------------------------------------------------------
# Pledges
# ---------------------------------------------------------------------------
static func metric(sim: CitySimulation, m: String) -> float:
	match m:
		"unc_fire", "unc_health", "unc_police": return CityCouncil.metric(sim, m)
		"poll": return float(sim.state.get("poll_homes", 0.0)) * 100.0
		"pm":      # without the seasons and the dust storms: what the city itself can change
			var ev := float(sim.state["pm_event"]) if int(sim.state["pm_event_days"]) > 0 else 0.0
			return maxf(4.0, float(sim.state["pm25"]) - float(CitySimulation.PM_BASE[sim.month() - 1]) - ev + PM_YEAR)
	return CityAwards.metric(sim, m)

static func amount(m: String, v: float) -> String:
	return CitySimulation._fmt(int(round(v))) + str(KINDS[m][3])

static func text(p: Dictionary) -> String:
	return str(KINDS[p["m"]][2]) % amount(p["m"], float(p["target"]))

static func reached(sim: CitySimulation, p: Dictionary) -> bool:
	var v := metric(sim, p["m"])
	return v >= float(p["target"]) - 0.01 if KINDS[p["m"]][1] == ">=" else v <= float(p["target"]) + 0.01

# 0..1 of the way from where the city stood when the pledge was made
static func progress(sim: CitySimulation, p: Dictionary) -> float:
	if bool(p.get("kept", false)):
		return 1.0
	var from := float(p.get("from", 0.0))
	return clampf((metric(sim, p["m"]) - from) / (float(p["target"]) - from), 0.0, 1.0) if absf(float(p["target"]) - from) > 0.01 else 1.0

# metric -> the three targets, easiest first; only where the city has something left to do
static func goals(sim: CitySimulation) -> Dictionary:
	var st := sim.state
	var pop := float(st["population"])
	var out := {}
	var up := func(m: String, steps: Array, top: float) -> void:
		var v := metric(sim, m)
		if v + float(steps[0]) <= top:
			out[m] = steps.map(func(s): return minf(top, ceilf(v + float(s))))
	var down := func(m: String, ratios: Array, least: float) -> void:
		var v := metric(sim, m)
		if v >= least:
			out[m] = ratios.map(func(r): return maxf(1.0, floorf(v * float(r))))
	up.call("happy", [3.0, 6.0, 10.0], 88.0)
	if pop > 1500.0:
		up.call("flow", [3.0, 6.0, 9.0], 95.0)
	if pop > 2500.0 and sim.is_unlocked_ms(CitySimulation.BUS_MS):
		up.call("transit", [4.0, 8.0, 13.0], 55.0)
	if pop > 3000.0:
		down.call("pm", [0.9, 0.8, 0.68], 16.0)
		down.call("poll", [0.7, 0.45, 0.2], 6.0)
	if pop > 1000.0:
		down.call("unemp", [0.75, 0.55, 0.4], 6.0)
	for e in [["unc_fire", "fire"], ["unc_health", "hospital"], ["unc_police", "police"]]:
		if sim.is_building_unlocked(e[1]):
			down.call(e[0], [0.7, 0.45, 0.25], 14.0)
	var rounded := func(v: float) -> float:
		var unit := 50.0 if v < 3000.0 else (100.0 if v < 20000.0 else 500.0)
		return ceilf(v / unit) * unit
	var room := clampf(1.0 - pop / 120000.0, 0.3, 1.0)      # a metropolis no longer doubles in a year
	var small := 1.9 if pop < 3000.0 else (1.3 if pop < 10000.0 else 1.0)
	out["pop"] = [0.16, 0.32, 0.55].map(func(r): return rounded.call(pop * (1.0 + float(r) * room * small)))
	out["jobs"] = [0.18, 0.36, 0.60].map(func(r): return rounded.call(maxf(200.0, float(st["total_jobs"])) * (1.0 + float(r) * room * small)))
	var pk := metric(sim, "parks")
	out["parks"] = [pk + 2.0, pk + 4.0, pk + 7.0]
	if pop > 4000.0 and metric(sim, "degree") > 2.0:
		up.call("degree", [2.0, 4.0, 7.0], 45.0)
	var tour := metric(sim, "tourism")
	if tour > 900.0:
		out["tourism"] = [1.25, 1.55, 2.0].map(func(r): return ceilf(tour * float(r) / 100.0) * 100.0)
	return out

# Six pledges to choose from, two of each kind of difficulty, all about different things. The same city gets the same
# offer on the same day.
static func make_offer(sim: CitySimulation) -> Array:
	var g := goals(sim)
	var r := RandomNumberGenerator.new()
	r.seed = hash("politics-%d-%d" % [int(sim.state["sim_seed"]), int(sim.state["day"])])
	var last: Array = (data(sim)["pledges"] as Array).map(func(p): return p["m"])
	var keys := g.keys()
	# where the city hurts most comes up first, then the rest in a random order; what was just pledged comes last
	var weak: String = ["", "flow", "pm", "unc_fire", "happy", "pop"][CityAwards.weakest(CityAwards.scores(sim))]
	var score := {}
	for k in keys:
		score[k] = r.randf() + (0.8 if k == weak or (weak == "pm" and k == "poll") else 0.0) - (0.7 if last.has(k) else 0.0)
	keys.sort_custom(func(a, b): return float(score[a]) > float(score[b]))
	var out: Array = []
	var grand_ok := false
	for t in GrandProjects.TYPES:
		if sim.is_building_unlocked(t) and GrandProjects.site(sim, t).is_empty():
			grand_ok = true
	if grand_ok and int(sim.state["population"]) > 6000:
		var n := GrandProjects.metric(sim, "grand")
		out.append({"m": "grand", "target": n + 1.0, "from": n, "lv": 2})
	for k in keys:
		if out.size() >= 6:
			break
		var lv: int = [2, 1, 0, 1, 2, 0][out.size()]
		out.append({"m": k, "target": float(g[k][lv]), "from": metric(sim, k), "lv": lv})
	out.sort_custom(func(a, b): return int(a["lv"]) < int(b["lv"]))
	return out

static func toggle(sim: CitySimulation, i: int) -> bool:
	var d := data(sim)
	if i < 0 or i >= (d["offer"] as Array).size():
		return false
	var pick: Array = (d["pick"] as Array).map(func(v): return int(v))      # (a loaded city knows only decimals)
	d["pick"] = pick
	if pick.has(i):
		pick.erase(i)
	elif pick.size() < MAX_PLEDGES:
		pick.append(i)
	else:
		return false
	return true

static func picked(sim: CitySimulation, i: int) -> bool:
	return (data(sim)["pick"] as Array).any(func(v): return int(v) == i)

# The first pledges count from now on; during a campaign they are only promised here and start with the new term
static func confirm(sim: CitySimulation) -> String:
	var d := data(sim)
	if (d["pick"] as Array).is_empty():
		return "공약을 하나 이상 고르세요"
	if str(d["why"]) == "vote":
		d["ready"] = true
		sim.push_news("선거 공약을 발표했습니다: %s" % ", ".join((d["pick"] as Array).map(func(i): return text(d["offer"][int(i)]))), sim.state["event_pos"], -1, "info")
	else:
		_take_up(sim)
	sim.growth_changed.emit()
	return ""

static func _take_up(sim: CitySimulation) -> void:
	var d := data(sim)
	var out: Array = []
	for i in d["pick"]:
		var p: Dictionary = (d["offer"][int(i)] as Dictionary).duplicate()
		p["from"] = metric(sim, p["m"])
		p["kept"] = false
		out.append(p)
	d["pledges"] = out
	d["offer"] = []
	d["pick"] = []
	d["why"] = ""
	d.erase("ready")
	if not out.is_empty():
		sim.push_news("시장 공약 %d건이 확정되었습니다. 다음 선거까지 %d일" % [out.size(), days_to_vote(sim)], sim.state["event_pos"], -1, "info")

static func check(sim: CitySimulation) -> void:
	for p in data(sim)["pledges"]:
		if not bool(p.get("kept", false)) and reached(sim, p):
			p["kept"] = true
			data(sim)["kept_all"] = int(data(sim).get("kept_all", 0)) + 1
			CityAwards.count(sim, "pledges")
			CityCouncil.add_mod(sim, "happy", 0.01, 8, "공약 이행")
			sim.push_news("공약을 지켰습니다: %s" % text(p), sim.state["event_pos"], -1, "milestone")
			CityGrowth.grant(sim, LV_POINTS[int(p["lv"])], "공약 이행")
			sim.pledge_kept.emit(p)

# ---------------------------------------------------------------------------
# The vote
# ---------------------------------------------------------------------------
# [[text, points]...]: adds up to the approval of the mayor
static func reasons(sim: CitySimulation) -> Array:
	var st := sim.state
	var d := data(sim)
	var out: Array = [["기본 지지층", 34.0]]
	var hp := float(st["happiness"]) * 100.0
	out.append(["시민 행복도 %d%%" % int(round(hp)), clampf((hp - 50.0) * 0.85, -22.0, 24.0)])
	if int(st["treasury"]) < 0:
		out.append(["시 금고가 비었습니다", -10.0])
	else:
		out.append(["살림이 흑자입니다", 4.0] if int(st["daily_net"]) >= 0 else ["살림이 적자입니다", -4.0])
	var reps: Array = CityAwards.data(sim)["reports"]
	if not reps.is_empty():
		var gr := CityAwards.grade(float(reps[-1]["avg"]))
		out.append(["최근 성적표 %s" % gr, {"S": 7.0, "A": 4.0, "B": 1.0, "C": -3.0}.get(gr, -7.0)])
	for p in d["pledges"]:
		var lv := int(p["lv"])
		if bool(p.get("kept", false)):
			out.append(["지킨 공약 · %s" % text(p), KEPT[lv]])
		elif days_to_vote(sim) <= CAMPAIGN_DAYS:
			out.append(["못 지킨 공약 · %s" % text(p), -BROKEN[lv]])
	if str(d["why"]) == "vote":
		for i in d["pick"]:
			out.append(["새 공약 · %s" % text(d["offer"][int(i)]), HOPE[int(d["offer"][int(i)]["lv"])]])
	var pet := mini(5, CityAwards.counted(sim, "petitions") - int((d["base"] as Dictionary).get("petitions", 0)))
	if pet > 0:
		out.append(["올해 해결한 민원 %d건" % pet, float(pet)])
	return out

static func approval(sim: CitySimulation) -> float:
	var s := 0.0
	for r in reasons(sim):
		s += float(r[1])
	return clampf(s, 5.0, 95.0)

# The rival grows with every term the mayor has won in a row, and with the weakness of the city: the first votes are easy
# to win, later ones only with pledges that were kept. After a lost vote the count starts again.
static func rival_reasons(sim: CitySimulation) -> Array:
	var d := data(sim)
	var sc := CityAwards.scores(sim)
	var f := CityAwards.weakest(sc)
	var out: Array = [["기본 지지층", 42.0 + snappedf(float(d["rv_pct"]), 0.1)]]
	var terms := int(d.get("streak", 0))
	if terms > 0:
		out.append(["%d번 연속 당선한 시장을 바꿔 보자는 시민" % terms, minf(TERM_MAX, TERM_POWER * float(terms))])
	if float(sc[f]) < 55.0:
		out.append(["우리 도시의 약점 · %s" % CityAwards.FIELDS[f], snappedf((55.0 - float(sc[f])) * 0.12, 0.1)])
	return out

static func rival_power(sim: CitySimulation) -> float:
	var s := 0.0
	for r in rival_reasons(sim):
		s += float(r[1])
	return clampf(s, 20.0, 80.0)

# Share of the votes, 0..100
static func forecast(sim: CitySimulation) -> float:
	var me := approval(sim)
	return 100.0 * me / maxf(1.0, me + rival_power(sim))

static func attack_line(sim: CitySimulation) -> String:
	return ATTACKS[CityAwards.weakest(CityAwards.scores(sim))]

static func _new_rival(sim: CitySimulation) -> void:
	var d := data(sim)
	var r := RandomNumberGenerator.new()
	r.seed = hash("rival-%d-%d" % [int(sim.state["sim_seed"]), int(d["vote"])])
	var names := RIVALS.duplicate()
	names.erase(str(d["rival"]))
	d["rival"] = names[r.randi_range(0, names.size() - 1)]
	d["rv_pct"] = r.randf_range(-4.0, 4.0)

static func _vote(sim: CitySimulation) -> void:
	var d := data(sim)
	var share := snappedf(forecast(sim), 0.1)
	var win := share >= 50.0
	var kept := 0
	for p in d["pledges"]:
		kept += int(bool(p.get("kept", false)))
	var rec := {"year": sim.year(), "share": share, "win": win, "rival": d["rival"], "kept": kept, "of": (d["pledges"] as Array).size()}
	(d["hist"] as Array).append(rec)
	if (d["hist"] as Array).size() > 12:
		(d["hist"] as Array).pop_front()
	d["vote"] = next_vote(sim)
	(d["base"] as Dictionary)["petitions"] = CityAwards.counted(sim, "petitions")
	d["joint"] = not win
	_take_up(sim)
	if win:
		d["won"] = int(d["won"]) + 1
		d["streak"] = int(d.get("streak", 0)) + 1
		CityAwards.count(sim, "elections")
		CityCouncil.add_mod(sim, "happy", 0.02, 6, "재선 축제")
		sim.push_news("시장 선거: 득표율 %.1f%%로 당선되었습니다! %s 후보를 눌렀습니다." % [share, rec["rival"]], sim.state["event_pos"], -1, "milestone")
		CityGrowth.grant(sim, WIN_POINTS, "시장 선거 당선")
	else:
		d["lost"] = int(d["lost"]) + 1
		d["streak"] = 0
		# one of the rival's pledges, about the field the city is weakest in
		var g := goals(sim)
		var m: String = ["pop", "flow", "pm", "unc_fire", "happy", "pop"][CityAwards.weakest(CityAwards.scores(sim))]
		if not g.has(m):
			m = "pop"
		if not (d["pledges"] as Array).any(func(p): return p["m"] == m):
			(d["pledges"] as Array).append({"m": m, "target": float(g[m][1]), "from": metric(sim, m), "lv": 1, "kept": false, "rival": true})
		sim.push_news("시장 선거: 득표율 %.1f%%로 졌습니다. 1년 동안 %s 후보와 시정을 함께 맡습니다." % [share, rec["rival"]], sim.state["event_pos"], -1, "warn")
	CityGrowth.refresh(sim)
	_new_rival(sim)
	sim.vote_held.emit(rec)

static func effects(sim: CitySimulation) -> Dictionary:
	return {"admin": JOINT_ADMIN} if sim.state.has("politics") and active(sim) and bool(data(sim)["joint"]) else {}

static func on_day(sim: CitySimulation) -> void:
	if not active(sim):
		return
	var d := data(sim)
	var pop := int(sim.state["population"])
	if int(d["vote"]) == 0 or int(d["vote"]) < int(sim.state["day"]):
		if pop < FIRST_POP:
			return
		d["vote"] = next_vote(sim)
		if days_to_vote(sim) < 16 and (d["hist"] as Array).is_empty():      # nobody votes on a mayor who has just begun
			d["vote"] = int(d["vote"]) + CitySimulation.DAYS_PER_YEAR
		_new_rival(sim)
		(d["base"] as Dictionary)["petitions"] = CityAwards.counted(sim, "petitions")
	check(sim)
	var left := days_to_vote(sim)
	if left == 0:
		if pop >= VOTE_POP:
			_vote(sim)
		else:
			d["vote"] = next_vote(sim)
	elif left <= CAMPAIGN_DAYS and pop >= VOTE_POP:
		if str(d["why"]) != "vote":
			d["why"] = "vote"
			d["pick"] = []
			d["offer"] = make_offer(sim)
			sim.push_news("시장 선거까지 %d일. %s 후보: “%s”" % [left, d["rival"], attack_line(sim)], sim.state["event_pos"], -1, "warn")
			sim.campaign_started.emit("vote")
	elif (d["pledges"] as Array).is_empty() and str(d["why"]) == "" and left > CAMPAIGN_DAYS + 6:
		d["why"] = "first"
		d["pick"] = []
		d["offer"] = make_offer(sim)
		sim.push_news("시민들이 시장의 공약을 기다립니다. 이번 임기의 목표를 골라 주세요.", sim.state["event_pos"], -1, "info")
		sim.campaign_started.emit("first")
