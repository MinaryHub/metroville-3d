class_name CityAdvisor
extends RefCounted

# 다음 할 일: looks at the city the way an experienced player would and names what is worth doing now, most urgent
# first. Every tip says why and leads straight to the tool, window or place that solves it.
#   {id, sev, icon, color, title, line, act, go}
#   go: {"tool": [category, item, tab]} | {"iv": infoview} | {"panel": key} | {"goals": tab} | {"alert": kind} | {"pos": Vector3, "bid": id}

const RED := Color(1.0, 0.46, 0.42)
const AMBER := Color(1.0, 0.78, 0.34)
const BLUE := Color(0.45, 0.78, 1.0)
const GREEN := Color(0.50, 0.90, 0.56)

static func _tip(id: String, sev: float, icon: String, col: Color, title: String, line: String, act: String, go: Dictionary) -> Dictionary:
	return {"id": id, "sev": sev, "icon": icon, "color": col, "title": title, "line": line, "act": act, "go": go}

static func _n(v: float) -> String:
	return CitySimulation._fmt(int(round(v)))

# The best building of a list that is unlocked and affordable ("" when there is none)
static func _best(sim: CitySimulation, types: Array) -> String:
	var fallback := ""
	for t in types:
		if not sim.is_building_unlocked(t):
			continue
		if fallback == "":
			fallback = t
		if int(sim.state["treasury"]) >= int(CitySimulation.BUILDING_SPECS[t]["cost"]):
			return t
	return fallback

static func _vacant(sim: CitySimulation, zs: Array) -> int:
	var n := 0
	for z in zs:
		n += (sim._cand_cache.get(z, []) as Array).size()
	return n

static func tips(sim: CitySimulation, most: int = 3) -> Array:
	var st := sim.state
	var out: Array = []
	var pop := int(st["population"])
	var Z := ZoneGrid.Zone
	# --- a brand-new town: the first steps in order ----------------------------------------------------------------
	if sim.roads.segments.is_empty():
		return [_tip("road", 100, "road", BLUE, "첫 도로를 놓아 보세요", "고속도로 진입로에서 이어지는 길이 도시의 시작입니다", "도로 놓기", {"tool": ["roads", "two_lane", 0]})]
	var res_built := false
	var zoned := not sim.zones.zoned_row0.is_empty()
	for b in sim.buildings:
		if b["zoned"]:
			res_built = true
			break
	if not zoned and not res_built:
		out.append(_tip("zone", 99, "res", GREEN, "주거지역을 칠해 보세요", "도로 옆 칸을 칠하면 시민이 집을 짓고 들어옵니다", "주거 칠하기", {"tool": ["zoning", "zone_1", 0]}))
	# --- utilities -------------------------------------------------------------------------------------------------
	var use := float(st["power_use"])
	var prod := float(st["power_prod"])
	if use > 0.0 and prod < use * 1.0:
		var t := _best(sim, ["gas_plant", "coal_plant", "solar", "wind"])
		out.append(_tip("power", 98, "power", RED, "전기가 모자랍니다", "%s가 더 필요합니다" % _mw(use - prod), _name(t) + " 짓기", {"tool": ["power", t, 0]}))
	elif use > 200.0 and prod < use * 1.12:
		var t := _best(sim, ["gas_plant", "solar", "wind"])
		out.append(_tip("power_soon", 46, "power", AMBER, "전력 여유가 얼마 없습니다", "여유 %d%% — 미리 발전소를 지어 두세요" % int((prod / use - 1.0) * 100.0), _name(t) + " 짓기", {"tool": ["power", t, 0]}))
	var wu := float(st["water_use"])
	var wp := float(st["water_prod"])
	if wu > 0.0 and wp < wu:
		out.append(_tip("water", 97, "water", RED, "물이 모자랍니다", "강가에 취수장을 더 지으세요", "취수장 짓기", {"tool": ["water", _best(sim, ["water"]), 0]}))
	elif wu > 100.0 and wp < wu * 1.10:
		out.append(_tip("water_soon", 45, "water", AMBER, "상수도 여유가 얼마 없습니다", "여유 %d%%" % int((wp / wu - 1.0) * 100.0), "취수장 짓기", {"tool": ["water", "water", 0]}))
	if int(st["util_nogrid"]) > 0:
		var b := sim._first_util_why("nogrid")
		out.append(_tip("nogrid", 90, "power", RED, "전력망이 끊긴 건물 %d동" % int(st["util_nogrid"]), "도로나 송전선으로 발전소와 이어 주세요", "송전선 잇기", {"tool": ["power", "uline_power", 0], "pos": b.get("pos", st["event_pos"])}))
	if int(st["util_lowpress"]) > 0:
		var b := sim._first_util_why("")
		out.append(_tip("press", 80, "water", AMBER, "물이 닿지 않는 건물 %d동" % int(st["util_lowpress"]), "배수지를 짓거나 상수도관을 이어 주세요", "배수지 짓기", {"tool": ["water", "reservoir", 0], "pos": b.get("pos", st["event_pos"])}))
	if pop > 300 and int(st["day"]) > int(st.get("env_grace", 0)):
		if float(st["garbage_ratio"]) < 0.98:
			out.append(_tip("garbage", 88, "garbage", RED, "쓰레기가 쌓이고 있습니다", "처리율 %d%%" % int(float(st["garbage_ratio"]) * 100.0), "처리 시설 짓기", {"tool": ["env", _best(sim, ["incinerator", "landfill"]), 0]}))
		if float(st["sewage_untreated"]) > 0.04:
			out.append(_tip("sewage", 86, "water", RED, "하수가 강으로 흘러듭니다", "미처리 %d%%" % int(float(st["sewage_untreated"]) * 100.0), "물재생센터 짓기", {"tool": ["env", _best(sim, ["sewage_regional", "sewage"]), 0]}))
	# --- money -----------------------------------------------------------------------------------------------------
	var net := int(st["daily_net"])
	if net < 0 and pop > 200 and not GameModes.creative(sim):
		var days := float(maxi(0, int(st["treasury"]))) / maxf(1.0, float(-net))
		out.append(_tip("deficit", 92 if days < 12.0 else 66, "money", RED if days < 12.0 else AMBER, "하루 ₩%s 적자입니다" % _n(-net),
			"이대로면 %d일 뒤 금고가 빕니다" % int(days) if days < 40.0 else "세율과 예산을 살펴보세요", "예산 열기", {"panel": "econ"}))
	# --- public services -------------------------------------------------------------------------------------------
	if pop > 250:
		for e in [["fire", "unc_fire", "fire", 74, "소방서가 닿지 않는 곳", ["safety", "fire", 0]], ["police", "unc_police", "police", 60, "경찰서가 먼 곳", ["safety", "police", 0]],
				["health", "unc_health", "hospital", 64, "병원이 먼 시민", ["health", "hospital", 0]]]:
			var u := float(st[e[1]])
			if u > 0.22 and sim.is_building_unlocked(e[2]):
				out.append(_tip(e[0], float(e[3]) + u * 14.0, e[0], AMBER, "%s %d%%" % [e[4], int(u * 100.0)], "정보 뷰에서 빈 곳을 찾아 지으세요", "%s 짓기" % _name(e[2]), {"tool": e[5], "iv": e[0]}))
	# --- land ------------------------------------------------------------------------------------------------------
	for e in [["r", "demand_r", [Z.RES_LOW, Z.RES_MID, Z.RES_HIGH, Z.MIXED], "주거지", "res", GREEN, "zone_%d" % (Z.RES_MID if sim.is_zone_unlocked(Z.RES_MID) else Z.RES_LOW)],
			["c", "demand_c", [Z.COM_LOW, Z.COM_HIGH, Z.MIXED], "상업지", "com", BLUE, "zone_%d" % Z.COM_LOW],
			["i", "demand_i", [Z.IND], "공업지", "ind", AMBER, "zone_%d" % Z.IND],
			["o", "demand_o", [Z.OFFICE], "업무지", "office", BLUE, "zone_%d" % Z.OFFICE]]:
		var d := float(st[e[1]])
		var zi := int(str(e[6]).substr(5))
		if d > 0.42 and _vacant(sim, e[2]) < 6 and sim.is_zone_unlocked(zi) and (pop > 60 or e[0] == "r"):
			out.append(_tip("land_" + e[0], 50.0 + d * 26.0, e[4], e[5], "%s가 부족합니다" % e[3], "수요 %d%% — 새 땅을 칠하면 바로 들어옵니다" % int(d * 100.0), "%s 칠하기" % e[3], {"tool": ["zoning", e[6], 0]}))
	if pop > 800 and float(st["unemployment"]) > 0.09:
		out.append(_tip("jobs", 58, "office", AMBER, "일자리가 모자랍니다", "실업률 %.1f%% — 공업·상업·업무 용지를 늘리세요" % (float(st["unemployment"]) * 100.0), "공업지 칠하기", {"tool": ["zoning", "zone_%d" % Z.IND, 0]}))
	# --- traffic ---------------------------------------------------------------------------------------------------
	if pop > 1500 and float(st["traffic_flow"]) < 0.80:
		var sid := CityCouncil._busiest_road(sim)
		var go := {"iv": "traffic"}
		if sid >= 0:
			go["pos"] = sim.roads.sample_pos(sim.roads.segments[sid], 0.5)
		out.append(_tip("jam", 62.0 + (0.80 - float(st["traffic_flow"])) * 90.0, "traffic", AMBER, "길이 막힙니다", "소통률 %d%% — 가장 막히는 길로 안내합니다" % int(float(st["traffic_flow"]) * 100.0), "막힌 길 보기", go))
	if pop > 2500 and sim.metro_lines.is_empty() and sim.bus_lines.is_empty():
		out.append(_tip("bus", 54, "bus", BLUE, "버스 노선을 만들어 보세요", "대중교통이 늘면 도로와 공기가 함께 좋아집니다", "버스 노선", {"tool": ["transit", "bus", 0]}))
	# --- people ----------------------------------------------------------------------------------------------------
	if pop > 400 and float(st["happiness"]) < 0.52:
		out.append(_tip("park", 52, "park", GREEN, "시민이 지쳐 있습니다", "행복도 %d%% — 공원과 광장이 도움이 됩니다" % int(float(st["happiness"]) * 100.0), "공원 짓기", {"tool": ["park", "park", 0], "iv": "happiness"}))
	if float(st.get("poll_homes", 0.0)) > 0.02 and int(st.get("poll_n", 0)) >= 4:
		out.append(_tip("smoke", minf(76.0, 55.0 + 90.0 * float(st["poll_homes"])), "filter", AMBER, "매연에 시달리는 집 %d채" % int(st["poll_n"]), "원인 공장을 찾아 저감장치를 답니다", "원인 보기", {"alert": "pollution"}))
	if pop > 900 and _count(sim, "school") == 0 and sim.is_building_unlocked("school"):
		out.append(_tip("school", 57, "edu", BLUE, "학교가 없습니다", "아이들이 배울 곳이 필요합니다", "학교 짓기", {"tool": ["edu", "school", 0]}))
	# --- the long game ---------------------------------------------------------------------------------------------
	var pts := CityGrowth.points(sim)
	if pts > 0 and pop > 100:
		for id in CityGrowth.NODES.keys():
			if CityGrowth.why_not(sim, id) == "":
				out.append(_tip("growth", 49.0 + minf(12.0, float(pts)), "growth", GREEN, "발전 점수 %d점을 쓸 수 있습니다" % pts, "도시를 영구히 바꾸는 계획을 고르세요", "발전 계획", {"goals": 0}))
				break
	if CityPolitics.choosing(sim) and not CityPolitics.data(sim).has("ready"):
		if str(CityPolitics.data(sim)["why"]) == "vote":
			out.append(_tip("vote", 91, "vote", AMBER, "시장 선거까지 %d일" % CityPolitics.days_to_vote(sim), "예상 득표율 %d%% — 다음 임기 공약을 고르세요" % int(round(CityPolitics.forecast(sim))), "공약 고르기", {"goals": 4}))
		else:
			out.append(_tip("pledge", 56, "vote", GREEN, "시장 공약을 골라 주세요", "지키면 발전 점수와 표를 얻습니다", "공약 고르기", {"goals": 4}))
	elif CityPolitics.active(sim):
		var near := {}      # the pledge that is closest to being kept
		for p in CityPolitics.data(sim)["pledges"]:
			if not bool(p.get("kept", false)) and (near.is_empty() or CityPolitics.progress(sim, p) > CityPolitics.progress(sim, near)):
				near = p
		if not near.is_empty():
			var left := CityPolitics.days_to_vote(sim)
			out.append(_tip("keep", 59.0 if left < 14 else 44.0, "vote", BLUE, "공약: %s" % CityPolitics.text(near), "지금 %s · 선거까지 %d일" % [CityPolitics.amount(near["m"], CityPolitics.metric(sim, near["m"])), left], "공약 보기", {"goals": 4}))
	if GrandProjects.busy(sim).is_empty():
		var found := false
		for t in GrandProjects.TYPES:
			if GrandProjects.why_not(sim, t) == "" and int(st["treasury"]) >= int(CitySimulation.BUILDING_SPECS[t]["cost"]):
				out.append(_tip("grand", 48, "crane", AMBER, "국책 사업을 시작할 수 있습니다", GrandProjects.name_of(t), "살펴보기", {"goals": 1}))
				found = true
				break
		if not found:
			for b in sim.facilities():
				if GrandProjects.is_grand(b["type"]) and GrandProjects.ext_why_not(sim, b) == "":
					out.append(_tip("extend", 47, "crane", AMBER, "%s 증축할 수 있습니다" % Josa.on(GrandProjects.name_of(b["type"]), "을/를"), GrandProjects.EXT[b["type"]][GrandProjects.level(b)][0], "살펴보기", {"goals": 1, "grand": b["type"]}))
					break
	elif not GrandProjects.current(sim).is_empty() and bool(GrandProjects.current(sim)["gp"]["wait"]):
		var g := GrandProjects.current(sim)
		out.append(_tip("grand_wait", 68, "crane", RED, "%s 공사가 멈췄습니다" % GrandProjects.name_of(g["type"]), "예산 ₩%s이 필요합니다" % _n(GrandProjects.stage_cost(g)), "살펴보기", {"goals": 1}))
	out.sort_custom(func(a, b): return float(a["sev"]) > float(b["sev"]))
	return out.slice(0, most)

static func _count(sim: CitySimulation, t: String) -> int:
	var n := 0
	for b in sim.facilities():
		if b["type"] == t:
			n += 1
	return n

static func _name(t: String) -> String:
	return str(CitySimulation.BUILDING_SPECS[t]["name"]).split("(")[0].strip_edges() if CitySimulation.BUILDING_SPECS.has(t) else "발전소"

static func _mw(v: float) -> String:
	return "%sMW" % _n(maxf(1.0, v))
