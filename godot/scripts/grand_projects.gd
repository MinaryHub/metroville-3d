class_name GrandProjects
extends RefCounted

# 국책 사업: seven national projects, one of each per city. They are placed like any public building but go up in
# three paid stages in front of everybody, and change the whole city for good when they are finished. The specs live in
# CitySimulation.BUILDING_SPECS ("grand": true); progress is kept in the building record (b["gp"]), so it is saved with it.

const STAGES := ["터 닦기", "골조 공사", "마감 공사"]
const RUSH_COST := 1.4
const POINTS := 3                    # development points for a finished project
const TYPES := ["gp_wheel", "gp_dome", "gp_palace", "gp_arena", "gp_tower", "gp_fusion", "gp_space"]

# days per stage, price of stages 2 and 3 (stage 1 is the building's cost), condition [metric, target, text], effects
const DATA := {
	"gp_wheel": {"days": 2.0, "stage": 40000, "need": ["happy", 60.0, "행복도 60% 이상"], "icon": "wheel",
		"line": "강변에 우뚝 선 96m 대관람차. 밤이면 빛의 고리가 강물에 비칩니다.",
		"fx": {"happy": 0.02, "tourism": 0.15, "dem_c": 0.04}, "gain": "행복도 +2% · 관광 수입 +15% · 상업 수요 +4%"},
	"gp_dome": {"days": 2.5, "stage": 50000, "need": ["parks", 5.0, "공원·녹지 시설 5곳 이상"], "icon": "tree",
		"line": "유리 돔 세 채 안에 열대우림을 옮겨 놓은 온실 식물원.",
		"fx": {"pm": -5.0, "happy": 0.015, "uhi": -0.6}, "gain": "초미세먼지 -5 · 행복도 +1.5% · 열섬 완화"},
	"gp_palace": {"days": 3.0, "stage": 65000, "need": ["tourism", 400.0, "관광 수입 하루 ₩400 이상"], "icon": "gate",
		"line": "경복궁을 본떠 되살리는 조선의 법궁. 광화문과 근정전, 연못 위 경회루까지 옛 모습 그대로 짓습니다.",
		"fx": {"tourism": 0.30, "happy": 0.015, "school": 0.04}, "gain": "관광 수입 +30% · 행복도 +1.5% · 학군 점수 +4%"},
	"gp_arena": {"days": 3.0, "stage": 85000, "need": ["transit", 15.0, "대중교통 분담률 15% 이상"], "icon": "music",
		"line": "4만 석 돔 공연장. 세계 투어가 들르는 도시가 됩니다.",
		"fx": {"tourism": 0.25, "dem_c": 0.10, "happy": 0.01}, "gain": "관광 수입 +25% · 상업 수요 +10% · 행복도 +1%"},
	"gp_tower": {"days": 3.5, "stage": 130000, "need": ["office", 1200.0, "업무 일자리 1,200개 이상"], "icon": "landmark",
		"line": "높이 420m, 도시 어디서나 보이는 초고층 전망 타워.",
		"fx": {"dem_o": 0.14, "tax_off": 0.12, "tourism": 0.25}, "gain": "업무 수요 +14% · 업무 세수 +12% · 관광 수입 +25%"},
	"gp_fusion": {"days": 3.5, "stage": 150000, "need": ["degree", 14.0, "대학 졸업 인구 14% 이상"], "icon": "atom",
		"line": "인공 태양을 가둔 핵융합 발전소. 연기 없는 전기를 온 도시에 보냅니다.",
		"fx": {"pm": -4.0, "dem_i": 0.08, "tax_ind": 0.08}, "gain": "전력 +4,000MW · 초미세먼지 -4 · 산업 수요 +8%"},
	"gp_space": {"days": 4.0, "stage": 180000, "need": ["grand", 2.0, "국책 사업 2곳 완공"], "icon": "rocket",
		"line": "도시에서 우주로. 완공하면 정기적으로 로켓이 날아오릅니다.",
		"fx": {"dem_o": 0.10, "dem_i": 0.10, "tourism": 0.30, "school": 0.06}, "gain": "업무·산업 수요 +10% · 관광 수입 +30% · 발사 수입"},
}
const LAUNCH_EVERY := 6              # days between launches
const LAUNCH_FEE := 9000

static func is_grand(btype: String) -> bool:
	return DATA.has(btype)

static func name_of(btype: String) -> String:
	return str(CitySimulation.BUILDING_SPECS[btype]["name"])

static func total_cost(btype: String) -> int:
	return int(CitySimulation.BUILDING_SPECS[btype]["cost"]) + int(DATA[btype]["stage"]) * 2

# The city's own building of this kind ({} when there is none)
static func site(sim: CitySimulation, btype: String) -> Dictionary:
	for b in sim.facilities():
		if b["type"] == btype:
			return b
	return {}

# The project under construction ({}: none)
static func current(sim: CitySimulation) -> Dictionary:
	for b in sim.facilities():
		if b.has("gp") and is_grand(b["type"]):
			return b
	return {}

static func finished(sim: CitySimulation) -> int:
	var n := 0
	for b in sim.facilities():
		if is_grand(b["type"]) and not b.has("gp"):
			n += 1
	return n

static func metric(sim: CitySimulation, key: String) -> float:
	var st := sim.state
	match key:
		"happy": return float(st["happiness"]) * 100.0
		"tourism": return float(st.get("income_tourism", 0))
		"transit": return float(st.get("transit_share", 0.0)) * 100.0
		"degree": return float(st.get("edu_high", 0.0)) * 100.0
		"grand": return float(finished(sim))
		"office":
			if sim.buildings.size() > CitySimulation.BIG_CITY and sim.tally.has(key):
				return float(sim.tally[key])
			var n := 0
			for b in sim.buildings:
				if CitySimulation.cat_of(b["type"]) == "off":
					n += int(b["jobs"])
			return float(n)
		"parks":
			var p := 0
			for b in sim.facilities():
				if str(CitySimulation.BUILDING_SPECS[b["type"]].get("svc", "")) == "park" and b["type"] in ["park", "plaza", "sports_park", "botanical"]:
					p += 1
			return float(p)
	return 0.0

# "" when work can start now, otherwise the reason (money is judged where the site is chosen)
static func why_not(sim: CitySimulation, btype: String) -> String:
	if not is_grand(btype):
		return ""
	var sp: Dictionary = CitySimulation.BUILDING_SPECS[btype]
	var have := site(sim, btype)
	if not have.is_empty():
		return "이미 공사 중입니다" if have.has("gp") else "이미 완공했습니다"
	if not sim.is_building_unlocked(btype):
		return "%s 등급(인구 %s명)부터 시작할 수 있습니다" % [CitySimulation.MILESTONES[int(sp["ms"])]["name"], CitySimulation._fmt(int(CitySimulation.MILESTONES[int(sp["ms"])]["pop"]))]
	var cur := current(sim)
	if not cur.is_empty():
		return "%s 공사가 끝난 뒤에 시작할 수 있습니다" % name_of(cur["type"])
	var need: Array = DATA[btype]["need"]
	if not bool(sim.state["unlock_all"]) and metric(sim, need[0]) < float(need[1]):
		return "조건: %s" % need[2]
	return ""

static func begin(sim: CitySimulation, b: Dictionary) -> void:
	b["status"] = "building"
	b["build_t"] = 0.0
	b["gp"] = {"s": 0, "t": 0.0, "rush": false, "wait": false, "k": 0}
	sim.push_news("국책 사업 착공: %s! %s부터 시작합니다." % [name_of(b["type"]), STAGES[0]], b["pos"], b["id"], "milestone")

static func stage_len(b: Dictionary) -> float:
	return float(DATA[b["type"]]["days"]) * CitySimulation.DAY_SECONDS

# 0..1 over all stages
static func progress(b: Dictionary) -> float:
	if not b.has("gp"):
		return 1.0
	var g: Dictionary = b["gp"]
	return clampf((float(g["s"]) + clampf(float(g["t"]) / stage_len(b), 0.0, 1.0)) / float(STAGES.size()), 0.0, 1.0)

static func days_left(b: Dictionary) -> float:
	if not b.has("gp"):
		return 0.0
	return (1.0 - progress(b)) * float(STAGES.size()) * float(DATA[b["type"]]["days"]) / (2.0 if bool(b["gp"]["rush"]) else 1.0)

static func stage_cost(b: Dictionary) -> int:
	return int(round(float(DATA[b["type"]]["stage"]) * (RUSH_COST if bool(b["gp"]["rush"]) else 1.0)))

static func set_rush(sim: CitySimulation, b: Dictionary, on: bool) -> void:
	if b.has("gp"):
		b["gp"]["rush"] = on
		sim.growth_changed.emit()

# Called from the simulation tick while the site is under construction
static func tick(sim: CitySimulation, b: Dictionary, dt: float) -> void:
	if not b.has("gp"):
		b["status"] = "active"
		return
	if dt <= 0.0:
		return
	var g: Dictionary = b["gp"]
	if bool(g["wait"]):
		if int(sim.state["treasury"]) < stage_cost(b):
			return
		_start_stage(sim, b)
	g["t"] = float(g["t"]) + dt * (2.0 if bool(g["rush"]) else 1.0)
	if float(g["t"]) >= stage_len(b):
		g["t"] = 0.0
		g["s"] = int(g["s"]) + 1
		if int(g["s"]) >= STAGES.size():
			_complete(sim, b)
			return
		if int(sim.state["treasury"]) >= stage_cost(b):
			_start_stage(sim, b)
		else:
			g["wait"] = true
			sim.push_news("%s 공사가 멈췄습니다. %s 예산 ₩%s이 모이면 다시 시작합니다." % [name_of(b["type"]), STAGES[g["s"]], CitySimulation._fmt(stage_cost(b))], b["pos"], b["id"], "warn")
	var k := int(progress(b) * 24.0)
	if k != int(g["k"]):
		g["k"] = k
		sim.building_updated.emit(b)

static func _start_stage(sim: CitySimulation, b: Dictionary) -> void:
	var g: Dictionary = b["gp"]
	var cost := stage_cost(b)
	g["wait"] = false
	sim.state["treasury"] = int(sim.state["treasury"]) - cost
	sim.push_news("%s: %s 시작 (예산 ₩%s 집행)" % [name_of(b["type"]), STAGES[g["s"]], CitySimulation._fmt(cost)], b["pos"], b["id"], "info")

static func _complete(sim: CitySimulation, b: Dictionary) -> void:
	b.erase("gp")
	b["status"] = "active"
	b["born"] = int(sim.state["day"])
	sim._maps_dirty = true
	if b["type"] == "gp_space":
		sim.state["next_launch"] = int(sim.state["day"]) + 2
	CityGrowth.refresh(sim)
	sim.push_news("국책 사업 완공: %s! %s" % [name_of(b["type"]), DATA[b["type"]]["gain"]], b["pos"], b["id"], "milestone")
	CityGrowth.grant(sim, POINTS, "%s 완공" % name_of(b["type"]))
	sim.building_updated.emit(b)
	sim.grand_finished.emit(b)

# What the finished projects give the whole city
static func effects(sim: CitySimulation) -> Dictionary:
	var fx := {}
	for b in sim.facilities():
		if b["status"] == "active" and is_grand(b["type"]) and not b.has("gp"):
			CityGrowth._add(fx, DATA[b["type"]]["fx"])
	return fx

static func on_day(sim: CitySimulation) -> void:
	var sp := site(sim, "gp_space")
	if sp.is_empty() or sp["status"] != "active":
		return
	if int(sim.state["day"]) >= int(sim.state.get("next_launch", 0)):
		sim.state["next_launch"] = int(sim.state["day"]) + LAUNCH_EVERY
		sim.state["launches"] = int(sim.state.get("launches", 0)) + 1
		sim.state["treasury"] = int(sim.state["treasury"]) + LAUNCH_FEE
		sim.push_news("발사 성공! %d번째 로켓이 날아올랐습니다. 발사 수입 ₩%s" % [int(sim.state["launches"]), CitySimulation._fmt(LAUNCH_FEE)], sp["pos"], sp["id"], "milestone")
		sim.rocket_launched.emit(sp)
