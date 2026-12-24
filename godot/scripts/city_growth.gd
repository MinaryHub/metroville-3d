class_name CityGrowth
extends RefCounted

# 도시 발전 계획: a tree of 25 lasting improvements in five fields. Points come from what the city achieves (등급 상승,
# 시정 현안·민원 해결, 업적, 좋은 성적표, 국책 사업) and each step changes the simulation for good. The points and the
# choices live in CitySimulation.state["growth"], the summed effects in CitySimulation.perks.

const BRANCHES := [
	{"id": "move", "name": "교통", "icon": "traffic", "color": Color(0.36, 0.68, 1.0)},
	{"id": "green", "name": "환경", "icon": "park", "color": Color(0.40, 0.84, 0.46)},
	{"id": "biz", "name": "경제", "icon": "money", "color": Color(1.0, 0.78, 0.30)},
	{"id": "life", "name": "주거·복지", "icon": "happy", "color": Color(1.0, 0.56, 0.62)},
	{"id": "culture", "name": "문화·관광", "icon": "landmark", "color": Color(0.76, 0.60, 1.0)},
]

# id: [branch, step 0..4, cost, name, what it does, {effect: amount}]
const NODES := {
	"move1": ["move", 0, 1, "신호 연동", "도로 용량 +8%", {"road_cap": 0.08}],
	"move2": ["move", 1, 2, "환승 할인", "대중교통 이용률 +4%p", {"transit": 0.04}],
	"move3": ["move", 2, 3, "간선망 정비", "도로 용량 +10% · 도로 유지비 -10%", {"road_cap": 0.10, "road_up": -0.10}],
	"move4": ["move", 3, 4, "역세권 고밀 개발", "역세권 건물이 더 높이 올라갑니다 (용적률 +15%p)", {"tod": 0.15}],
	"move5": ["move", 4, 5, "자율주행 교통망", "도로 용량 +15% · 대중교통 이용률 +4%p", {"road_cap": 0.15, "transit": 0.04}],
	"green1": ["green", 0, 1, "분리배출 문화", "쓰레기 발생 -12%", {"garbage": -0.12}],
	"green2": ["green", 1, 2, "가로수 백만 그루", "초미세먼지 -3 · 행복도 +1%", {"pm": -3.0, "happy": 0.01}],
	"green3": ["green", 2, 3, "신재생 확대", "풍력·태양광 발전량 +30%", {"clean": 0.30}],
	"green4": ["green", 3, 4, "빗물 스펀지 도시", "홍수 수위 -35% · 상수도 공급 +10%", {"flood": -0.35, "water": 0.10}],
	"green5": ["green", 4, 5, "탄소중립 도시", "초미세먼지 -6 · 쓰레기 -10% · 관광 수입 +10%", {"pm": -6.0, "garbage": -0.10, "tourism": 0.10}],
	"biz1": ["biz", 0, 1, "창업 지원 센터", "상업·업무 수요 +5%", {"dem_c": 0.05, "dem_o": 0.05}],
	"biz2": ["biz", 1, 2, "행정 효율화", "행정비 -12%", {"admin": -0.12}],
	"biz3": ["biz", 2, 3, "산업 클러스터", "산업 수요 +8% · 산업 세수 +10%", {"dem_i": 0.08, "tax_ind": 0.10}],
	"biz4": ["biz", 3, 4, "금융 허브", "대출 상환 부담 -25% · 업무 세수 +12%", {"loan": -0.25, "tax_off": 0.12}],
	"biz5": ["biz", 4, 5, "글로벌 본사 유치", "모든 세수 +6% · 업무 수요 +10%", {"tax": 0.06, "dem_o": 0.10}],
	"life1": ["life", 0, 1, "찾아가는 복지", "행복도 +1.5%", {"happy": 0.015}],
	"life2": ["life", 1, 2, "공공시설 표준화", "공공시설 유지비 -10%", {"svc_up": -0.10}],
	"life3": ["life", 2, 3, "공공 보육", "출산율 +20% · 주거 수요 +5%", {"fert": 0.20, "dem_r": 0.05}],
	"life4": ["life", 3, 4, "광역 출동 체계", "모든 공공 서비스 반경 +12%", {"reach": 0.12}],
	"life5": ["life", 4, 5, "15분 도시", "행복도 +3% · 서비스 반경 +10%", {"happy": 0.03, "reach": 0.10}],
	"culture1": ["culture", 0, 1, "거리 축제", "관광 수입 +10% · 상업 수요 +3%", {"tourism": 0.10, "dem_c": 0.03}],
	"culture2": ["culture", 1, 2, "정원 도시", "행복도 +1% · 주거 수요 +3%", {"happy": 0.01, "dem_r": 0.03}],
	"culture3": ["culture", 2, 3, "야간 경관 조명", "고층 건물에 경관 조명 · 관광 수입 +10% · 행복도 +1%", {"tourism": 0.10, "happy": 0.01, "glow": 1.0}],
	"culture4": ["culture", 3, 4, "명문 학군", "학군 점수 +10% · 업무 수요 +4%", {"school": 0.10, "dem_o": 0.04}],
	"culture5": ["culture", 4, 5, "세계 문화 도시", "관광 수입 +20% · 행복도 +2%", {"tourism": 0.20, "happy": 0.02}],
}

const MILESTONE_PTS := 2
# Running a plan costs money every day: ₩ per 1,000 citizens, by step
const RUN_COST: Array[float] = [4.0, 7.0, 11.0, 17.0, 25.0]

static func init_state(st: Dictionary) -> void:
	st["growth"] = {"pts": 0, "earned": 0, "have": [], "ms": 0}

static func data(sim: CitySimulation) -> Dictionary:
	if not sim.state.has("growth"):
		init_state(sim.state)
	return sim.state["growth"]

# ₩ per day for one step in this city, and for everything adopted
static func run_cost(sim: CitySimulation, id: String) -> int:
	return int(round(RUN_COST[int(NODES[id][1])] * float(sim.state["population"]) / 1000.0))

static func upkeep(sim: CitySimulation) -> int:
	var k := 0.0
	for id in data(sim)["have"]:
		if NODES.has(id):
			k += RUN_COST[int(NODES[id][1])]
	return int(round(k * float(sim.state["population"]) / 1000.0))

static func points(sim: CitySimulation) -> int:
	return int(data(sim)["pts"])

static func has(sim: CitySimulation, id: String) -> bool:
	return (data(sim)["have"] as Array).has(id)

static func node_at(branch: String, step: int) -> String:
	return branch + str(step + 1)

# "" when it can be adopted now, otherwise the reason
static func why_not(sim: CitySimulation, id: String) -> String:
	if not NODES.has(id):
		return "없는 항목입니다"
	var n: Array = NODES[id]
	if has(sim, id):
		return "이미 채택했습니다"
	if int(n[1]) > 0:
		var prev := node_at(n[0], int(n[1]) - 1)
		if not has(sim, prev):
			return "먼저 '%s'%s 채택하세요" % [NODES[prev][3], Josa.pick(NODES[prev][3], "을/를")]
	if points(sim) < int(n[2]):
		return "발전 점수가 %d점 부족합니다" % (int(n[2]) - points(sim))
	return ""

static func adopt(sim: CitySimulation, id: String) -> String:
	var why := why_not(sim, id)
	if why != "":
		return why
	var d := data(sim)
	d["pts"] = int(d["pts"]) - int(NODES[id][2])
	(d["have"] as Array).append(id)
	refresh(sim)
	sim.push_news("발전 계획 '%s'%s 시행됩니다. %s" % [NODES[id][3], Josa.pick(NODES[id][3], "이/가"), NODES[id][4]], sim.state["event_pos"], -1, "milestone")
	sim.growth_changed.emit()
	return ""

static func grant(sim: CitySimulation, n: int, why: String) -> void:
	if n <= 0:
		return
	var d := data(sim)
	d["pts"] = int(d["pts"]) + n
	d["earned"] = int(d["earned"]) + n
	if not sim.quiet:
		sim.notify.emit("발전 점수 +%d — %s" % [n, why], "milestone")
	sim.growth_changed.emit()

# Points for the grades reached so far (also for saves from before there were points)
static func sync_milestones(sim: CitySimulation) -> void:
	var d := data(sim)
	var ms := int(sim.state.get("milestone", 0))
	if ms > int(d["ms"]):
		var n := (ms - int(d["ms"])) * MILESTONE_PTS
		d["ms"] = ms
		grant(sim, n, "도시 등급 상승")

# Adds up everything that shapes the city for good: the growth plan, finished national projects, the difficulty
static func refresh(sim: CitySimulation) -> void:
	var p := {}
	for id in data(sim)["have"]:
		if NODES.has(id):
			_add(p, NODES[id][5])
	_add(p, GrandProjects.effects(sim))
	_add(p, GameModes.effects(sim))
	_add(p, CityPolitics.effects(sim))
	sim.perks = p
	sim._road_upkeep_sig = Vector2i(-1, -1)
	sim._maps_dirty = true

static func _add(p: Dictionary, fx: Dictionary) -> void:
	for k in fx.keys():
		p[k] = float(p.get(k, 0.0)) + float(fx[k])
