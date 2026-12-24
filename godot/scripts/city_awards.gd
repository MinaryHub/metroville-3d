class_name CityAwards
extends RefCounted

# 업적 · 계절 성적표 · 전국 도시 순위. Per city: what it has achieved, its seasonal report cards and its place among
# eleven made-up rival cities (state["awards"], saved with the city). Achievements also go to user://trophies.cfg, so the
# collection stays when a new city is founded. A creative city earns none of them.

const PATH := "user://trophies.cfg"
const REPORT_DAYS := 12              # one season

# id: [name, what it takes, metric, target, population needed for it to count]
const LIST := {
	"neighbors": ["첫 이웃", "인구 100명", "pop", 100.0, 0],
	"town": ["우리 동네", "인구 1,000명", "pop", 1000.0, 0],
	"cityhood": ["시 승격", "인구 6,000명", "pop", 6000.0, 0],
	"big": ["대도시의 시장", "인구 24,000명", "pop", 24000.0, 0],
	"mega": ["특례시의 꿈", "인구 100,000명", "pop", 100000.0, 0],
	"happy": ["살기 좋은 도시", "행복도 75% (인구 3,000명부터)", "happy", 75.0, 3000],
	"rich": ["넉넉한 금고", "자금 ₩500,000", "treasury", 500000.0, 0],
	"surplus": ["흑자 경영", "하루 흑자 ₩5,000", "net", 5000.0, 0],
	"air": ["맑은 하늘", "초미세먼지 14㎍/㎥ 이하 (인구 5,000명부터)", "pm", -14.0, 5000],
	"flow": ["막힘 없는 도시", "교통 소통률 93% (인구 8,000명부터)", "flow", 93.0, 8000],
	"transit": ["차 없이도 괜찮아", "대중교통 분담률 35% (인구 5,000명부터)", "transit", 35.0, 5000],
	"metro": ["지하철 시대", "역이 4곳 이상인 지하철 노선", "metro", 4.0, 0],
	"skyline": ["스카이라인", "80m 넘는 건물 10동", "towers", 10.0, 0],
	"parks": ["공원 도시", "공원·녹지 시설 12곳", "parks", 12.0, 0],
	"degree": ["배움의 도시", "대학 졸업 인구 20%", "degree", 20.0, 3000],
	"baby": ["아이 웃음소리", "합계출산율 1.20 (인구 3,000명부터)", "tfr", 1.2, 3000],
	"jobs": ["완전 고용", "실업률 2% 이하 (인구 5,000명부터)", "unemp", -2.0, 5000],
	"trade": ["수출 도시", "무역 수입 하루 ₩2,000", "trade", 2000.0, 0],
	"visitors": ["관광 도시", "관광 수입 하루 ₩3,000", "tourism", 3000.0, 0],
	"clean": ["연기 없는 전기", "모든 전력을 풍력·태양광·핵융합으로 (인구 2,000명부터)", "clean", 100.0, 2000],
	"dry": ["물난리 이겨내기", "침수 피해 없이 홍수 넘기기", "n_dry", 1.0, 0],
	"decider": ["결단의 시장", "시정 현안 8건 직접 결정", "n_issues", 8.0, 0],
	"friend": ["시민의 벗", "시민 민원 6건 해결", "n_petitions", 6.0, 0],
	"comeback": ["위기 탈출", "재정 위기에서 회복", "n_comeback", 1.0, 0],
	"debtfree": ["빚 없는 도시", "대출 2건 완전 상환", "n_loans", 2.0, 0],
	"grand": ["역사에 남을 건물", "국책 사업 1곳 완공", "grand", 1.0, 0],
	"grand3": ["세계가 주목하는 도시", "국책 사업 3곳 완공", "grand", 3.0, 0],
	"wonders": ["일곱 개의 기적", "국책 사업 7곳 모두 완공", "grand", 7.0, 0],
	"planner": ["계획이 있는 도시", "발전 계획 5개 채택", "plans", 5.0, 0],
	"onepath": ["한 우물", "발전 계획 한 분야 완성", "branch", 5.0, 0],
	"topgrade": ["올해의 도시", "성적표 종합 S", "best_report", 90.0, 0],
	"first": ["전국 1위", "전국 도시 순위 1위", "rank", -1.0, 0],
	"space": ["우주로", "로켓 3번 발사", "launches", 3.0, 0],
	"longrun": ["다섯 해의 기록", "5년 동안 시장 재임", "years", 5.0, 0],
	"winner": ["도전자", "시나리오 성공", "n_scenario", 1.0, 0],
	"photo": ["도시 사진가", "사진 모드에서 사진 저장", "n_photos", 1.0, 0],
}

const FIELDS := ["재정", "교통", "환경", "안전·복지", "생활", "성장"]
const GRADES := [[90.0, "S"], [78.0, "A"], [64.0, "B"], [48.0, "C"], [-1.0, "D"]]
const RIVALS := [["윤슬군", 300.0, 0.30], ["마루읍", 345.0, 0.34], ["소나무골시", 392.0, 0.28], ["너울항구시", 440.0, 0.36], ["솔바람시", 486.0, 0.30],
	["푸른들시", 532.0, 0.26], ["달빛고을시", 580.0, 0.30], ["별내울시", 630.0, 0.24], ["은하항시", 690.0, 0.22], ["해오름광역시", 760.0, 0.18], ["온누리특별시", 850.0, 0.12]]
const RANK_PTS := {8: 1, 5: 1, 3: 2, 1: 3}

static func init_state(st: Dictionary) -> void:
	st["awards"] = {"have": [], "cnt": {}, "reports": [], "rep_day": 0, "rep_pop": 0, "rank": 12, "best_rank": 12, "rank_hist": [], "t0": 0}

static func data(sim: CitySimulation) -> Dictionary:
	if not sim.state.has("awards"):
		init_state(sim.state)
	return sim.state["awards"]

static func count(sim: CitySimulation, key: String, n: int = 1) -> void:
	var c: Dictionary = data(sim)["cnt"]
	c[key] = int(c.get(key, 0)) + n

static func counted(sim: CitySimulation, key: String) -> int:
	return int((data(sim)["cnt"] as Dictionary).get(key, 0))

# ---------------------------------------------------------------------------
# Achievements
# ---------------------------------------------------------------------------
static func metric(sim: CitySimulation, key: String) -> float:
	var st := sim.state
	if key.begins_with("n_"):
		return float(counted(sim, key.substr(2)))
	match key:
		"pop": return float(st["population"])
		"treasury": return float(st["treasury"])
		"net": return float(st["daily_net"])
		"pm": return float(st["pm25"])
		"flow": return float(st["traffic_flow"]) * 100.0
		"tfr": return sim.fertility_tfr()
		"unemp": return float(st["unemployment"]) * 100.0
		"trade": return float(st.get("income_trade", 0))
		"launches": return float(st.get("launches", 0))
		"years": return float(in_office(sim)) / float(CitySimulation.DAYS_PER_YEAR)
		"rank": return float(data(sim)["rank"])
		"plans": return float((CityGrowth.data(sim)["have"] as Array).size())
		"metro":
			var m := 0
			for l in sim.metro_lines:
				m = maxi(m, (l["stations"] as Array).size())
			return float(m)
		"towers", "high_rise":
			if sim.buildings.size() > CitySimulation.BIG_CITY and sim.tally.has(key):
				return float(sim.tally[key])
			var n := 0
			var hh := 80.0 if key == "towers" else 40.0
			for b in sim.buildings:
				if float(b["h"]) >= hh and b["status"] == "active":
					n += 1
			return float(n)
		"schools", "jobs":
			if key == "jobs":
				return float(st["total_jobs"])
			var k := 0
			for b in sim.facilities():
				if b["type"] == "school" and b["status"] == "active":
					k += 1
			return float(k)
		"clean":
			var all := 0.0
			var good := 0.0
			for b in sim.facilities():
				var p := float(CitySimulation.BUILDING_SPECS[b["type"]].get("pow", 0.0))
				if p > 0.0 and b["status"] == "active":
					all += p
					if b["type"] in ["wind", "solar", "gp_fusion"]:
						good += p
			return 100.0 * good / all if all > 0.0 and float(st["power_prod"]) >= float(st["power_use"]) else 0.0
		"branch":
			var best := 0
			for br in CityGrowth.BRANCHES:
				var c := 0
				for i in range(5):
					if CityGrowth.has(sim, CityGrowth.node_at(br["id"], i)):
						c += 1
				best = maxi(best, c)
			return float(best)
		"best_report":
			var r := 0.0
			for e in data(sim)["reports"]:
				r = maxf(r, float(e["avg"]))
			return r
	return GrandProjects.metric(sim, key)

# [value, target, reached]; a negative target means "at most"
static func progress(sim: CitySimulation, id: String) -> Array:
	var a: Array = LIST[id]
	var v := metric(sim, a[2])
	var goal: float = a[3]
	var ok: bool = v >= goal if goal >= 0.0 else v <= -goal
	return [v, absf(goal), ok and int(sim.state["population"]) >= int(a[4])]

static func check(sim: CitySimulation) -> void:
	if GameModes.creative(sim):
		return
	var have: Array = data(sim)["have"]
	for id in LIST.keys():
		if have.has(id) or not bool(progress(sim, id)[2]):
			continue
		have.append(id)
		var fresh := not trophies().has(id)
		if fresh:
			_store_trophy(id)
		sim.push_news("업적 달성: %s — %s" % [LIST[id][0], LIST[id][1]], sim.state["event_pos"], -1, "milestone")
		CityGrowth.grant(sim, 1, "업적 '%s'" % LIST[id][0])
		sim.award_won.emit(id, fresh)

# A city that was already there (the example city, a real one, a scenario): what it has reached on the first day is
# not the player's doing, so it counts as done without points, news or a place in the collection
static func _inherit(sim: CitySimulation) -> void:
	var d := data(sim)
	for id in LIST.keys():
		if not (d["have"] as Array).has(id) and bool(progress(sim, id)[2]):
			(d["have"] as Array).append(id)
	var list := ranking(sim)
	for i in range(list.size()):
		if bool(list[i][2]):
			d["rank"] = i + 1
			d["best_rank"] = i + 1

# Collected over all cities: id -> date
static var _troph := {}
static var _troph_read := false

static func trophies() -> Dictionary:
	if not _troph_read:
		_troph_read = true
		var cfg := ConfigFile.new()
		if cfg.load(PATH) == OK and cfg.has_section("have"):
			for k in cfg.get_section_keys("have"):
				_troph[k] = str(cfg.get_value("have", k, ""))
	return _troph

static func _store_trophy(id: String) -> void:
	trophies()[id] = GameModes.today()
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	cfg.set_value("have", id, _troph[id])
	cfg.save(PATH)

# ---------------------------------------------------------------------------
# Seasonal report card
# ---------------------------------------------------------------------------
static func grade(score: float) -> String:
	for g in GRADES:
		if score >= float(g[0]):
			return g[1]
	return "D"

# Scores 0..100 in the order of FIELDS
static func scores(sim: CitySimulation) -> Array:
	var st := sim.state
	var income := maxf(1.0, float(st["daily_income"]))
	var fin := 58.0 + 130.0 * clampf(float(st["daily_net"]) / income, -0.5, 0.35) + (8.0 if int(st["treasury"]) > 60000 else 0.0)
	if int(st["treasury"]) < 0:
		fin = minf(fin, 40.0)
	var traf := clampf((float(st["traffic_flow"]) - 0.55) / 0.42, 0.0, 1.0) * 78.0 + minf(float(st["transit_share"]) * 100.0, 40.0) * 0.55
	var env := 112.0 - float(st["pm25"]) * 1.35 - (1.0 - float(st["garbage_ratio"])) * 45.0 - float(st["sewage_untreated"]) * 30.0
	var safe := 100.0 * (1.0 - (float(st["unc_fire"]) + float(st["unc_health"]) + float(st["unc_police"])) / 3.0)
	var life := clampf((float(st["happiness"]) - 0.30) / 0.45, 0.0, 1.0) * 100.0
	var pop := float(st["population"])
	var was := float(data(sim)["rep_pop"])
	var grown := (pop - was) / maxf(was, 400.0) * 100.0
	var grow := 52.0 + grown * (1.6 if pop < 20000.0 else 3.2)
	var out: Array = []
	for v in [fin, traf, env, safe, life, grow]:
		out.append(snappedf(clampf(v, 0.0, 100.0), 0.1))
	return out

static func average(sc: Array) -> float:
	var s := 0.0
	for v in sc:
		s += float(v)
	return s / maxf(1.0, float(sc.size()))

static func _report(sim: CitySimulation) -> void:
	var d := data(sim)
	var sc := scores(sim)
	var avg := average(sc)
	var g := grade(avg)
	d["rep_day"] = int(sim.state["day"])
	d["rep_pop"] = int(sim.state["population"])
	var rep := {"day": int(sim.state["day"]), "date": "%d년 %s" % [sim.year(), CitySimulation.SEASON_NAMES[sim.month() - 1]], "sc": sc, "avg": snappedf(avg, 0.1), "pop": int(sim.state["population"])}
	(d["reports"] as Array).append(rep)
	if (d["reports"] as Array).size() > 16:
		(d["reports"] as Array).pop_front()
	var pts: int = {"S": 3, "A": 2, "B": 1}.get(g, 0)
	sim.push_news("%s 성적표: 종합 %s (%d점)%s" % [rep["date"], g, int(round(avg)), " · 가장 약한 분야는 %s" % FIELDS[weakest(sc)] if avg < 90.0 else ""], sim.state["event_pos"], -1, "milestone" if pts > 0 else "warn")
	CityGrowth.grant(sim, pts, "성적표 %s" % g)
	sim.report_ready.emit(rep)

static func weakest(sc: Array) -> int:
	var k := 0
	for i in range(sc.size()):
		if float(sc[i]) < float(sc[k]):
			k = i
	return k

# ---------------------------------------------------------------------------
# 전국 도시 순위 (made-up rivals)
# ---------------------------------------------------------------------------
static func index_of(sim: CitySimulation) -> float:
	var pop := maxf(0.0, float(sim.state["population"]))
	var size := 600.0 * clampf(log(1.0 + pop / 500.0) / log(401.0), 0.0, 1.15)
	return size + 4.0 * average(scores(sim)) + 14.0 * float(GrandProjects.finished(sim))

# Days since the player took over this city
static func in_office(sim: CitySimulation) -> int:
	var t0 := int(data(sim).get("t0", 0))
	return maxi(0, int(sim.state["day"]) - t0) if t0 > 0 else 0

# [[name, index, is_player]...] from the top
static func ranking(sim: CitySimulation) -> Array:
	var days := float(in_office(sim))
	var out: Array = []
	for i in range(RIVALS.size()):
		var r: Array = RIVALS[i]
		var wob := sin(days * (0.09 + 0.013 * float(i)) + float(i) * 1.7) * 9.0
		out.append([r[0], float(r[1]) + minf(days, 480.0) * float(r[2]) + wob, false])
	out.append([str(sim.state["city_name"]), index_of(sim), true])
	out.sort_custom(func(a, b): return float(a[1]) > float(b[1]))
	return out

static func _rank_day(sim: CitySimulation) -> void:
	var d := data(sim)
	var list := ranking(sim)
	var at := list.size()
	for i in range(list.size()):
		if bool(list[i][2]):
			at = i + 1
	var was := int(d["rank"])
	d["rank"] = at
	(d["rank_hist"] as Array).append(at)
	if (d["rank_hist"] as Array).size() > 40:
		(d["rank_hist"] as Array).pop_front()
	if at < int(d["best_rank"]):
		for k in RANK_PTS.keys():
			if at <= int(k) and int(d["best_rank"]) > int(k):
				CityGrowth.grant(sim, int(RANK_PTS[k]), "전국 %d위" % int(k))
		d["best_rank"] = at
		sim.push_news("전국 도시 순위 %d위! %s 앞질렀습니다." % [at, Josa.on(list[at][0] if at < list.size() else "이웃 도시", "을/를")], sim.state["event_pos"], -1, "milestone")
	elif at > was and at <= 5:
		sim.push_news("전국 도시 순위가 %d위로 내려갔습니다." % at, sim.state["event_pos"], -1, "warn")

# ---------------------------------------------------------------------------
static func on_day(sim: CitySimulation) -> void:
	var d := data(sim)
	if int(d["rep_day"]) == 0:   # a new city: the first card comes a season later
		d["t0"] = int(sim.state["day"])
		d["rep_day"] = int(sim.state["day"])
		d["rep_pop"] = int(sim.state["population"])
		d["rank"] = 12
		d["best_rank"] = 12
		if str(sim.state.get("mode", "new")) != "new":
			_inherit(sim)
	if int(sim.state["population"]) >= 200:
		_rank_day(sim)
		if int(sim.state["day"]) - int(d["rep_day"]) >= REPORT_DAYS:
			_report(sim)
	check(sim)
