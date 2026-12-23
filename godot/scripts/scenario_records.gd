class_name ScenarioRecords
extends RefCounted

# Best results per scenario (별점 · 최단 기록), kept outside the city saves in user://records.cfg.
# ★ 목표 달성 · ★ 시민 행복도 60% 이상 · ★ 기간 단축(또는 끝까지 버티는 시나리오는 흑자 재정)

const PATH := "user://records.cfg"
const HAPPY_GOAL := 0.60
const FAST_SHARE := 0.75

static func must_wait(sc: Dictionary) -> bool:
	if sc.get("survive", false):
		return true
	for g in sc["goals"]:
		if str(g["op"]).begins_with("end"):
			return true
	return false

# {stars, days, lines: [String]} for the scenario that has just been won
static func evaluate(sim: CitySimulation) -> Dictionary:
	var sc := CitySimulation.scenario_def(sim.state["scenario"])
	if sc.is_empty():
		return {"stars": 0, "days": 0, "lines": []}
	var days := int(sim.state["day"]) - int(sim.state["sc_start"])
	var ok_h := float(sim.state["happiness"]) >= HAPPY_GOAL
	var third: bool
	var third_s: String
	if must_wait(sc):
		third = int(sim.state["daily_net"]) >= 0 and int(sim.state["treasury"]) >= 0
		third_s = "흑자 재정으로 마무리"
	else:
		var lim := int(float(sc["days"]) * FAST_SHARE)
		third = days <= lim
		third_s = "%d일 안에 달성 (%d일 소요)" % [lim, days]
	var lines: Array[String] = ["★ 목표 달성",
		"%s 시민 행복도 %d%% 이상 (현재 %d%%)" % ["★" if ok_h else "☆", int(HAPPY_GOAL * 100.0), int(float(sim.state["happiness"]) * 100.0)],
		"%s %s" % ["★" if third else "☆", third_s]]
	return {"stars": 1 + int(ok_h) + int(third), "days": days, "lines": lines}

static func best(id: String, path: String = PATH) -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK or not cfg.has_section(id):
		return {}
	return {"stars": int(cfg.get_value(id, "stars", 0)), "days": int(cfg.get_value(id, "days", 0)), "wins": int(cfg.get_value(id, "wins", 0))}

# Stores a win; returns true when it beats the previous best
static func record(id: String, stars: int, days: int, path: String = PATH) -> bool:
	var old := best(id, path)
	var better: bool = old.is_empty() or stars > int(old["stars"]) or (stars == int(old["stars"]) and days < int(old["days"]))
	var cfg := ConfigFile.new()
	cfg.load(path)
	if better:
		cfg.set_value(id, "stars", stars)
		cfg.set_value(id, "days", days)
	cfg.set_value(id, "wins", int(old.get("wins", 0)) + 1)
	cfg.save(path)
	return better

static func stars_text(n: int) -> String:
	return "★".repeat(clampi(n, 0, 3)) + "☆".repeat(3 - clampi(n, 0, 3))
