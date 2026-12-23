class_name GameModes
extends RefCounted

# 난이도 · 창작 모드 · 오늘의 도전. The level is chosen when a city is founded and stays with it (state["level"]).
# The daily challenge is a scenario drawn from the date, so everybody gets the same one on the same day.

const LEVELS := {
	"easy": {"name": "여유로운 시장", "line": "시작 자금 2배 · 운영비 12% 절감 · 시정 현안이 드물게 찾아옵니다", "money": 2.0, "issues": 0.6,
		"fx": {"cost": -0.12, "tax": 0.03}, "color": Color(0.40, 0.84, 0.50), "icon": "happy"},
	"normal": {"name": "보통", "line": "처음이라면 이 난이도를 권합니다", "money": 1.0, "issues": 1.0, "fx": {}, "color": Color(0.36, 0.68, 1.0), "icon": "milestone"},
	"hard": {"name": "긴축의 시대", "line": "시작 자금 60% · 운영비 +10% · 세수 -5% · 대신 발전 점수를 더 받습니다", "money": 0.6, "issues": 1.4,
		"fx": {"cost": 0.10, "tax": -0.05}, "color": Color(1.0, 0.50, 0.36), "icon": "price"},
	"creative": {"name": "창작 모드", "line": "자금 무한 · 모든 시설 해금 · 해임 없음 · 업적은 기록되지 않습니다", "money": 1.0, "issues": 0.0, "fx": {},
		"color": Color(0.80, 0.62, 1.0), "icon": "star"},
}
const CREATIVE_MONEY := 99999999

# What is different about today (daily challenge)
const TWISTS := {
	"prices": {"name": "고물가", "line": "운영비 +15%", "fx": {"cost": 0.15}},
	"drought": {"name": "가뭄", "line": "상수도 공급 -25%", "fx": {"water": -0.25}},
	"birth": {"name": "저출산", "line": "출산율 -35% · 주거 수요 -5%", "fx": {"fert": -0.35, "dem_r": -0.05}},
	"dust": {"name": "황사의 해", "line": "초미세먼지 +10", "fx": {"pm": 10.0}},
	"slump": {"name": "경기 침체", "line": "상업·업무 수요 -7%", "fx": {"dem_c": -0.07, "dem_o": -0.07}},
	"visitors": {"name": "관광 특수", "line": "관광 수입 +60%", "fx": {"tourism": 0.60}},
	"boom": {"name": "산업 호황", "line": "산업 수요 +12% · 산업 세수 +15%", "fx": {"dem_i": 0.12, "tax_ind": 0.15}},
	"influx": {"name": "인구 유입", "line": "주거 수요 +12%", "fx": {"dem_r": 0.12}},
	"storms": {"name": "태풍의 해", "line": "홍수 수위 +40%", "fx": {"flood": 0.40}},
	"jam": {"name": "차량 급증", "line": "도로 용량 -15%", "fx": {"road_cap": -0.15}},
	"grants": {"name": "국비 지원", "line": "대출 상환 부담 -40% · 행정비 -15%", "fx": {"loan": -0.40, "admin": -0.15}},
}

# Goals that a daily challenge can ask for besides the population: [metric, op, target, text]
const EXTRA_NEW := [
	["happy", ">=", 62.0, "행복도 62% 이상"], ["parks", ">=", 5.0, "공원·녹지 시설 5곳"], ["treasury", ">=", 90000.0, "자금 ₩90,000 이상"],
	["schools", ">=", 2.0, "학교 2곳"], ["jobs", ">=", 1500.0, "일자리 1,500개"], ["high_rise", ">=", 3.0, "40m 넘는 건물 3동"],
]
const EXTRA_DEMO := [
	["happy", ">=", 66.0, "행복도 66% 이상"], ["transit", ">=", 24.0, "대중교통 분담률 24% 이상"], ["treasury", ">=", 400000.0, "자금 ₩400,000 이상"],
	["flow", ">=", 90.0, "교통 소통률 90% 이상"], ["tourism", ">=", 1500.0, "관광 수입 하루 ₩1,500 이상"], ["high_rise", ">=", 45.0, "40m 넘는 건물 45동"],
]

static func init_state(st: Dictionary) -> void:
	st["level"] = "normal"
	st["daily"] = {}           # the definition of the running daily challenge
	st["launches"] = 0
	st["next_launch"] = 0
	if not st.has("views"):
		st["views"] = {}       # saved camera positions (QuickTools)

static func level(sim: CitySimulation) -> String:
	return str(sim.state.get("level", "normal"))

static func creative(sim: CitySimulation) -> bool:
	return level(sim) == "creative"

static func issue_rate(sim: CitySimulation) -> float:
	return float(LEVELS.get(level(sim), LEVELS["normal"])["issues"])

# Apply the chosen level to a city that was just founded
static func start(sim: CitySimulation, lv: String) -> void:
	if not LEVELS.has(lv):
		lv = "normal"
	sim.state["level"] = lv
	if lv == "creative":
		sim.state["unlock_all"] = true
		sim.state["treasury"] = CREATIVE_MONEY
	else:
		sim.state["treasury"] = int(round(float(sim.state["treasury"]) * float(LEVELS[lv]["money"])))
	CityGrowth.refresh(sim)

# What the player chose for the next city; a change of terrain reloads the scene in between
static var pending := {}

static func apply_pending(sim: CitySimulation) -> void:
	if pending.is_empty():
		return
	var o := pending
	pending = {}
	start(sim, str(o.get("level", "normal")))
	if str(o.get("name", "")) != "":
		sim.state["city_name"] = str(o["name"])

static func effects(sim: CitySimulation) -> Dictionary:
	var fx := {}
	CityGrowth._add(fx, LEVELS.get(level(sim), LEVELS["normal"])["fx"])
	if str(sim.state.get("scenario", "")) == "daily":
		for t in sim.state.get("daily", {}).get("twists", []):
			if TWISTS.has(t):
				CityGrowth._add(fx, TWISTS[t]["fx"])
	return fx

# Money never runs out in a creative city
static func tick(sim: CitySimulation) -> void:
	if creative(sim):
		sim.state["treasury"] = CREATIVE_MONEY

# ---------------------------------------------------------------------------
# 오늘의 도전
# ---------------------------------------------------------------------------
static func today() -> String:
	var d := Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [d["year"], d["month"], d["day"]]

# The challenge of a day: the same everywhere because it only depends on the date
static func daily(date: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("metroville-daily-" + date)
	var grown := rng.randf() < 0.4
	var keys := TWISTS.keys()
	var tw: Array = []
	while tw.size() < 2:
		var k: String = keys[rng.randi_range(0, keys.size() - 1)]
		if not tw.has(k):
			tw.append(k)
	var goals: Array = []
	var days: int
	if grown:
		days = rng.randi_range(7, 10) * 4
		var pop := 24000 + rng.randi_range(0, 6) * 500
		goals.append({"m": "population", "op": ">=", "v": pop, "label": "인구 %s명" % CitySimulation._fmt(pop)})
	else:
		days = rng.randi_range(9, 12) * 4
		var pop := 2500 + (days - 36) * 220 + rng.randi_range(0, 3) * 250
		goals.append({"m": "population", "op": ">=", "v": pop, "label": "인구 %s명" % CitySimulation._fmt(pop)})
	var pool: Array = EXTRA_DEMO if grown else EXTRA_NEW
	var e: Array = pool[rng.randi_range(0, pool.size() - 1)]
	goals.append({"m": e[0], "op": e[1], "v": e[2], "label": e[3]})
	goals.append({"m": "treasury", "op": "keep>=", "v": -20000, "label": "파산하지 않기 (자금 -₩20,000 이상)"})
	var names: Array = []
	var lines: Array = []
	for t in tw:
		names.append(TWISTS[t]["name"])
		lines.append("%s(%s)" % [TWISTS[t]["name"], TWISTS[t]["line"]])
	var p := date.split("-")
	return {"id": "daily", "name": "오늘의 도전 %d월 %d일" % [int(p[1]), int(p[2])], "base": "demo" if grown else "new", "days": days,
		"money": 180000 if grown else 110000, "month": rng.randi_range(1, 12), "date": date, "twists": tw, "twist_names": names,
		"brief": "%s 도시에서 %d일 안에 목표를 이루세요. 오늘의 조건: %s" % ["다 자란" if grown else "빈 땅의 새", days, ", ".join(lines)], "goals": goals}

# 1..3 stars: the earlier the goals are met, the more
static func stars(sim: CitySimulation) -> int:
	if str(sim.state.get("sc_result", "")) != "win":
		return 0
	var used := float(int(sim.state["day"]) - int(sim.state["sc_start"])) / maxf(1.0, float(sim.state["daily"].get("days", 36)))
	return 3 if used <= 0.70 else (2 if used <= 0.88 else 1)

static func star_lines(sim: CitySimulation) -> Array[String]:
	var n := stars(sim)
	var days := float(sim.state["daily"].get("days", 36))
	var used := int(sim.state["day"]) - int(sim.state["sc_start"])
	return ["★ 목표 달성 (%d일 걸림)" % used, "%s %d일 안에" % ["★" if n >= 2 else "☆", int(days * 0.88)], "%s %d일 안에" % ["★" if n >= 3 else "☆", int(days * 0.70)]]

# Results by date, outside the city saves
const DAILY_PATH := "user://daily.cfg"

static func daily_best(date: String, path: String = DAILY_PATH) -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK or not cfg.has_section_key("days", date):
		return {}
	var v: Array = cfg.get_value("days", date, [0, 0])
	return {"stars": int(v[0]), "days": int(v[1])}

static func store_daily(date: String, n: int, days: int, path: String = DAILY_PATH) -> bool:
	var old := daily_best(date, path)
	if not old.is_empty() and (int(old["stars"]) > n or (int(old["stars"]) == n and int(old["days"]) <= days)):
		return false
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value("days", date, [n, days])
	cfg.save(path)
	return true

# Days in a row with a success, up to today (or up to yesterday while today's is still open)
static func streak(date: String, path: String = DAILY_PATH) -> int:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return 0
	var t := Time.get_unix_time_from_datetime_string(date + "T12:00:00")
	var n := 0
	if not cfg.has_section_key("days", date):
		t -= 86400
	while cfg.has_section_key("days", Time.get_date_string_from_unix_time(t)):
		n += 1
		t -= 86400
	return n
