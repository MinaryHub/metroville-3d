class_name CityCouncil
extends RefCounted

# 시정(市政): the pressure side of the game — administration & ageing costs, the fiscal-crisis ladder
# (긴축 → 구제금융 → 시장 해임), city issues that ask the mayor for a decision, and citizen petitions
# with a deadline and a reward. All functions are static and keep their data in CitySimulation.state, so it is
# saved with the city. Random picks come from a generator seeded by (city seed, day): reloading a save does not
# reroll them, and the simulation's own random sequence is left untouched.

# ---- Running costs ----
const ADMIN_RATE := 0.60            # ₩ per citizen per day in a mid-sized city (administration & welfare)
const ADMIN_FREE_POP := 800.0       # hamlets run themselves
const ADMIN_RAMP_POP := 11000.0
const ADMIN_SCALE_POP := 40000.0    # beyond this, economies of scale lower the per-citizen cost
const CONTRACT_RATE := 0.45         # ₩ per citizen or worker out of reach of a service (소방·의료·치안 위탁)
const CONTRACT_SCALE := 5000.0      # beyond this many, contracts get cheaper per head
const SETTLE_DAYS := 16.0            # the state pays for these contracts while a new town settles in, then phases out
const SETTLE_FADE := 24.0
const AGING_START := 60             # days after which public buildings need growing repairs
const AGING_SPAN := 120.0
const AGING_MAX := 0.80             # +80 % upkeep at most
const RENOVATE_SHARE := 0.30        # renovation price as a share of the building cost

# ---- Fiscal crisis ----
const BAILOUT_DAY := 8              # days in the red until the bailout offer
const DISMISS_DAY := 20             # days in the red until the mayor is dismissed

# ---- Issues & petitions ----
const ISSUE_MIN_POP := 800
const ISSUE_DAYS := 3               # days to decide; then the last (free) option happens by itself
const PETITION_MIN_POP := 200
const PETITION_MAX := 2

const ISSUES := {
	"heatwave": {"title": "폭염 경보", "desc": "냉방 수요로 전력 사용이 크게 늘어납니다. 발전 여유가 없으면 정전이 납니다.", "choices": [
		{"label": "무더위 쉼터·전력 지원", "note": "폭염 2일로 단축 · 행복도 +1%", "k": 2.0, "min": 2000},
		{"label": "절전 캠페인", "note": "폭염 4일 · 상업 수요 감소", "k": 0.5, "min": 500},
		{"label": "자율 대응", "note": "폭염 6일 · 행복도 -5%"}]},
	"outage": {"title": "발전소 고장", "desc": "발전소 한 곳이 멈췄습니다. 예비 전력이 부족하면 정전된 건물이 버려집니다.", "choices": [
		{"label": "긴급 복구", "note": "즉시 재가동", "k": 2.5, "min": 3000},
		{"label": "외주 정비", "note": "2일 뒤 재가동", "k": 1.0, "min": 1200},
		{"label": "자체 수리", "note": "5일 뒤 재가동"}]},
	"road": {"title": "간선도로 땅꺼짐", "desc": "통행량이 많은 도로에 땅꺼짐이 생겨 전면 통제했습니다. 차량이 우회합니다.", "choices": [
		{"label": "야간 긴급 공사", "note": "즉시 재개통", "k": 2.0, "min": 2500},
		{"label": "주간 공사", "note": "3일 뒤 재개통", "k": 0.7, "min": 900},
		{"label": "순차 보수", "note": "7일 뒤 재개통"}]},
	"factory": {"title": "대기업 공장 유치 제안", "desc": "대기업이 우리 시에 공장을 짓겠다며 지원을 요청했습니다.", "choices": [
		{"label": "지원금 주고 유치", "note": "24일간 협약 수입 · 산업 수요 증가 · 미세먼지 +6", "k": 1.5, "min": 2500},
		{"label": "친환경 조건부 유치", "note": "24일간 적은 협약 수입 · 미세먼지 +1"},
		{"label": "거절", "note": "행복도 +1%"}]},
	"strike": {"title": "시내버스 파업 예고", "desc": "버스 노조가 임금 인상을 요구하며 파업을 예고했습니다.", "choices": [
		{"label": "임금 인상 수용", "note": "정상 운행 · 24일간 추가 인건비", "k": 0.2, "min": 300},
		{"label": "중재·대체 버스 투입", "note": "3일간 이용객 35% 감소", "k": 0.6, "min": 800},
		{"label": "원칙 대응", "note": "6일간 이용객 80% 감소 · 행복도 -2%"}]},
	"festival": {"title": "시민 축제 예산 심의", "desc": "올해 시민 축제를 어떤 규모로 열지 결정해 주세요.", "choices": [
		{"label": "성대하게 개최", "note": "8일간 행복도 +5% · 상업 수요 증가", "k": 2.0, "min": 2500},
		{"label": "소규모 개최", "note": "6일간 행복도 +2%", "k": 0.6, "min": 700},
		{"label": "올해는 취소", "note": "4일간 행복도 -1%"}]},
	"dust": {"title": "고농도 미세먼지 비상", "desc": "나흘간 초미세먼지가 매우 나쁠 것으로 예보됐습니다.", "choices": [
		{"label": "공장 가동 단축 보상", "note": "미세먼지 크게 감소 · 산업 수요 감소", "k": 1.0, "min": 1200},
		{"label": "차량 2부제", "note": "미세먼지 절반 · 상업 수요 감소"},
		{"label": "주의보만 발령", "note": "5일간 행복도 -4%"}]},
	"housing": {"title": "전월세 급등", "desc": "집값 부담이 커져 무주택 시민들이 대책을 요구합니다.", "choices": [
		{"label": "공공임대 매입", "note": "12일간 행복도 +3% · 주거 수요 증가", "k": 3.0, "min": 5000},
		{"label": "전월세 상한 권고", "note": "8일간 행복도 +1% · 주거 수요 감소"},
		{"label": "시장에 맡기기", "note": "10일간 행복도 -4%"}]},
	"nimby": {"title": "기피시설 이전 요구", "desc": "발전·환경 시설 주변 주민들이 악취와 소음 대책을 요구하며 집회를 열었습니다.", "choices": [
		{"label": "주민 보상금 지급", "note": "10일간 행복도 +2%", "k": 1.5, "min": 2000},
		{"label": "저감 설비 설치", "note": "24일간 운영비 추가 · 행복도 +3%", "k": 0.1, "min": 200},
		{"label": "계획대로 운영", "note": "10일간 행복도 -4%"}]},
	"bailout": {"title": "구제금융 제안", "desc": "시 금고가 바닥난 지 오래입니다. 정부가 조건부 구제금융을 제안했습니다. 거절하고 회복하지 못하면 시장직을 잃습니다.", "choices": [
		{"label": "구제금융 수용", "note": "적자를 메우고 72일간 분할 상환 · 24일간 행복도 -4%"},
		{"label": "거절하고 자구 노력", "note": "세율·예산을 조정해 스스로 흑자 전환"}]}
}

# Petitions: metric, comparison, days, and the text shown to the player
const PETITIONS := {
	"park": {"m": "parks", "op": ">=", "days": 12, "unit": "곳", "text": "공원·광장을 %s곳으로 늘려 주세요"},
	"fire": {"m": "unc_fire", "op": "<=", "days": 12, "text": "소방서 관할 밖 주민을 %s%% 이하로 줄여 주세요"},
	"health": {"m": "unc_health", "op": "<=", "days": 12, "text": "병원 진료권 밖 주민을 %s%% 이하로 줄여 주세요"},
	"police": {"m": "unc_police", "op": "<=", "days": 12, "text": "경찰서 관할 밖 주민을 %s%% 이하로 줄여 주세요"},
	"jobs": {"m": "unemp", "op": "<=", "days": 12, "text": "실업률을 %s%% 이하로 낮춰 주세요"},
	"happy": {"m": "happy", "op": ">=", "days": 14, "text": "시민 행복도를 %s%%까지 올려 주세요"},
	"traffic": {"m": "flow", "op": ">=", "days": 14, "text": "교통 흐름을 %s%%까지 개선해 주세요"},
	"power": {"m": "reserve", "op": ">=", "days": 10, "text": "전력 공급을 사용량의 %s%%까지 확보해 주세요"},
	"garbage": {"m": "garbage", "op": ">=", "days": 10, "text": "쓰레기 처리율을 %s%%로 높여 주세요"},
	"bus": {"m": "bus_lines", "op": ">=", "days": 12, "unit": "개", "text": "시내버스 노선을 %s개 개통해 주세요"},
	"shops": {"m": "shops", "op": ">=", "days": 12, "unit": "동", "text": "가게(상가 건물)를 %s동으로 늘려 주세요"},
	"grow": {"m": "pop", "op": ">=", "days": 14, "unit": "명", "text": "인구 %s명을 달성해 주세요"}
}

static func init_state(st: Dictionary) -> void:
	st.merge({
		"founded": -1000,            # day a new town was founded (existing cities: long ago)
		"peak_pop": 0,               # highest population so far: sets the size of the service contracts
		"council": true,             # false: no issues / petitions / dismissal (scenarios switch themselves off)
		"upkeep_admin": 0, "upkeep_aging": 0, "upkeep_contract": 0, "upkeep_extra": 0, "income_extra": 0,
		"unc_fire": 0.0, "unc_health": 0.0, "unc_police": 0.0,
		"mods": [],                  # timed effects: {k, v, days, label}
		"fiscal_stage": 0, "fiscal_days": 0, "dismissed": false, "dismissals": 0, "bailout_asked": false,
		"issue": {}, "issue_cd": 6, "issue_last": "", "issues_done": 0,
		"petitions": [], "petition_cd": 2, "petition_seq": 0, "petitions_done": 0, "petition_last": ""
	}, true)

# ---------------------------------------------------------------------------
# Running costs
# ---------------------------------------------------------------------------
static func admin_cost(pop: int) -> int:
	var p := float(pop)
	if p <= ADMIN_FREE_POP:
		return 0
	var rate := ADMIN_RATE * (1.0 - exp(-(p - ADMIN_FREE_POP) / ADMIN_RAMP_POP))
	if p > ADMIN_SCALE_POP:
		rate *= pow(ADMIN_SCALE_POP / p, 0.35)
	return int(p * rate)

# unc: citizens and workers outside the reach of fire / health / police services (summed over the three)
static func contract_cost(pop: int, unc: float, age_days: int) -> int:
	var scale := pow(CONTRACT_SCALE / unc, 0.35) if unc > CONTRACT_SCALE else 1.0
	return int(unc * CONTRACT_RATE * scale * clampf((float(age_days) - SETTLE_DAYS) / SETTLE_FADE, 0.0, 1.0) * clampf((float(pop) - 800.0) / 1200.0, 0.0, 1.0))

static func aging_factor(b: Dictionary, day: int) -> float:
	return clampf(float(day - int(b["born"]) - AGING_START) / AGING_SPAN, 0.0, 1.0) * AGING_MAX

# Share of its tax base and output a building delivers: dark or dry buildings hardly do business
static func service_yield(b: Dictionary) -> float:
	return (1.0 if b["has_power"] else 0.2) * (1.0 if b["has_water"] else 0.4)

static func renovation_list(sim: CitySimulation) -> Dictionary:
	var ids: Array[int] = []
	var cost := 0
	var saving := 0.0
	var day := int(sim.state["day"])
	for b in sim.facilities():
		if b["zoned"] or b.get("decor", false) or b["status"] != "active":
			continue
		var sp: Dictionary = CitySimulation.BUILDING_SPECS[b["type"]]
		var af := aging_factor(b, day)
		if af < 0.10 or int(sp["upkeep"]) <= 0:
			continue
		ids.append(int(b["id"]))
		cost += int(float(sp["cost"]) * RENOVATE_SHARE)
		saving += float(sp["upkeep"]) * af
	return {"ids": ids, "cost": cost, "saving": int(saving)}

static func renovate_all(sim: CitySimulation) -> String:
	var r := renovation_list(sim)
	if (r["ids"] as Array).is_empty():
		return "개보수가 필요한 시설이 없습니다"
	if int(sim.state["treasury"]) < int(r["cost"]):
		return "자금이 부족합니다 (₩%s 필요)" % CitySimulation._fmt(int(r["cost"]))
	sim.state["treasury"] -= int(r["cost"])
	for bid in r["ids"]:
		sim.get_building(bid)["born"] = int(sim.state["day"])
	sim.push_news("[시설] 노후 공공시설 %d곳 개보수 완료 · 유지비 하루 ₩%s 절감" % [(r["ids"] as Array).size(), CitySimulation._fmt(int(r["saving"]))], sim.state["event_pos"], -1, "milestone")
	sim._instant_tick()
	return ""

# ---------------------------------------------------------------------------
# Timed effects
# ---------------------------------------------------------------------------
static func mod(sim: CitySimulation, key: String) -> float:
	var s := 0.0
	for m in sim.state["mods"]:
		if str(m["k"]) == key:
			s += float(m["v"])
	return s

static func add_mod(sim: CitySimulation, key: String, v: float, days: int, label: String) -> void:
	(sim.state["mods"] as Array).append({"k": key, "v": v, "days": days, "label": label})

static func _tick_mods(sim: CitySimulation) -> void:
	var keep: Array = []
	for m in sim.state["mods"]:
		m["days"] = int(m["days"]) - 1
		if int(m["days"]) > 0:
			keep.append(m)
	sim.state["mods"] = keep

# ---------------------------------------------------------------------------
# Daily update. `play` is false in the what-if fast-forward, where nobody is there to decide.
# ---------------------------------------------------------------------------
static func active(sim: CitySimulation) -> bool:
	return bool(sim.state["council"]) and not GameModes.creative(sim) and (str(sim.state["scenario"]) == "" or str(sim.state["sc_result"]) != "")

static func on_day(sim: CitySimulation, play: bool) -> void:
	_tick_mods(sim)
	if not play or not active(sim):
		return
	_fiscal_day(sim)
	if bool(sim.state["dismissed"]):
		return
	_issue_day(sim)
	_petition_day(sim)

static func _day_rng(sim: CitySimulation, salt: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%d/%d/%s" % [sim.rng.seed, int(sim.state["day"]), salt])
	return r

# ---- Fiscal crisis ladder ----
static func _fiscal_day(sim: CitySimulation) -> void:
	var st := sim.state
	var money := int(st["treasury"])
	if money >= 0:
		if int(st["fiscal_stage"]) > 0:
			sim.push_news("[재정] 시 금고가 흑자로 돌아왔습니다. 재정 위기가 해소되었습니다.", st["event_pos"], -1, "milestone")
			CityAwards.count(sim, "comeback")
		st["fiscal_stage"] = 0
		st["fiscal_days"] = 0
		st["bailout_asked"] = false
		if str((st["issue"] as Dictionary).get("id", "")) == "bailout":
			st["issue"] = {}
		return
	st["fiscal_days"] = int(st["fiscal_days"]) + 1
	var d := int(st["fiscal_days"])
	if int(st["fiscal_stage"]) == 0:
		st["fiscal_stage"] = 1
		sim.push_news("[재정 위기] 시 금고가 바닥났습니다. %d일 안에 회복하지 못하면 시장직을 잃습니다. 세율과 예산을 조정하세요." % DISMISS_DAY, st["event_pos"], -1, "warn")
	if d >= BAILOUT_DAY and not bool(st["bailout_asked"]) and (st["issue"] as Dictionary).is_empty() and sim.active_loan("bailout").is_empty():
		st["bailout_asked"] = true
		st["fiscal_stage"] = 2
		raise_issue(sim, "bailout")
	# a city that earns its way out within ten days keeps its mayor
	var recovering := int(st["daily_net"]) > 0 and money + int(st["daily_net"]) * 10 >= 0
	if d == DISMISS_DAY - 5 and not recovering:
		sim.push_news("[재정 위기] 시의회가 시장 해임안을 준비하고 있습니다. 5일 남았습니다.", st["event_pos"], -1, "warn")
	if d >= DISMISS_DAY and not recovering:
		st["fiscal_stage"] = 3
		st["dismissed"] = true
		st["issue"] = {}
		sim.push_news("[해임] 재정 파탄의 책임을 물어 시의회가 시장을 해임했습니다.", st["event_pos"], -1, "warn")
		sim.mayor_dismissed.emit()

static func days_to_dismissal(sim: CitySimulation) -> int:
	return maxi(0, DISMISS_DAY - int(sim.state["fiscal_days"])) if int(sim.state["fiscal_stage"]) > 0 else -1

# Keep playing the same city under emergency management
static func reinstate(sim: CitySimulation) -> void:
	var st := sim.state
	st["dismissed"] = false
	st["dismissals"] = int(st["dismissals"]) + 1
	st["fiscal_stage"] = 0
	st["fiscal_days"] = 0
	st["bailout_asked"] = false
	st["treasury"] = maxi(int(st["treasury"]), 20000)
	st["loans"] = []
	st["policies"] = {}
	st["credit"] = CitySimulation.CREDIT_GRADES.size() - 1
	add_mod(sim, "happy", -0.05, 24, "비상 재정 관리")
	sim.push_news("[재신임] 비상 재정 관리로 업무를 재개합니다. 빚은 정리됐지만 신용등급은 최하이고 모든 정책이 폐지되었습니다.", st["event_pos"], -1, "warn")
	sim._instant_tick()

# ---- Issues ----
static func cost_of(sim: CitySimulation, choice: Dictionary) -> int:
	if not choice.has("k"):
		return 0
	return int(ceil(maxf(float(choice["min"]), float(sim.state["population"]) * float(choice["k"])) / 100.0)) * 100

# Some options are paid as a running cost for a while, not up front
static func is_per_day(id: String, idx: int) -> bool:
	return (id == "strike" and idx == 0) or (id == "nimby" and idx == 1)

static func _plant_candidate(sim: CitySimulation) -> Dictionary:
	# the biggest running plant that carries at most half of the city: redundancy decides how much it hurts
	var total := 0.0
	var plants: Array = []
	for b in sim.facilities():
		var p := float(CitySimulation.BUILDING_SPECS[b["type"]].get("pow", 0.0))
		if p > 0.0 and b["status"] == "active":
			total += p
			plants.append([p, b])
	var best: Dictionary = {}
	var best_p := 0.0
	for e in plants:
		if float(e[0]) <= total * 0.5 and float(e[0]) > best_p:
			best_p = e[0]
			best = e[1]
	return best

static func is_through_street(sim: CitySimulation, sg: Dictionary) -> bool:
	if sg.get("regional", false) or bool(sg.get("closed", false)) or int(sg.get("elev", 0)) != 0:
		return false
	# dead ends would cut off their only access
	return (sim.roads.nodes[sg["start_id"]]["segments"] as Array).size() >= 2 and (sim.roads.nodes[sg["end_id"]]["segments"] as Array).size() >= 2

static func _busiest_road(sim: CitySimulation) -> int:
	# in a big city the last tick already knows
	if sim.roads.segments.size() > 800 and sim.roads.segments.has(sim.busiest_sid) and is_through_street(sim, sim.roads.segments[sim.busiest_sid]):
		return sim.busiest_sid
	var best := -1
	var best_v := 0.0
	for sid in sim.roads.segments.keys():
		var sg: Dictionary = sim.roads.segments[sid]
		if not is_through_street(sim, sg):
			continue
		var v := float(sg.get("congestion", 0.0)) + 0.01
		if v > best_v:
			best_v = v
			best = int(sid)
	return best

static func can_raise(sim: CitySimulation, id: String) -> bool:
	var st := sim.state
	var pop := int(st["population"])
	var m := sim.month()
	match id:
		"heatwave": return m >= 6 and m <= 8 and int(st["heatwave_days"]) == 0
		"outage": return int(st["outage_days"]) == 0 and not _plant_candidate(sim).is_empty()
		"road": return pop >= 2000 and int(st["closed_road_days"]) == 0 and _busiest_road(sim) >= 0
		"factory": return pop >= 1500
		"strike": return not sim.bus_lines.is_empty() and int(st["transit_riders"]) > 200
		"festival": return pop >= 1200
		"dust": return (m <= 5 or m == 12) and int(st["pm_event_days"]) == 0
		"housing": return pop >= 4000 and float(st["pir"]) >= 5.0
		"nimby":
			if pop < 2000:
				return false
			for b in sim.facilities():
				if b["type"] in ["landfill", "incinerator", "sewage", "sewage_regional", "coal_plant"]:
					return true
			return false
	return false

static func _issue_day(sim: CitySimulation) -> void:
	var st := sim.state
	var cur: Dictionary = st["issue"]
	if not cur.is_empty():
		cur["days_left"] = int(cur["days_left"]) - 1
		if int(cur["days_left"]) <= 0:
			resolve_issue(sim, (ISSUES[cur["id"]]["choices"] as Array).size() - 1, true)
		return
	if int(st["population"]) < ISSUE_MIN_POP or int(st["fiscal_stage"]) > 0:
		return
	st["issue_cd"] = int(st["issue_cd"]) - 1
	if int(st["issue_cd"]) > 0:
		return
	var pool: Array = []
	for id in ISSUES.keys():
		if id != "bailout" and id != str(st["issue_last"]) and can_raise(sim, id):
			pool.append(id)
	if pool.is_empty():
		st["issue_cd"] = 2
		return
	raise_issue(sim, pool[_day_rng(sim, "issue").randi_range(0, pool.size() - 1)])

static func raise_issue(sim: CitySimulation, id: String) -> void:
	var st := sim.state
	var iss := {"id": id, "days_left": ISSUE_DAYS, "bid": -1, "sid": -1, "pos": st["event_pos"]}
	var place := ""
	match id:
		"outage":
			var b := _plant_candidate(sim)
			if b.is_empty():
				return
			iss["bid"] = int(b["id"])
			iss["pos"] = b["pos"]
			place = " · " + str(CitySimulation.BUILDING_SPECS[b["type"]]["name"])
			st["outage_bid"] = int(b["id"])
			st["outage_days"] = ISSUE_DAYS + 5
		"road":
			var sid := _busiest_road(sim)
			if sid < 0:
				return
			iss["sid"] = sid
			iss["pos"] = sim.roads.sample_pos(sim.roads.segments[sid], 0.5)
			sim.roads.set_segment_closed(sid, true)
			st["closed_road_sid"] = sid
			st["closed_road_days"] = ISSUE_DAYS + 7
			sim.roads_changed.emit()
		"heatwave":
			st["heatwave_days"] = ISSUE_DAYS + 6
		"dust":
			st["pm_event"] = 55.0
			st["pm_event_days"] = 4
		"nimby":
			for b in sim.facilities():
				if b["type"] in ["landfill", "incinerator", "sewage", "sewage_regional", "coal_plant"]:
					iss["bid"] = int(b["id"])
					iss["pos"] = b["pos"]
					break
	st["issue"] = iss
	st["issue_last"] = id
	sim.push_news("[시정 현안] %s%s — 시장님의 결정이 필요합니다." % [ISSUES[id]["title"], place], iss["pos"], int(iss["bid"]), "warn")
	sim.issue_raised.emit(id)

# Applies choice `idx`. Returns "" or the reason it could not be done.
static func resolve_issue(sim: CitySimulation, idx: int, timed_out: bool = false) -> String:
	var st := sim.state
	var iss: Dictionary = st["issue"]
	if iss.is_empty():
		return "처리할 현안이 없습니다"
	var id := str(iss["id"])
	var choices: Array = ISSUES[id]["choices"]
	if idx < 0 or idx >= choices.size():
		return "잘못된 선택입니다"
	var ch: Dictionary = choices[idx]
	var cost := cost_of(sim, ch)
	var per_day := is_per_day(id, idx)
	if not per_day and cost > 0 and int(st["treasury"]) < cost:
		return "자금이 부족합니다 (₩%s 필요)" % CitySimulation._fmt(cost)
	if not per_day:
		st["treasury"] -= cost
	var pop := float(st["population"])
	var t := str(ISSUES[id]["title"])
	match id:
		"heatwave":
			st["heatwave_days"] = [2, 4, 6][idx]
			if idx == 0: add_mod(sim, "happy", 0.01, 4, t)
			elif idx == 1: add_mod(sim, "dem_c", -0.10, 4, t)
			else: add_mod(sim, "happy", -0.05, 6, t)
		"outage":
			if idx == 0:
				st["outage_days"] = 0
				st["outage_bid"] = -1
			else:
				st["outage_days"] = 2 if idx == 1 else 5
		"road":
			if idx == 0:
				sim.reopen_road()
			else:
				st["closed_road_days"] = 3 if idx == 1 else 7
		"factory":
			if idx == 0:
				add_mod(sim, "income", 0.28 * pop, 24, t)
				add_mod(sim, "dem_i", 0.20, 15, t)
				add_mod(sim, "pm", 6.0, 24, t)
			elif idx == 1:
				add_mod(sim, "income", 0.10 * pop, 24, t)
				add_mod(sim, "pm", 1.0, 24, t)
			else:
				add_mod(sim, "happy", 0.01, 6, t)
		"strike":
			if idx == 0: add_mod(sim, "cost", float(cost), 24, t)
			elif idx == 1: add_mod(sim, "transit", -0.35, 3, t)
			else:
				add_mod(sim, "transit", -0.80, 6, t)
				add_mod(sim, "happy", -0.02, 6, t)
		"festival":
			if idx == 0:
				add_mod(sim, "happy", 0.05, 8, t)
				add_mod(sim, "dem_c", 0.15, 8, t)
			elif idx == 1: add_mod(sim, "happy", 0.02, 6, t)
			else: add_mod(sim, "happy", -0.01, 4, t)
		"dust":
			if idx == 0:
				st["pm_event"] = 14.0
				add_mod(sim, "dem_i", -0.10, 4, t)
			elif idx == 1:
				st["pm_event"] = 27.0
				add_mod(sim, "dem_c", -0.10, 4, t)
			else: add_mod(sim, "happy", -0.04, 5, t)
		"housing":
			if idx == 0:
				add_mod(sim, "happy", 0.03, 12, t)
				add_mod(sim, "dem_r", 0.08, 12, t)
			elif idx == 1:
				add_mod(sim, "happy", 0.01, 8, t)
				add_mod(sim, "dem_r", -0.10, 8, t)
			else: add_mod(sim, "happy", -0.04, 10, t)
		"nimby":
			if idx == 0: add_mod(sim, "happy", 0.02, 10, t)
			elif idx == 1:
				add_mod(sim, "cost", float(cost), 24, t)
				add_mod(sim, "happy", 0.03, 24, t)
			else: add_mod(sim, "happy", -0.04, 10, t)
		"bailout":
			if idx == 0:
				var amt := bailout_amount(sim)
				var total := int(float(amt) * 1.09)
				st["treasury"] += amt
				(st["loans"] as Array).append({"id": "bailout", "name": "정부 구제금융", "amount": amt, "rate": 0.06, "days": 72, "left": 72,
					"daily": int(ceil(float(total) / 72.0)), "remain": total})
				add_mod(sim, "happy", -0.04, 24, "긴축 이행")
	st["issue"] = {}
	st["issues_done"] = int(st["issues_done"]) + 1
	st["issue_cd"] = int(round(float(_day_rng(sim, "cd").randi_range(6, 10)) / maxf(0.2, GameModes.issue_rate(sim))))
	if not timed_out:
		CityAwards.count(sim, "issues")
	sim.push_news("[시정 현안] %s: %s%s" % [t, "결정이 늦어져 '%s'%s 처리되었습니다" % [ch["label"], Josa.pick(ch["label"], "으로/로")] if timed_out else "'%s' 결정" % ch["label"],
		" (₩%s%s)" % [CitySimulation._fmt(cost), "/일" if per_day else ""] if cost > 0 else ""], iss["pos"], int(iss["bid"]), "warn" if timed_out else "info")
	sim._instant_tick()
	sim.issue_closed.emit()
	return ""

static func bailout_amount(sim: CitySimulation) -> int:
	return maxi(0, -int(sim.state["treasury"])) + 20000 + int(sim.state["population"]) * 2

# ---- Petitions (시민 민원) ----
static func metric(sim: CitySimulation, m: String) -> float:
	var st := sim.state
	match m:
		"parks", "shops":
			var n := 0
			for b in sim.buildings:
				if b["status"] != "active":
					continue
				if m == "parks" and b["type"] in ["park", "plaza", "sports_park", "botanical"]:
					n += 1
				elif m == "shops" and CitySimulation.is_com_type(b["type"]):
					n += 1
			return float(n)
		"unc_fire", "unc_health", "unc_police": return float(st[m]) * 100.0
		"unemp": return float(st["unemployment"]) * 100.0
		"happy": return float(st["happiness"]) * 100.0
		"flow": return float(st["traffic_flow"]) * 100.0
		"reserve": return 100.0 * float(st["power_prod"]) / maxf(1.0, float(st["power_use"]))
		"garbage": return float(st["garbage_ratio"]) * 100.0
		"bus_lines":
			var k := 0
			for l in sim.bus_lines:
				if not bool(l["open"]) and bool(l["ok"]):
					k += 1
			return float(k)
		"pop": return float(st["population"])
	return 0.0

# What the citizens want now: kind -> target (only needs the city really has, and can answer)
static func petition_needs(sim: CitySimulation) -> Dictionary:
	var st := sim.state
	var pop := int(st["population"])
	var out := {}
	if pop >= 800:
		for p in [["fire", "fire"], ["health", "hospital"], ["police", "police"]]:
			var share := metric(sim, "unc_" + str(p[0]))
			if share > 25.0 and sim.is_building_unlocked(p[1]):
				out[p[0]] = maxf(10.0, floorf(share * 0.6 / 5.0) * 5.0)
	var un := metric(sim, "unemp")
	if pop >= 1200 and un > 9.0:
		out["jobs"] = maxf(5.0, floorf(un * 0.6))
	var hp := metric(sim, "happy")
	if pop >= 1000 and hp < 62.0:
		out["happy"] = ceilf(hp + 4.0)
	var fl := metric(sim, "flow")
	if pop >= 3000 and fl < 85.0:
		out["traffic"] = ceilf(fl + 4.0)
	if pop >= 600 and metric(sim, "reserve") < 115.0:
		out["power"] = 130.0
	if pop >= 1500 and metric(sim, "garbage") < 98.0:
		out["garbage"] = 100.0
	if sim.is_unlocked_ms(CitySimulation.BUS_MS) and pop >= 1500 and sim.bus_lines.size() < 1 + pop / 8000:
		out["bus"] = metric(sim, "bus_lines") + 1.0
	if pop >= 500 and float(st["demand_c"]) > 0.45:
		out["shops"] = metric(sim, "shops") + float(2 + pop / 4000)
	if metric(sim, "parks") < 1.0 + float(pop) / 1200.0:
		out["park"] = metric(sim, "parks") + float(1 + pop / 10000)
	if out.is_empty() and pop < 400000:
		out["grow"] = ceilf(float(pop) * 1.25 / 100.0) * 100.0
	return out

static func petition_text(p: Dictionary) -> String:
	return str(PETITIONS[p["id"]]["text"]) % CitySimulation._fmt(int(p["target"]))

static func petition_done(sim: CitySimulation, p: Dictionary) -> bool:
	var v := metric(sim, PETITIONS[p["id"]]["m"])
	return v >= float(p["target"]) - 0.01 if PETITIONS[p["id"]]["op"] == ">=" else v <= float(p["target"]) + 0.01

static func _petition_day(sim: CitySimulation) -> void:
	var st := sim.state
	check_petitions(sim)
	var keep: Array = []
	for p in st["petitions"]:
		p["days_left"] = int(p["days_left"]) - 1
		if int(p["days_left"]) > 0:
			keep.append(p)
		else:
			sim.push_news("[민원] 기한이 지났습니다: %s" % petition_text(p), st["event_pos"], -1, "info")
	st["petitions"] = keep
	if int(st["population"]) < PETITION_MIN_POP or keep.size() >= PETITION_MAX:
		return
	st["petition_cd"] = int(st["petition_cd"]) - 1
	if int(st["petition_cd"]) > 0:
		return
	var needs := petition_needs(sim)
	for p in keep:
		needs.erase(str(p["id"]))
	if needs.size() > 1:
		needs.erase(str(st["petition_last"]))
	st["petition_cd"] = 3
	if needs.is_empty():
		return
	var r := _day_rng(sim, "petition")
	var kind: String = needs.keys()[r.randi_range(0, needs.size() - 1)]
	st["petition_seq"] = int(st["petition_seq"]) + 1
	st["petition_last"] = kind
	var np := {"id": kind, "seq": int(st["petition_seq"]), "target": float(needs[kind]), "days_left": int(PETITIONS[kind]["days"]),
		"reward": int(1500.0 + float(st["population"]) * 0.8) / 100 * 100}
	keep.append(np)
	sim.push_news("[민원] %s (%d일 · 보상 ₩%s)" % [petition_text(np), int(np["days_left"]), CitySimulation._fmt(int(np["reward"]))], st["event_pos"], -1, "info")
	sim.petitions_changed.emit()

static func check_petitions(sim: CitySimulation) -> void:
	var st := sim.state
	var keep: Array = []
	for p in st["petitions"]:
		if petition_done(sim, p):
			st["treasury"] += int(p["reward"])
			st["petitions_done"] = int(st["petitions_done"]) + 1
			CityAwards.count(sim, "petitions")
			if CityAwards.counted(sim, "petitions") % 2 == 0:
				CityGrowth.grant(sim, 1, "민원 해결")
			add_mod(sim, "happy", 0.015, 6, "민원 해결")
			sim.push_news("[민원 해결] %s · 보상 ₩%s · 행복도 상승" % [petition_text(p), CitySimulation._fmt(int(p["reward"]))], st["event_pos"], -1, "milestone")
		else:
			keep.append(p)
	if keep.size() != (st["petitions"] as Array).size():
		st["petitions"] = keep
		sim.petitions_changed.emit()
