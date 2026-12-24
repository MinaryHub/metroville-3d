class_name GrandProjects
extends RefCounted

# 국책 사업: seven national projects, one of each per city. They are placed like any public building but go up in
# three paid stages in front of everybody, and change the whole city for good when they are finished. The specs live in
# CitySimulation.BUILDING_SPECS ("grand": true); progress is kept in the building record (b["gp"]), so it is saved with
# it, like the extensions (b["gpl"]: how many are finished, b["gpx"]: the one being built).

const STAGES := ["터 닦기", "골조 공사", "마감 공사"]
const RUSH_COST := 1.4
const POINTS := 3                    # development points for a finished project
const TYPES := ["gp_wheel", "gp_dome", "gp_palace", "gp_arena", "gp_tower", "gp_fusion", "gp_space"]

# days per stage, price of stages 2 and 3 (stage 1 is the building's cost), condition [metric, target, text], effects
const DATA := {
	"gp_wheel": {"days": 2.0, "stage": 40000, "need": ["happy", 60.0, "행복도 60% 이상"], "icon": "wheel",
		"line": "강변에 우뚝 선 96m 대관람차. 밤이면 빛의 고리가 강물에 비칩니다.",
		"fx": {"happy": 0.02, "tourism": 0.05, "dem_c": 0.04}, "gain": "관광 명소 · 행복도 +2% · 관광 수입 +5% · 상업 수요 +4%"},
	"gp_dome": {"days": 2.5, "stage": 50000, "need": ["parks", 5.0, "공원·녹지 시설 5곳 이상"], "icon": "tree",
		"line": "유리 돔 세 채 안에 열대우림을 옮겨 놓은 온실 식물원.",
		"fx": {"pm": -5.0, "happy": 0.015, "uhi": -0.6}, "gain": "초미세먼지 -5 · 행복도 +1.5% · 열섬 완화"},
	"gp_palace": {"days": 3.0, "stage": 65000, "need": ["tourism", 400.0, "관광 수입 하루 ₩400 이상"], "icon": "gate",
		"line": "경복궁을 본떠 되살리는 조선의 법궁. 광화문과 근정전, 연못 위 경회루까지 옛 모습 그대로 짓습니다.",
		"fx": {"tourism": 0.10, "happy": 0.015, "school": 0.04}, "gain": "관광 명소 · 관광 수입 +10% · 행복도 +1.5% · 학군 점수 +4%"},
	"gp_arena": {"days": 3.0, "stage": 85000, "need": ["transit", 15.0, "대중교통 분담률 15% 이상"], "icon": "music",
		"line": "4만 석 돔 공연장. 세계 투어가 들르는 도시가 됩니다.",
		"fx": {"tourism": 0.08, "dem_c": 0.10, "happy": 0.01}, "gain": "관광 명소 · 관광 수입 +8% · 상업 수요 +10% · 행복도 +1%"},
	"gp_tower": {"days": 3.5, "stage": 130000, "need": ["office", 1200.0, "업무 일자리 1,200개 이상"], "icon": "landmark",
		"line": "높이 420m, 도시 어디서나 보이는 초고층 전망 타워.",
		"fx": {"dem_o": 0.14, "tax_off": 0.12, "tourism": 0.07}, "gain": "관광 명소 · 업무 수요 +14% · 업무 세수 +12% · 관광 수입 +7%"},
	"gp_fusion": {"days": 3.5, "stage": 150000, "need": ["degree", 14.0, "대학 졸업 인구 14% 이상"], "icon": "atom",
		"line": "인공 태양을 가둔 핵융합 발전소. 연기 없는 전기를 온 도시에 보냅니다.",
		"fx": {"pm": -4.0, "dem_i": 0.08, "tax_ind": 0.08}, "gain": "전력 +4,000MW · 초미세먼지 -4 · 산업 수요 +8%"},
	"gp_space": {"days": 4.0, "stage": 180000, "need": ["grand", 2.0, "국책 사업 2곳 완공"], "icon": "rocket",
		"line": "도시에서 우주로. 완공하면 정기적으로 로켓이 날아오릅니다.",
		"fx": {"dem_o": 0.10, "dem_i": 0.10, "tourism": 0.10, "school": 0.06}, "gain": "관광 명소 · 업무·산업 수요 +10% · 관광 수입 +10% · 발사 수입"},
}
# 증축: a finished project can be extended twice. It stays open meanwhile and is paid for at once, in money and in
# development points. Every extension adds to what the project does for the city.
const EXT_COST: Array[float] = [1.5, 2.5]      # times what the whole project cost: what a rich city saves for
const EXT_DAYS: Array[float] = [1.0, 1.4]      # share of its building time
const EXT_POINTS: Array[int] = [1, 2]
const EXT_FX := 0.25                 # +25 % effect,
const EXT_TOUR := 0.35               # +35 % visitors
const EXT_UPKEEP := 0.30             # and +30 % upkeep per extension
const EXT := {
	"gp_wheel": [["음악 분수 광장", "음악에 맞춰 춤추는 물줄기와 노점 거리가 관람차 앞에 들어섭니다"], ["빛의 고리", "바퀴를 감싸는 거대한 빛의 고리와 서치라이트가 밤하늘을 가릅니다"]],
	"gp_dome": [["나비관", "나비가 날아다니는 네 번째 유리 돔을 짓습니다"], ["하늘 산책로", "돔 사이를 잇는 공중 산책로를 숲 높이에 놓습니다"]],
	"gp_palace": [["달빛 야간 개장", "마당과 못가에 등불을 밝히고 밤에도 궁문을 엽니다"], ["수문장 행렬", "오색 깃발과 북이 늘어선 왕실 행렬을 되살립니다"]],
	"gp_arena": [["야외 무대", "광장에 대형 화면과 야외 무대를 세웁니다"], ["빛의 왕관", "지붕 둘레에 하늘로 솟는 빛기둥을 두릅니다"]],
	"gp_tower": [["하늘 정원", "타워 허리에 숲이 자라는 정원 두 곳을 만듭니다"], ["구름 전망대", "300m 높이에 유리 바닥 전망대를 두릅니다"]],
	"gp_fusion": [["2호 코어", "반응로 위에 두 번째 인공 태양을 올립니다"], ["에너지 첨탑", "남는 빛을 하늘로 쏘아 올리는 첨탑을 세웁니다"]],
	"gp_space": [["우주 전시장", "퇴역 로켓과 탐사선을 세운 야외 전시장을 엽니다"], ["대형 발사체", "두 배로 강력한 새 로켓으로 바꿉니다. 발사 수입이 크게 늘어납니다"]],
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

# The project where the cranes stand now, be it new or an extension ({}: none)
static func busy(sim: CitySimulation) -> Dictionary:
	for b in sim.facilities():
		if (b.has("gp") or b.has("gpx")) and is_grand(b["type"]):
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
	var cur := busy(sim)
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

# How strongly a building draws visitors (a national project only when it is finished)
static func tourism_of(b: Dictionary) -> float:
	var w := float(CitySimulation.BUILDING_SPECS[b["type"]].get("tourism", 0.0))
	return 0.0 if b.has("gp") else w * (1.0 + EXT_TOUR * float(level(b)))

# ---------------------------------------------------------------------------
# 증축
# ---------------------------------------------------------------------------
# Extensions finished so far, 0..2
static func level(b: Dictionary) -> int:
	return int(b.get("gpl", 0))

static func upkeep_mul(b: Dictionary) -> float:
	return 1.0 + EXT_UPKEEP * float(level(b))

static func ext_cost(btype: String, lv: int) -> int:
	return int(round(float(total_cost(btype)) * EXT_COST[clampi(lv, 0, 1)] / 1000.0)) * 1000

static func ext_len(btype: String, lv: int) -> float:
	return float(DATA[btype]["days"]) * float(STAGES.size()) * EXT_DAYS[clampi(lv, 0, 1)] * CitySimulation.DAY_SECONDS

static func ext_progress(b: Dictionary) -> float:
	return clampf(float(b["gpx"]["t"]) / ext_len(b["type"], level(b)), 0.0, 1.0) if b.has("gpx") else 0.0

static func ext_days_left(b: Dictionary) -> float:
	return (1.0 - ext_progress(b)) * ext_len(b["type"], level(b)) / CitySimulation.DAY_SECONDS

# "" when the next extension can start now, otherwise the reason
static func ext_why_not(sim: CitySimulation, b: Dictionary) -> String:
	if b.is_empty() or b.has("gp"):
		return "먼저 완공해야 합니다"
	if b.has("gpx"):
		return "증축 공사 중입니다"
	if level(b) >= 2:
		return "증축을 모두 마쳤습니다"
	var cur := busy(sim)
	if not cur.is_empty():
		return "%s 공사가 끝난 뒤에 시작할 수 있습니다" % name_of(cur["type"])
	if CityGrowth.points(sim) < EXT_POINTS[level(b)]:
		return "발전 점수가 %d점 부족합니다" % (EXT_POINTS[level(b)] - CityGrowth.points(sim))
	if int(sim.state["treasury"]) < ext_cost(b["type"], level(b)):
		return "자금이 부족합니다 (₩%s 필요)" % CitySimulation._fmt(ext_cost(b["type"], level(b)))
	return ""

static func extend(sim: CitySimulation, b: Dictionary) -> String:
	var why := ext_why_not(sim, b)
	if why != "":
		return why
	var lv := level(b)
	CityGrowth.data(sim)["pts"] = CityGrowth.points(sim) - EXT_POINTS[lv]
	sim.state["treasury"] = int(sim.state["treasury"]) - ext_cost(b["type"], lv)
	b["gpx"] = {"t": 0.0, "k": 0}
	sim.push_news("%s 증축 시작: %s" % [name_of(b["type"]), EXT[b["type"]][lv][0]], b["pos"], b["id"], "info")
	sim.building_updated.emit(b)
	sim.growth_changed.emit()
	return ""

# Called from the simulation tick for every open project
static func ext_tick(sim: CitySimulation, b: Dictionary, dt: float) -> void:
	if dt <= 0.0 or not b.has("gpx"):
		return
	var g: Dictionary = b["gpx"]
	g["t"] = float(g["t"]) + dt
	if float(g["t"]) >= ext_len(b["type"], level(b)):
		var what: Array = EXT[b["type"]][level(b)]
		b.erase("gpx")
		b["gpl"] = level(b) + 1
		CityGrowth.refresh(sim)
		sim.push_news("%s 증축 완공: %s! %s" % [name_of(b["type"]), what[0], what[1]], b["pos"], b["id"], "milestone")
		sim.building_updated.emit(b)
		sim.grand_finished.emit(b)
		return
	var k := int(ext_progress(b) * 6.0)
	if k != int(g["k"]):
		g["k"] = k
		sim.building_updated.emit(b)

# What the finished projects give the whole city
static func effects(sim: CitySimulation) -> Dictionary:
	var fx := {}
	for b in sim.facilities():
		if b["status"] == "active" and is_grand(b["type"]) and not b.has("gp"):
			var f: Dictionary = DATA[b["type"]]["fx"]
			for k in f.keys():
				fx[k] = float(fx.get(k, 0.0)) + float(f[k]) * (1.0 + EXT_FX * float(level(b)))
	return fx

static func launch_fee(b: Dictionary) -> int:
	return int(float(LAUNCH_FEE) * [1.0, 1.4, 2.4][level(b)])

static func on_day(sim: CitySimulation) -> void:
	var sp := site(sim, "gp_space")
	if sp.is_empty() or sp["status"] != "active":
		return
	if int(sim.state["day"]) >= int(sim.state.get("next_launch", 0)):
		sim.state["next_launch"] = int(sim.state["day"]) + LAUNCH_EVERY
		sim.state["launches"] = int(sim.state.get("launches", 0)) + 1
		var fee := launch_fee(sp)
		sim.state["treasury"] = int(sim.state["treasury"]) + fee
		sim.push_news("발사 성공! %d번째 로켓이 날아올랐습니다. 발사 수입 ₩%s" % [int(sim.state["launches"]), CitySimulation._fmt(fee)], sp["pos"], sp["id"], "milestone")
		sim.rocket_launched.emit(sp)
