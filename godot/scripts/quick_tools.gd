class_name QuickTools
extends Node

# Quick ways to everything the city has:
#   빠른 찾기 (Ctrl+F)          type a few letters — or just the first consonants (ㅅㅂㅅ → 소방서) — and press Enter
#   빠른 메뉴 (우클릭 · 길게 누르기)  a ring of what can be done with the thing under the pointer
#   스포이드 (C)                take the tool that makes what is under the pointer
#   저장한 시점 (Ctrl+1~9, Shift+1~9), 단축키 안내 (F10)

const CHO := "ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ"
const ROWS := 7

# tool category, item, tray tab, extra words to find it by ("" title: the building's own name)
const TOOLS := [
	["roads", "two_lane", 0, "왕복 2차선 도로", "길 2차로 골목", "road"], ["roads", "four_lane", 0, "왕복 4차선 도로", "길 4차로 대로", "road"],
	["roads", "expressway", 0, "도시고속도로", "간선 길", "road"], ["roads", "highway", 0, "고속도로", "길", "road"],
	["roads", "ramp", 0, "1차선 램프", "연결로 진출입로", "road"], ["roads", "bus_lane", 0, "버스전용도로", "길 중앙차로", "bus"],
	["roads", "pedestrian", 0, "보행자 도로", "길 산책 차 없는 거리", "person"],
	["roads", "roundabout_s", 1, "소형 회전교차로", "로터리", "rotate"], ["roads", "roundabout_l", 1, "대형 회전교차로", "로터리", "rotate"],
	["roads", "diamond_ic", 1, "다이아몬드 IC", "인터체인지 나들목 분기점", "road"], ["roads", "upgrade", 1, "도로 확장", "업그레이드 넓히기", "upgrade"],
	["roads", "oneway", 1, "일방통행", "방향", "traffic"], ["roads", "signal", 1, "교차로 신호", "신호등", "signal"],
	["zoning", "complex_S", 0, "아파트 단지 (소)", "주거 집", "complex"], ["zoning", "complex_M", 0, "아파트 단지 (중)", "주거 집", "complex"],
	["zoning", "complex_L", 0, "아파트 단지 (대)", "주거 집", "complex"], ["zoning", "zone_0", 0, "용도지역 해제", "지우기", "dezone"],
	["transit", "metro", 0, "지하철 노선", "전철 역", "metro"], ["transit", "bus", 0, "버스 노선", "정류장", "bus"],
	["transit", "transit_delete", 0, "노선 삭제", "지하철 버스 지우기", "dezone"],
	["power", "wind", 0, "", "전기 발전 풍력", "power"], ["power", "coal_plant", 0, "", "전기 발전 화력 석탄", "power"],
	["power", "solar", 0, "", "전기 발전 태양광", "power"], ["power", "gas_plant", 0, "", "전기 발전 가스", "power"],
	["power", "substation", 0, "", "전기", "power"], ["power", "uline_power", 0, "송전선", "전기 전선 철탑", "power"],
	["water", "water", 0, "", "물 취수 급수", "water"], ["water", "reservoir", 0, "", "물 배수지 급수", "water"], ["water", "kwater", 0, "", "물 정수 급수", "water"],
	["water", "uline_water", 0, "상수도관", "물 배관 파이프", "water"], ["water", "drain_pump", 0, "", "침수 홍수 빗물 펌프", "water"],
	["env", "landfill", 0, "", "쓰레기 매립", "recycle"], ["env", "incinerator", 0, "", "쓰레기 소각", "recycle"],
	["env", "sewage", 0, "", "하수 오수", "water"], ["env", "sewage_regional", 0, "", "하수 오수", "water"],
	["urban", "redevelop", 0, "재건축·재개발", "노후 정비", "age"], ["urban", "newtown", 0, "신도시 개발", "택지", "city"],
	["urban", "district_paint", 0, "지구(동) 지정", "행정구역 동네", "map"], ["urban", "cargo_terminal", 0, "", "물류 화물", "city"],
	["urban", "cargo_rail", 0, "", "물류 화물 기차", "bus"], ["urban", "seaport", 0, "", "항만 무역 배", "port"],
	["health", "hospital", 0, "", "의료 병원 진료", "health"], ["health", "welfare", 0, "", "노인 복지 고령", "health"], ["health", "community", 0, "", "주민 동사무소", "health"],
	["safety", "fire", 0, "", "소방 불 화재 119", "fire"], ["safety", "police", 0, "", "경찰 치안 범죄 112", "police"],
	["edu", "school", 0, "", "교육 학교 초등", "edu"], ["edu", "library", 0, "", "교육 책 도서", "edu"], ["edu", "university", 0, "", "교육 대학", "edu"],
	["park", "park", 0, "", "녹지 여가", "park"], ["park", "plaza", 0, "", "광장 분수 여가", "park"], ["park", "sports_park", 0, "", "운동장 체육 여가", "park"],
	["park", "botanical", 0, "", "식물 정원 여가", "park"], ["park", "market", 0, "", "시장 장터", "city"],
	["park", "tf_raise", 1, "지형 올리기", "땅 산 언덕 높이", "elevated"], ["park", "tf_lower", 1, "지형 낮추기", "땅 호수 파기", "tunnel"],
	["park", "tf_flatten", 1, "지형 평탄화", "땅 고르기", "ground"], ["park", "tf_smooth", 1, "경사 완만화", "땅 언덕", "curve"], ["park", "quay", 1, "강변 호안", "둑 제방 산책로", "water"],
	["park", "tree_pine", 2, "소나무 심기", "나무 숲", "park"], ["park", "tree_broad", 2, "활엽수 심기", "나무 숲", "park"],
	["park", "tree_cherry", 2, "벚나무 심기", "나무 벚꽃 가로수", "park"], ["park", "tree_erase", 2, "나무 지우기", "벌목", "dezone"],
	["landmark", "landmark", 0, "", "관광 타워", "landmark"], ["landmark", "airport", 0, "", "비행기 공항", "plane"], ["landmark", "ktx", 0, "", "기차 고속철 역", "bus"],
	["landmark", "ballpark", 0, "", "야구 경기", "park"], ["landmark", "rail_museum", 0, "", "박물관 철도 기차", "bus"], ["landmark", "convention", 0, "", "전시 회의 마이스", "city"],
]
const ZONE_WORDS := {1: "주거 집 주택", 7: "주거 집 빌라", 2: "주거 집 아파트", 8: "주거 상업 주상복합", 3: "상업 가게 상가", 4: "상업 백화점 번화가", 5: "업무 사무실 오피스 빌딩", 6: "공업 공장 산업"}

static var haptics := true

var main: Node                     # MainCity
var hud: SkylinesHUD
var cam: SkylinesCamera
var _items: Array = []             # {t, k, sub, icon, go}
# finder
var _find: PanelContainer
var _edit: LineEdit
var _list: VBoxContainer
var _hits: Array = []
var _sel := 0
var _recent: Array[String] = []
# ring menu
var _ring: Control
var _ring_btns: Array = []         # [Button, Callable]
var _ring_hold := false            # opened by a long press: sliding to an item and letting go picks it
var _ring_from := Vector2.ZERO
# shortcuts
var _keys: PanelContainer

func setup(m: Node) -> void:
	main = m
	hud = m.hud
	cam = m.cam
	_build_finder()
	_build_ring()
	_build_items()

# --- a tick for the finger ------------------------------------------------------------------------------------
static func buzz(ms: int = 18) -> void:
	if haptics and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)

# ---------------------------------------------------------------------------------------------------------------
# Finder
# ---------------------------------------------------------------------------------------------------------------
static func initials(s: String) -> String:
	var out := ""
	for i in range(s.length()):
		var c := s.unicode_at(i)
		out += CHO[(c - 0xAC00) / 588] if c >= 0xAC00 and c <= 0xD7A3 else s[i]
	return out

static func _plain(s: String) -> String:
	return s.to_lower().replace(" ", "").replace("·", "").replace("(", "").replace(")", "")

# How well a name answers the query: 0 = not at all
static func score(query: String, title: String, words: String = "") -> int:
	var q := _plain(query)
	if q == "":
		return 0
	var t := _plain(title)
	if t == q: return 100
	if t.begins_with(q): return 80
	if t.contains(q): return 60
	var only_cho := true
	for i in range(q.length()):
		if not CHO.contains(q[i]):
			only_cho = false
			break
	if only_cho:
		var ti := initials(t)
		if ti.begins_with(q): return 70
		if ti.contains(q): return 45
	if _plain(words).contains(q): return 40
	return 0

func _build_items() -> void:
	_items.clear()
	for e in TOOLS:
		var title: String = e[3] if e[3] != "" else str(CitySimulation.BUILDING_SPECS[e[1]]["name"])
		var cat: String = e[0]
		var key: String = e[1]
		var tab: int = e[2]
		_items.append({"t": title, "k": e[4], "sub": _cat_name(cat), "icon": e[5], "go": func(): open_item(cat, key, tab)})
	for z in ZoneGrid.ZONE_ORDER:
		var zi: Dictionary = ZoneGrid.ZONE_INFO[z]
		var zk := "zone_%d" % z
		_items.append({"t": str(zi["name"]), "k": str(zi["short"]) + " " + str(ZONE_WORDS.get(z, "")), "sub": "용도지역", "icon": SkylinesHUD.ZONE_ICONS.get(z, "zone"), "go": func(): open_item("zoning", zk, 0)})
	_items.append({"t": "철거", "k": "부수기 삭제 지우기 불도저", "sub": "도구 · B", "icon": "bulldoze", "go": func(): hud.select_tool_external("bulldoze")})
	for iv in SkylinesHUD.INFOVIEWS:
		if iv[0] == "none":
			continue
		var ivk: String = iv[0]
		_items.append({"t": "%s 보기" % iv[1], "k": "정보 뷰 지도 색", "sub": "정보 뷰", "icon": iv[2], "go": func(): hud.set_active_infoview(ivk); hud.infoview_changed.emit(ivk)})
	for p in [["예산 · 세금", "돈 재정 대출 세율", "money", "F1", "_econ_panel"], ["도시 등급", "마일스톤 인구 잠금", "milestone", "F2", "_ms_panel"],
			["도시 통계", "인구 그래프 집값", "chart", "F3", "_stats_panel"], ["대중교통 노선 관리", "버스 지하철 배차 요금", "bus", "F4", "_transit_panel"],
			["도시 시뮬레이터", "실험 가정 분석 스트레스", "level", "F6", "_sim_panel"], ["정책", "조례 법", "policy", "P", "_policy_panel"],
			["메뉴", "설정 저장 불러오기 새 도시 시나리오", "menu", "", "_menu_panel"]]:
		var field: String = p[4]
		_items.append({"t": p[0], "k": p[1], "sub": "창" + (" · " + p[3] if p[3] != "" else ""), "icon": p[2], "go": func():
			var pn: Control = hud.get(field)
			if pn != null and not pn.visible:
				hud._toggle_panel(pn)})
	for a in [["지도 · 토지 매입", "땅 사기 확장", "map", "M", func(): main._set_map_mode(true)], ["AI 비서", "챗봇 질문 도움", "chat", "T", func(): main.ai_panel.toggle(true)],
			["빠른 저장", "세이브", "save", "F5", func(): main._save_slot(SaveSystem.QUICK)], ["빠른 불러오기", "로드", "undo", "F9", func(): main._load_slot(SaveSystem.QUICK)],
			["실행 취소", "되돌리기", "undo", "Ctrl+Z", func(): main._undo()], ["다시 실행", "재실행", "rotate", "Ctrl+Y", func(): main._redo()],
			["시간대 조명 바꾸기", "낮 밤 석양 야경", "sun", "L", func(): main._cycle_lighting()], ["광역 · 도심 뷰", "전체 보기", "view", "V", func(): hud.toggle_view_preset()],
			["단축키 · 손동작 안내", "도움말 키보드 조작법", "info", "F10", func(): show_keys()], ["튜토리얼", "배우기 도움말 처음", "edu", "", func(): main._start_tutorial()]]:
		_items.append({"t": a[0], "k": a[1], "sub": "기능" + (" · " + a[3] if a[3] != "" else ""), "icon": a[2], "go": a[4]})

# Other parts of the game (photo mode, growth tree, ...) list themselves here
func add_item(title: String, words: String, sub: String, icon: String, go: Callable) -> void:
	_items.append({"t": title, "k": words, "sub": sub, "icon": icon, "go": go})

static func _cat_name(cat: String) -> String:
	for c in SkylinesHUD.CATEGORIES:
		if c[0] == cat:
			return c[1]
	return cat

func open_item(cat: String, key: String, tab: int = 0) -> void:
	if cat == "roads":
		hud._roads_tab = tab
	elif cat == "park":
		hud._park_tab = tab
	hud._active_cat = ""          # the same category may have another tab open
	hud.select_tool_item(cat, key)
	var b: Button = hud._item_buttons.get(key)
	if b != null and b.disabled:
		hud.toast("아직 잠겨 있습니다 — %s" % str(b.tooltip_text).split("\n")[0])
	elif hud._touch_ui:
		hud.call_deferred("set_tray_collapsed", true)

func _build_finder() -> void:
	_find = hud._panel(Color(0.05, 0.08, 0.13, 0.97), 16, 12)
	_find.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_find.offset_left = -270; _find.offset_right = 270; _find.offset_top = 74
	_find.z_index = 70
	_find.visible = false
	hud._root.add_child(hud._reg(_find))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_find.add_child(vb)
	_edit = LineEdit.new()
	_edit.placeholder_text = "무엇이든 찾기 — 건물·도구·정보·동네 (초성도 됩니다: ㅅㅂㅅ)"
	_edit.custom_minimum_size.y = 44
	_edit.add_theme_font_size_override("font_size", 17)
	_edit.text_changed.connect(func(_t): _refresh_find())
	_edit.text_submitted.connect(func(_t): _run(_sel))
	_edit.gui_input.connect(_find_key)
	vb.add_child(_edit)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 3)
	vb.add_child(_list)

func find_open() -> bool:
	return _find != null and _find.visible

func open_finder() -> void:
	close_ring()
	hud.close_panels()
	_find.custom_minimum_size.x = minf(540.0, hud.get_viewport().get_visible_rect().size.x - 32.0)
	_find.visible = true
	_edit.text = ""
	_edit.grab_focus()
	_refresh_find()

func close_finder() -> void:
	if _find.visible:
		_find.visible = false
		_edit.release_focus()

func _find_key(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed):
		return
	match (ev as InputEventKey).keycode:
		KEY_ESCAPE: close_finder()
		KEY_DOWN: _sel = mini(_sel + 1, _hits.size() - 1); _mark_sel()
		KEY_UP: _sel = maxi(_sel - 1, 0); _mark_sel()
		_: return
	_edit.accept_event()

func search(q: String) -> Array:
	var out: Array = []
	if q.strip_edges() == "":
		for t in _recent:
			for it in _items:
				if it["t"] == t:
					out.append(it)
		for t in ["왕복 2차선 도로", "용도지역 해제", "교통 보기", "예산 · 세금", "지도 · 토지 매입", "단축키 · 손동작 안내", "정책"]:
			for it in _items:
				if out.size() < ROWS and it["t"] == t and not out.has(it):
					out.append(it)
		return out
	var found: Array = []
	for it in _items:
		var s := score(q, it["t"], it["k"])
		if s > 0:
			found.append([s, it])
	var sim: CitySimulation = main.sim
	for i in range(1, 10):
		if saved_view(i).size() == 6 and score(q, "저장한 시점 %d" % i) > 0:
			var vi := i
			found.append([50, {"t": "저장한 시점 %d" % i, "sub": "Shift+%d" % i, "icon": "view", "go": func(): go_view(vi)}])
	for d in sim.districts.list:
		var ds := score(q, str(d.get("name", "")))
		if ds > 0:
			found.append([ds + 2, {"t": str(d["name"]), "sub": "동네로 이동", "icon": "map", "go": _go_district.bind(int(d["id"]))}])
	if _plain(q).length() >= 2:
		var n := 0
		for b in sim.buildings:
			var bs := score(q, str(b.get("name", "")))
			if bs >= 45:
				var bid: int = b["id"]
				found.append([bs - (0 if not b["zoned"] else 4), {"t": str(b["name"]), "sub": "건물로 이동", "icon": "city" if not b["zoned"] else "res", "go": func(): go_building(bid)}])
				n += 1
				if n >= 12:
					break
	found.sort_custom(func(a, b): return a[0] > b[0])
	for f in found:
		out.append(f[1])
		if out.size() >= ROWS:
			break
	return out

func _refresh_find() -> void:
	_hits = search(_edit.text)
	_sel = 0
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	if _hits.is_empty():
		_list.add_child(hud._label("찾는 것이 없습니다", 14, SkylinesHUD.TEXT_DIM))
	for i in range(_hits.size()):
		var it: Dictionary = _hits[i]
		var b := Button.new()
		b.custom_minimum_size.y = 40
		b.focus_mode = Control.FOCUS_NONE
		var hb := HBoxContainer.new()
		hb.set_anchors_preset(Control.PRESET_FULL_RECT)
		hb.offset_left = 10; hb.offset_right = -10
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_theme_constant_override("separation", 10)
		b.add_child(hb)
		var ic := UiIcons.new()
		ic.custom_minimum_size = Vector2(24, 24)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.set_icon(str(it["icon"]))
		hb.add_child(ic)
		var l := hud._label(str(it["t"]), 16)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		l.clip_text = true
		hb.add_child(l)
		var s := hud._label(str(it["sub"]), 13, SkylinesHUD.TEXT_DIM)
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(s)
		var idx := i
		b.pressed.connect(func(): _run(idx))
		_list.add_child(b)
	_mark_sel()
	var w := _find.custom_minimum_size.x
	_find.offset_left = -w * 0.5; _find.offset_right = w * 0.5
	_find.offset_bottom = _find.offset_top

func _mark_sel() -> void:
	for i in range(_list.get_child_count()):
		var b := _list.get_child(i) as Button
		if b != null:
			hud._style_btn(b, Color(0.10, 0.42, 0.62) if i == _sel else Color(0.10, 0.14, 0.20), 9)

func _run(i: int) -> void:
	if i < 0 or i >= _hits.size():
		return
	var it: Dictionary = _hits[i]
	close_finder()
	hud.ui_clicked.emit()
	_recent.erase(it["t"])
	_recent.push_front(it["t"])
	if _recent.size() > 4:
		_recent.pop_back()
	(it["go"] as Callable).call()

func go_building(bid: int) -> void:
	var b: Dictionary = main.sim.get_building(bid)
	if b.is_empty():
		return
	main._stop_follow(false)
	hud.reset_tools()
	cam.fly_to(b["pos"], clampf(float(b["h"]) * 2.6 + 90.0, 120.0, 900.0))
	hud.show_inspector(b)

func _go_district(id: int) -> void:
	var c := Vector3.ZERO
	var n := 0
	for b in main.sim.buildings:
		if main.sim.districts.at(b["pos"]) == id:
			c += b["pos"]
			n += 1
	if n > 0:
		cam.fly_to(c / float(n), 620.0)
	hud.show_district(id)

# ---------------------------------------------------------------------------------------------------------------
# Saved views (kept with the city)
# ---------------------------------------------------------------------------------------------------------------
func saved_view(i: int) -> Array:
	return (main.sim.state.get("views", {}) as Dictionary).get(str(i), [])

func store_view(i: int) -> void:
	if not main.sim.state.has("views"):
		main.sim.state["views"] = {}
	main.sim.state["views"][str(i)] = [cam.target.x, cam.target.y, cam.target.z, cam.yaw_deg, cam.pitch_deg, cam.distance]
	hud.toast("시점 %d 저장 — Shift+%d로 돌아옵니다" % [i, i])

func go_view(i: int) -> void:
	var v := saved_view(i)
	if v.size() != 6:
		hud.toast("저장한 시점 %s 없습니다 (Ctrl+%d로 저장)" % [Josa.on(str(i), "이/가"), i])
		return
	main._stop_follow(false)
	cam.fly_to(Vector3(v[0], v[1], v[2]), float(v[5]), float(v[3]), float(v[4]))

# ---------------------------------------------------------------------------------------------------------------
# Eyedropper
# ---------------------------------------------------------------------------------------------------------------
# The tool that makes this building / road. "" when there is none.
func pick_building_tool(b: Dictionary) -> bool:
	if bool(b.get("zoned", false)):
		var z := 0
		for cid in main.sim.zones.query_radius(b["pos"], maxf(float(b["w"]), float(b["d"])) * 0.5 + 6.0):
			var c: Dictionary = main.sim.zones.cells[cid]
			if int(c["bid"]) == int(b["id"]) and int(c["zone"]) > 0:
				z = int(c["zone"])
				break
		if z == 0:
			return false
		open_item("zoning", "zone_%d" % z)
		return true
	for e in TOOLS:
		if e[1] == str(b["type"]):
			open_item(e[0], e[1], e[2])
			main._build_yaw = float(b["yaw"])
			return true
	return false

func pick_road_tool(seg: Dictionary) -> void:
	var keys := {RoadNetwork.RoadType.TWO_LANE: "two_lane", RoadNetwork.RoadType.FOUR_LANE: "four_lane", RoadNetwork.RoadType.SIX_LANE_HIGHWAY: "highway",
		RoadNetwork.RoadType.EXPRESSWAY: "expressway", RoadNetwork.RoadType.RAMP: "ramp", RoadNetwork.RoadType.BUS_LANE: "bus_lane", RoadNetwork.RoadType.PEDESTRIAN: "pedestrian"}
	open_item("roads", str(keys.get(int(seg["type"]), "two_lane")), 0)

func eyedropper(at: Vector2) -> void:
	var u := under(at)
	var ok := false
	if u.has("b"):
		ok = pick_building_tool(u["b"])
	elif u.has("seg"):
		pick_road_tool(u["seg"])
		ok = true
	if ok:
		buzz()
		hud.toast("스포이드: %s" % hud._active_item_label)
	else:
		hud.toast("같은 것을 지을 수 있는 건물이나 도로를 가리키세요")

# What is under the pointer: {b} | {seg} | {} plus the ground position
func under(at: Vector2) -> Dictionary:
	var out := {}
	var hit: Dictionary = main._raycast_ground(at)
	if hit["hit"]:
		out["pos"] = hit["pos"]
	var b: Dictionary = main._pick_building(at)
	if not b.is_empty():
		out["b"] = b
		return out
	if hit["hit"]:
		var on: Dictionary = main.sim.roads.nearest_on_segments(hit["pos"], 14.0)
		if not on.is_empty():
			var seg: Dictionary = main.sim.roads.segments[on["seg_id"]]
			if float(on["dist"]) <= RoadNetwork.half_total_width(seg["type"]) + 3.0:
				out["seg"] = seg
	return out

# ---------------------------------------------------------------------------------------------------------------
# Ring menu
# ---------------------------------------------------------------------------------------------------------------
func _build_ring() -> void:
	_ring = Control.new()
	_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ring.mouse_filter = Control.MOUSE_FILTER_STOP
	_ring.z_index = 65
	_ring.visible = false
	_ring.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton or ev is InputEventScreenTouch) and ev.pressed:
			close_ring()
			_ring.accept_event())
	hud._root.add_child(hud._reg(_ring))

func ring_open() -> bool:
	return _ring != null and _ring.visible

func close_ring() -> bool:
	if not ring_open():
		return false
	_ring.visible = false
	_ring_hold = false
	return true

func open_ring(at: Vector2, held: bool = false) -> void:
	var u := under(at)
	var sim: CitySimulation = main.sim
	var acts: Array = []           # [icon, label, Callable, colour]
	var title := "빈 땅"
	if u.has("b"):
		var b: Dictionary = u["b"]
		var bid: int = b["id"]
		title = str(b["name"]) if str(b.get("name", "")) != "" else str(CitySimulation.BUILDING_SPECS[b["type"]]["name"])
		acts.append(["info", "정보", func(): hud.show_inspector(sim.get_building(bid))])
		acts.append(["view", "가까이", func(): go_building(bid)])
		acts.append(["sample_h", "같은 것 짓기", func(): eyedropper_of(sim.get_building(bid))])
		if sim.can_relocate(b):
			acts.append(["move", "옮기기", func(): hud.relocate_building_requested.emit(bid)])
		acts.append(["bus", "오가는 길", func(): hud.show_inspector(sim.get_building(bid)); main._set_building_routes(bid, true)])
		acts.append(["bulldoze", "철거", func(): hud.bulldoze_building_requested.emit(bid); main._after_undoable(), Color(0.55, 0.15, 0.16)])
	elif u.has("seg"):
		var seg: Dictionary = u["seg"]
		var sid: int = seg["id"]
		title = str(RoadNetwork.ROAD_SPECS[seg["type"]]["name"])
		acts.append(["info", "정보", func(): main._select_road(sid)])
		acts.append(["sample_h", "같은 길 놓기", func(): if sim.roads.segments.has(sid): pick_road_tool(sim.roads.segments[sid])])
		acts.append(["upgrade", "도로 확장", func(): open_item("roads", "upgrade", 1)])
		acts.append(["traffic", "일방통행", func(): hud.road_oneway_requested.emit(sid)])
		acts.append(["signal", "교차로 신호", func(): open_item("roads", "signal", 1)])
		acts.append(["bulldoze", "철거", func(): hud.road_bulldoze_requested.emit(sid), Color(0.55, 0.15, 0.16)])
	else:
		acts.append(["road", "도로", func(): hud.select_tool_external("roads")])
		acts.append(["zone", "용도지역", func(): hud.select_tool_external("zoning")])
		acts.append(["park", "공원", func(): open_item("park", "park", 0)])
		acts.append(["bus", "대중교통", func(): hud.select_tool_external("transit")])
		acts.append(["ground", "지형", func(): open_item("park", "tf_raise", 1)])
		if u.has("pos"):
			var gp: Vector3 = u["pos"]
			acts.append(["view", "가까이", func(): cam.fly_to(gp, maxf(cam.distance * 0.4, 90.0))])
	acts.append(["search", "찾기", open_finder])
	_show_ring(at, title, acts, held)

func eyedropper_of(b: Dictionary) -> void:
	if b.is_empty() or not pick_building_tool(b):
		hud.toast("이 건물은 직접 지을 수 없습니다")

func _show_ring(at: Vector2, title: String, acts: Array, held: bool) -> void:
	for c in _ring.get_children():
		_ring.remove_child(c)
		c.queue_free()
	_ring_btns.clear()
	hud.hide_tooltip()
	var vp := hud.get_viewport().get_visible_rect().size
	var big: bool = hud.compact or held
	var r := 104.0 if big else 88.0
	var bs := 64.0 if big else 54.0
	var c := Vector2(clampf(at.x, r + 60.0, vp.x - r - 60.0), clampf(at.y, r + 50.0, vp.y - r - 66.0))
	_ring_from = at
	_ring_hold = held
	# a soft dark disc behind the items keeps the names readable over any picture
	var disc := Panel.new()
	var ds := StyleBoxFlat.new()
	ds.bg_color = Color(0.02, 0.05, 0.10, 0.62)
	ds.set_corner_radius_all(int(r + bs))
	ds.shadow_color = Color(0.02, 0.05, 0.10, 0.45)
	ds.shadow_size = 26
	disc.add_theme_stylebox_override("panel", ds)
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.size = Vector2.ONE * (r + bs * 0.5 + 12.0) * 2.0
	disc.position = c - disc.size * 0.5 + Vector2(0, 5)
	_ring.add_child(disc)
	var hub := hud._panel(Color(0.05, 0.08, 0.13, 0.94), 20, 8)
	hub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hl := hud._label(title, 13, Color(0.80, 0.92, 1.0))
	hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hl.custom_minimum_size = Vector2(92 if big else 82, 30)
	hub.add_child(hl)
	_ring.add_child(hub)
	hub.reset_size()
	hub.position = c - hub.get_combined_minimum_size() * 0.5
	for i in range(acts.size()):
		var a: Array = acts[i]
		var ang := -PI * 0.5 + TAU * float(i) / float(acts.size())
		var p := c + Vector2(cos(ang), sin(ang)) * r
		var bg: Color = a[3] if a.size() > 3 else Color(0.09, 0.24, 0.36, 0.97)
		var b := hud._icon_btn(a[0], Vector2(bs, bs), a[1], bg)
		hud._style_btn(b, bg, int(bs * 0.5))
		b.size = Vector2(bs, bs)
		b.position = c - b.size * 0.5
		b.pivot_offset = b.size * 0.5
		b.scale = Vector2(0.4, 0.4)
		_ring.add_child(b)
		var l := hud._label(a[1], 12)
		l.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.08, 0.95))
		l.add_theme_constant_override("outline_size", 6)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size.x = 96
		l.position = Vector2(bs * 0.5 - 48.0, bs - 3.0)
		b.add_child(l)
		var cb: Callable = a[2]
		b.pressed.connect(func(): _pick_ring(cb))
		_ring_btns.append([b, cb])
		var tw := b.create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(b, "position", p - b.size * 0.5, 0.16)
		tw.tween_property(b, "scale", Vector2.ONE, 0.16)
	_ring.visible = true

func _pick_ring(cb: Callable) -> void:
	close_ring()
	buzz(12)
	cb.call()

# A long press keeps the finger down: slide onto an item and let go
func _input(event: InputEvent) -> void:
	if not _ring_hold or not ring_open():
		return
	if event is InputEventScreenDrag:
		for rb in _ring_btns:
			(rb[0] as Button).modulate = Color(1.5, 1.5, 1.5) if (rb[0] as Button).get_global_rect().grow(8.0).has_point(event.position) else Color.WHITE
	elif event is InputEventScreenTouch and not event.pressed:
		_ring_hold = false
		for rb in _ring_btns:
			if (rb[0] as Button).get_global_rect().grow(8.0).has_point(event.position) and event.position.distance_to(_ring_from) > 24.0:
				_pick_ring(rb[1])
				return

# ---------------------------------------------------------------------------------------------------------------
# Shortcuts
# ---------------------------------------------------------------------------------------------------------------
const KEY_ROWS := [
	["둘러보기", [["왼쪽 드래그 · WASD", "이동 (놓으면 미끄러집니다)"], ["오른쪽 드래그 · Q E", "돌리기 · 기울이기"], ["휠 · Z X", "커서 쪽으로 확대·축소"], ["더블클릭", "그곳으로 다가가기"],
		["F", "선택한 건물로 이동"], ["V", "광역 뷰 ↔ 도심 뷰"], ["Ctrl+1~9 / Shift+1~9", "시점 저장 / 돌아가기"], ["Shift", "누르는 동안 빠르게 이동"]]],
	["짓기", [["Ctrl+F · /", "무엇이든 찾기 (초성 검색)"], ["오른쪽 클릭", "빠른 메뉴"], ["C", "스포이드: 가리킨 것과 같은 도구"], ["R", "건물 돌리기"], ["B", "철거"],
		["Page Up / Down", "고가도로 / 터널"], ["Shift+클릭", "도로 자유 각도"], ["Ctrl+Z / Ctrl+Y", "실행 취소 / 다시 실행"], ["Esc", "취소 · 닫기"]]],
	["도시 운영", [["Space · 1 2 3", "일시정지 · 속도"], ["F1 · F2 · F3 · F4", "예산 · 등급 · 통계 · 노선"], ["G · J · K", "발전 계획 · 업적 · 국책 사업"], ["I · P · M", "정보 뷰 · 정책 · 지도"], ["T · F6", "AI 비서 · 시뮬레이터"],
		["L", "낮 · 석양 · 밤"], ["F8", "사진 모드"], ["F5 / F9", "빠른 저장 / 불러오기"], ["F10", "이 안내"]]],
]
const TOUCH_ROWS := [
	["한 손가락", [["끌기", "이동 (놓으면 미끄러집니다)"], ["두 번 두드리기", "그곳으로 다가가기"], ["두 번 두드리고 끌기", "한 손으로 확대·축소"], ["길게 누르기", "빠른 메뉴 (밀어서 고르기)"], ["두드리기", "건물 · 도로 · 시민 정보"]]],
	["두 손가락", [["벌리기 · 모으기", "확대 · 축소"], ["비틀기", "돌리기"], ["나란히 위아래로", "기울이기"], ["함께 끌기", "이동 (도구를 든 채로도)"]]],
	["도구를 들었을 때", [["끌기", "칠하기 · 미리보기 옮기기"], ["✓ / ✕ 버튼", "확정 / 취소"], ["↻ 버튼", "돌리기"], ["이동 버튼", "한 손가락 이동으로 바꾸기"]]],
]

func show_keys() -> void:
	if _keys != null and _keys.visible:
		close_keys()
		return
	if _keys == null:
		_build_keys()
	hud.close_panels()
	_keys.visible = true
	hud.fit_now(_keys)

func close_keys() -> bool:
	if _keys == null or not _keys.visible:
		return false
	_keys.visible = false
	return true

func _build_keys() -> void:
	_keys = hud._panel(Color(0.05, 0.08, 0.13, 0.97), 16, 16)
	_keys.set_anchors_preset(Control.PRESET_CENTER)
	_keys.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_keys.grow_vertical = Control.GROW_DIRECTION_BOTH
	_keys.z_index = 68
	hud._root.add_child(hud._reg(_keys))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_keys.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var t := hud._label("손동작 안내" if hud._touch_ui else "단축키 안내", 18, Color(0.80, 0.92, 1.0))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var x := hud._icon_btn("close", Vector2(32, 32), "닫기", Color(0.5, 0.16, 0.18))
	x.pressed.connect(close_keys)
	head.add_child(x)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 26)
	vb.add_child(cols)
	for grp in (TOUCH_ROWS if hud._touch_ui else KEY_ROWS):
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 5)
		cols.add_child(col)
		col.add_child(hud._label(grp[0], 14, Color(1.0, 0.84, 0.45)))
		for row in grp[1]:
			var k := hud._label(row[0], 13, Color(0.55, 0.86, 1.0))
			col.add_child(k)
			var d := hud._label(row[1], 12, Color(0.86, 0.91, 0.97))
			col.add_child(d)

func cancel() -> bool:
	if ring_open():
		return close_ring()
	if find_open():
		close_finder()
		return true
	return close_keys()
