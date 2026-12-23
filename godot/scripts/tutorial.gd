class_name Tutorial
extends RefCounted

# Interactive, detailed step-by-step guided tutorial for PC and Mobile.
# Each step provides:
#   - PC & mobile-specific numbered instructions
#   - Real-time progress checklist & diagnostic hints
#   - Target HUD button highlight key
#   - 1-click helper action ("도구/창 바로 열기")
#   - Recommended 3D world focus position (beacon + camera jump)

var steps: Array = []
var idx: int = 0
var _base: Dictionary = {}

func _init() -> void:
	steps = [
		{
			"id": "camera",
			"title": "화면 움직여 보기",
			"summary": "도시를 살펴볼 수 있도록 카메라를 한 번 움직여 보세요.",
			"steps_pc": [
				"1. 마우스 휠을 굴려 지도를 확대·축소해 보세요.",
				"2. WASD 키(또는 방향키)로 지도를 이동해 보세요.",
				"3. 마우스 우클릭 드래그로 카메라 각도를 돌려 보세요."
			],
			"steps_mobile": [
				"1. 한 손가락으로 지도를 드래그해 화면을 이동해 보세요.",
				"2. 두 손가락을 벌리거나 오므려 확대·축소해 보세요.",
				"3. 두 손가락을 함께 돌려 카메라 방향을 회전해 보세요."
			],
			"tip": "고속도로 진입로(노란 빛기둥 위치)에서 도시가 시작됩니다. 언제든 [◎ 위치 보기]를 누르면 추천 위치로 이동합니다.",
			"highlight": "",
			"action_id": "",
			"action_label": "",
			"focus_kind": "starter_road",
			"check": "camera"
		},
		{
			"id": "roads",
			"title": "고속도로에 첫 도로 잇기",
			"summary": "진입로 끝에서 도로를 2구간 이상 이어 마을 뼈대를 만드세요.",
			"steps_pc": [
				"1. 하단 노랗게 빛나는 [도로] 버튼을 누르거나 아래 [도로 도구 열기]를 누르세요.",
				"2. 노란 빛기둥이 표시된 진입로 끝을 1번 클릭해 시작점을 잡으세요.",
				"3. 원하는 방향으로 마우스를 옮긴 뒤 1번 더 클릭하면 도로가 깔립니다. (2구간 이상)"
			],
			"steps_mobile": [
				"1. 하단 [도로]에서 '왕복 2차선'을 고르면 메뉴가 자동으로 접혀 화면이 넓어집니다.",
				"2. 노란 빛기둥(진입로 끝)을 탭해 시작점을 잡고, 뻗어 나갈 곳을 탭해 도로를 놓으세요.",
				"3. 화면을 옮기고 싶을 땐 오른쪽 [이동(십자)] 버튼으로 잠시 전환하세요. (2구간 이상)"
			],
			"tip": "도로를 깔면 양옆에 자동으로 용도지역 격자(네모 칸)가 생기고, 전기·상수도도 도로를 따라 자동 전달됩니다.",
			"highlight": "roads",
			"action_id": "open_roads",
			"action_label": "▶ 도로 도구 바로 열기",
			"focus_kind": "starter_road",
			"check": "roads"
		},
		{
			"id": "res",
			"title": "주거 구역(집) 지정하기",
			"summary": "시민이 살 집을 지을 '1종 주거' 구역을 16칸 이상 칠하세요.",
			"steps_pc": [
				"1. 하단 [용도지역] → '1종 주거'(노랑)를 선택하세요.",
				"2. 도로 양옆에 생긴 격자 칸 위를 좌클릭 드래그(사각형 영역)로 칠하세요.",
				"3. 노란색 주거 구역이 16칸 이상 채워지면 자동으로 다음 단계로 넘어갑니다."
			],
			"steps_mobile": [
				"1. 하단 [용도지역] → '1종 주거'(노랑)를 선택하세요. (메뉴는 자동으로 접힙니다)",
				"2. 도로 옆 격자 위를 한 손가락으로 드래그하면 사각형 영역이 한 번에 칠해집니다.",
				"3. 노란색 주거 구역을 16칸 이상 지정해 주세요."
			],
			"tip": "용도지역을 칠해 두면 전·수도가 들어오는 즉시 주민들이 입주해 건물을 직접 짓습니다. 실수했다면 '해제'나 실행 취소(Ctrl+Z)를 쓰세요.",
			"highlight": "zoning",
			"action_id": "open_zoning_res",
			"action_label": "▶ 1종 주거 바로 선택",
			"focus_kind": "zone_road",
			"check": "res"
		},
		{
			"id": "jobs",
			"title": "상가와 일터 만들기",
			"summary": "주민이 장을 보고 일할 '근린상업'과 '준공업'을 각 6칸 이상 지정하세요.",
			"steps_pc": [
				"1. [용도지역]에서 '근린상업'(분홍)을 골라 주거지 근처 도로변에 6칸 이상 칠하세요.",
				"2. 이어서 '준공업'(보라)을 골라 주거지와 살짝 떨어진 도로변에 6칸 이상 칠하세요."
			],
			"steps_mobile": [
				"1. 하단 [▲ 메뉴 열기]를 눌러 '근린상업'(분홍)을 고르고 도로변에 6칸 이상 드래그하세요.",
				"2. 다시 [▲ 메뉴 열기] → '준공업'(보라)을 골라 주거지에서 조금 떨어진 곳에 6칸 이상 칠하세요."
			],
			"tip": "공업 지역은 미세먼지와 소음을 냅니다. 주거지와 한 블록 이상 떨어뜨려 배치하면 주민 행복도가 높아집니다.",
			"highlight": "zoning",
			"action_id": "open_zoning_com",
			"action_label": "▶ 근린상업 바로 선택",
			"focus_kind": "zone_road",
			"check": "jobs"
		},
		{
			"id": "power",
			"title": "전력 공급 · 송전선 연결",
			"summary": "풍력 발전기를 지어 마을 도로망에 전기를 연결하세요.",
			"steps_pc": [
				"1. 하단 [전력] → '풍력 발전기'를 선택하세요.",
				"2. 도로 바로 옆 빈 땅(초록 미리보기)을 클릭해 설치하세요.",
				"3. 도로와 멀리 지었다면 [전력] → '송전선'으로 발전소와 도로를 이어 주세요."
			],
			"steps_mobile": [
				"1. 하단 [전력] → '풍력 발전기'를 선택하세요.",
				"2. 도로 바로 옆 초록색으로 표시되는 빈 땅을 탭해 설치하세요.",
				"3. 멀리 지어 전기가 안 닿으면 [전력] → '송전선'으로 발전소와 도로를 연결하세요."
			],
			"tip": "송전선이 하늘색(전류 펄스 이동)이면 정상 통전, 주황/빨강이면 한쪽 끝이나 발전소가 미연결 상태입니다!",
			"highlight": "power",
			"action_id": "open_power_wind",
			"action_label": "▶ 풍력 발전기 바로 선택",
			"focus_kind": "power_spot",
			"check": "power"
		},
		{
			"id": "water",
			"title": "강가에 취수장 짓기",
			"summary": "강변에 취수장을 세우고 도로와 연결해 수도를 공급하세요.",
			"steps_pc": [
				"1. 아래 [◎ 위치 보기]를 눌러 강가 추천 위치(빛기둥)를 확인하세요.",
				"2. 하단 [수도] → '취수장'을 선택해 강가 초록색 위치에 설치하세요.",
				"3. 마을 도로와 멀다면 도로를 취수장 근처까지 잇거나 [수도] → '상수도관'으로 연결하세요."
			],
			"steps_mobile": [
				"1. 아래 [◎ 위치 보기]를 누르면 강가 추천 위치로 화면이 이동합니다.",
				"2. 하단 [수도] → '취수장'을 골라 강가 빛기둥 근처 초록 위치에 탭해 설치하세요.",
				"3. 취수장까지 도로를 잇거나 [수도] → '상수도관'으로 마을 도로와 연결하세요."
			],
			"tip": "상수도관은 도로 아래에 자동 매설됩니다. 수압은 취수장에서 2.4km까지 닿고, 멀어지면 '배수지'로 수압을 보강합니다.",
			"highlight": "water",
			"action_id": "open_water_pump",
			"action_label": "▶ 취수장 바로 선택",
			"focus_kind": "river_spot",
			"check": "water"
		},
		{
			"id": "pop",
			"title": "시간을 돌려 도시 키우기",
			"summary": "시간 배속을 올리고 건물이 올라오며 인구 150명이 될 때까지 지켜보세요.",
			"steps_pc": [
				"1. 좌측 하단의 ▶▶(빠르게, 키 2) 또는 ▶▶▶(매우 빠르게, 키 3) 버튼을 누르세요.",
				"2. 주거·상업·공업 건물이 차례로 들어서며 인구가 150명에 도달할 때까지 기다리세요.",
				"3. 인구가 안 늘면 하단 RCI 수요 막대(주·상·공)를 보고 부족한 구역을 조금 더 칠하세요."
			],
			"steps_mobile": [
				"1. 좌측 하단의 ▶▶(빠르게) 버튼이나 아래 [▶▶ 2.5배속 켜기]를 누르세요.",
				"2. 건물이 지어지며 인구가 150명이 될 때까지 잠시 지켜보세요.",
				"3. 정전·단수 아이콘이 뜨면 도로 연결 또는 송전선·상수도관 연결을 확인하세요."
			],
			"tip": "건물이나 걷고 있는 시민·달리는 차량을 클릭/탭하면 행복도·이동 경로·세부 상태 인스펙터를 바로 볼 수 있습니다.",
			"highlight": "speed",
			"action_id": "speed_fast",
			"action_label": "▶▶ 2.5배속 바로 켜기",
			"focus_kind": "city_center",
			"check": "pop"
		},
		{
			"id": "infoview",
			"title": "정보 뷰로 도시 진단하기",
			"summary": "전력·수도·교통·지가 등 도시 상태를 색깔 지도로 한눈에 확인해 보세요.",
			"steps_pc": [
				"1. 좌측 상단의 눈 아이콘(단축키 I)을 클릭하세요.",
				"2. '전력', '수도', '지가', '행복도' 중 하나를 눌러 도시 색깔 변화를 확인해 보세요."
			],
			"steps_mobile": [
				"1. 좌측 상단의 파란 눈 아이콘을 탭하거나 아래 [▶ 정보 뷰 열기]를 누르세요.",
				"2. '전력', '수도', '지가', '행복도' 중 아무 항목이나 탭해 보세요."
			],
			"tip": "도시 문제가 생겼을 때 정보 뷰를 켜면 어디가 정전·단수·교통체증인지 즉시 빨간색으로 찾을 수 있습니다.",
			"highlight": "infoview",
			"action_id": "open_infoview",
			"action_label": "▶ 정보 뷰 바로 열기",
			"focus_kind": "city_center",
			"check": "infoview"
		},
		{
			"id": "econ",
			"title": "예산과 세율 관리하기",
			"summary": "예산 창을 열어 하루 수입·지출과 세율, 대출 기능을 확인하세요.",
			"steps_pc": [
				"1. 좌측 상단 ₩ 아이콘(단축키 F1)을 클릭해 예산 창을 여세요.",
				"2. 주·상·공·업 세율 슬라이더와 전력·수도 유지비, 은행 대출 탭을 둘러보세요."
			],
			"steps_mobile": [
				"1. 좌측 상단 ₩ 아이콘을 탭하거나 아래 [₩ 예산 창 열기]를 누르세요.",
				"2. 일일 세입·유지비와 세율 조정, 긴급 자금이 필요할 때 쓰는 은행 대출을 확인하세요."
			],
			"tip": "세율은 기본 9%가 안정적입니다. 12%를 넘기면 시민 불만과 이탈이 급증하므로, 자금이 급할 땐 은행 대출을 활용하세요.",
			"highlight": "econ",
			"action_id": "open_econ",
			"action_label": "₩ 예산 창 바로 열기",
			"focus_kind": "",
			"check": "econ"
		},
		{
			"id": "policy",
			"title": "정책과 도시 통계 확인",
			"summary": "도시 정책과 통계 창을 열어 장기 운영 도구를 익혀 보세요.",
			"steps_pc": [
				"1. 좌측 상단의 정책 아이콘(키 P) 또는 도시 통계 아이콘(키 F3)을 누르세요.",
				"2. 분리수거·대중교통 무료·미세먼지 저감 등 도시 정책을 확인해 보세요."
			],
			"steps_mobile": [
				"1. 우측 상단 [더보기]에서 [정책]이나 [도시 통계]를 탭하거나 아래 버튼을 누르세요.",
				"2. 도시 전체에 적용할 정책과 인구·집값·환경 그래프를 확인해 보세요."
			],
			"tip": "정책은 도시 전체뿐만 아니라 [도시개발]에서 '○○동' 지구를 그려 동네별로 다르게 적용할 수도 있습니다.",
			"highlight": "policy",
			"action_id": "open_policy",
			"action_label": "▶ 정책 창 바로 열기",
			"focus_kind": "",
			"check": "policy"
		},
		{
			"id": "end",
			"title": "튜토리얼 완료 · 실전 팁",
			"summary": "축하합니다! 이제 자유롭게 나만의 메트로폴리스를 키워 보세요.",
			"steps_pc": [
				"• 도시 등급(F2)이 오르면 소방서·병원·학교·물재생센터(하수)·지하철·공항이 차례로 해금됩니다.",
				"• 인구가 늘어 땅이 좁아지면 지도(M)에서 인접 토지를 매입해 확장할 수 있습니다.",
				"• 우측 상단 메뉴 버튼에서 홍수 대비·신도시 건설 같은 시나리오에도 도전해 보세요!"
			],
			"steps_mobile": [
				"• 도시 등급(깃발 아이콘)이 오르면 소방서·병원·학교·하수처리장·지하철·공항이 해금됩니다.",
				"• 땅이 좁아지면 우측 상단 [더보기] → [지도 · 토지]에서 인접 토지를 매입해 도시를 넓힐 수 있습니다.",
				"• 우측 상단 메뉴 버튼에서 다양한 시나리오와 세이브 백업/복원도 이용해 보세요!"
			],
			"tip": "소방서·병원·경찰서는 차량이 도로로 출동하므로 동네 가까이 배치해야 골든타임을 지킬 수 있습니다.",
			"highlight": "",
			"action_id": "",
			"action_label": "",
			"focus_kind": "",
			"check": "end"
		}
	]

func start(main: Node) -> void:
	idx = 0
	_capture(main)

func current() -> Dictionary:
	return steps[clampi(idx, 0, steps.size() - 1)]

func finished() -> bool:
	return idx >= steps.size()

func is_first() -> bool:
	return idx <= 0

func is_last() -> bool:
	return idx >= steps.size() - 1

func advance(main: Node) -> void:
	idx += 1
	_capture(main)

func prev(main: Node) -> void:
	idx = maxi(0, idx - 1)
	_capture(main)

func _capture(main: Node) -> void:
	var sim: CitySimulation = main.sim
	_base = {
		"segs": sim.roads.segments.size(),
		"cam_t": main.cam.target,
		"cam_d": main.cam.distance,
		"cam_y": main.cam.yaw_deg
	}

func _zone_cells(sim: CitySimulation, zones: Array) -> int:
	var n := 0
	for c in sim.zones.cells.values():
		if zones.has(c["zone"]):
			n += 1
	return n

func _seg_endpoints(sim: CitySimulation, sg: Dictionary) -> Array:
	var sid: int = int(sg.get("start_id", -1))
	var eid: int = int(sg.get("end_id", -1))
	if sim.roads.nodes.has(sid) and sim.roads.nodes.has(eid):
		return [sim.roads.nodes[sid]["pos"] as Vector3, sim.roads.nodes[eid]["pos"] as Vector3]
	return []

func _has_powered_road_or_bld(sim: CitySimulation) -> bool:
	sim.util.update(sim)
	for sg in sim.roads.segments.values():
		if bool(sg.get("regional", false)):
			continue
		var pts := _seg_endpoints(sim, sg)
		if pts.size() < 2:
			continue
		var mid: Vector3 = (pts[0] as Vector3).lerp(pts[1] as Vector3, 0.5)
		var st := sim.util.point_power_status(sim, mid)
		if bool(st.get("energized", false)):
			return true
	return false

func _has_water_connected_road(sim: CitySimulation) -> bool:
	sim.util.update(sim)
	for sg in sim.roads.segments.values():
		if bool(sg.get("regional", false)):
			continue
		var n0: int = int(sg["start_id"])
		var n1: int = int(sg["end_id"])
		if sim.util._wdist.has(n0) or sim.util._wdist.has(n1):
			return true
	return false

func _count_bld(sim: CitySimulation, types: Array) -> int:
	var n := 0
	for b in sim.buildings:
		if b["status"] == "active" and types.has(str(b["type"])):
			n += 1
	return n

# Compute recommended 3D world coordinate for the current step's glowing beacon & camera focus
func focus_world_pos(main: Node) -> Vector3:
	var kind: String = str(current().get("focus_kind", ""))
	if kind == "":
		return Vector3.INF
	var sim: CitySimulation = main.sim
	var cx: float = TerrainField.WORLD_CENTER
	var cz: float = TerrainField.WORLD_CENTER
	match kind:
		"starter_road":
			var p := Vector3(cx - 175.0, 0.0, cz + 140.0)
			for sg in sim.roads.segments.values():
				if not bool(sg.get("regional", false)):
					var pts := _seg_endpoints(sim, sg)
					if pts.size() >= 2:
						p = pts[1]
						break
			p.y = TerrainField.sample_height(p.x, p.z)
			return p
		"zone_road":
			var best := Vector3(cx - 175.0, 0.0, cz + 150.0)
			var best_id := -1
			for sg in sim.roads.segments.values():
				if bool(sg.get("regional", false)):
					continue
				var pts := _seg_endpoints(sim, sg)
				if pts.size() >= 2 and int(sg["id"]) > best_id:
					best_id = int(sg["id"])
					best = (pts[0] as Vector3).lerp(pts[1] as Vector3, 0.5)
			best.y = TerrainField.sample_height(best.x, best.z)
			return best
		"power_spot":
			var anchor := Vector3(cx - 175.0, 0.0, cz + 165.0)
			for sg in sim.roads.segments.values():
				if not bool(sg.get("regional", false)):
					var pts := _seg_endpoints(sim, sg)
					if pts.size() >= 2:
						anchor = (pts[0] as Vector3).lerp(pts[1] as Vector3, 0.5)
						break
			for off in [Vector2(-32, 0), Vector2(32, 0), Vector2(0, -32), Vector2(0, 32), Vector2(-46, -24), Vector2(46, 24)]:
				var cand := Vector3(anchor.x + off.x, 0.0, anchor.z + off.y)
				cand.y = TerrainField.sample_height(cand.x, cand.z)
				if bool(sim.evaluate_placement("wind", cand, 0.0).get("valid", false)):
					return cand
			anchor.y = TerrainField.sample_height(anchor.x, anchor.z)
			return anchor + Vector3(-28.0, 0.0, 0.0)
		"river_spot":
			# Scan along the west bank near the starter city for an exact valid water pump site
			for dz in [160.0, 120.0, 200.0, 80.0, 240.0, 40.0, 280.0]:
				var wz: float = cz + float(dz)
				var rcx: float = TerrainField.river_center_x(wz)
				for dx in range(25, 190, 8):
					for sign_x in [-1.0, 1.0]:
						var wx: float = rcx + float(sign_x) * float(dx)
						var cand := Vector3(wx, TerrainField.sample_height(wx, wz), wz)
						if bool(sim.evaluate_placement("water", cand, 0.0).get("valid", false)):
							return cand
			var fb := Vector3(cx - 60.0, 0.0, cz + 150.0)
			fb.y = TerrainField.sample_height(fb.x, fb.z)
			return fb
		"city_center":
			var acc := Vector3.ZERO
			var cnt := 0
			for b in sim.buildings:
				if bool(b.get("zoned", false)):
					acc += b["pos"] as Vector3
					cnt += 1
			if cnt > 0:
				var c := acc / float(cnt)
				c.y = TerrainField.sample_height(c.x, c.z)
				return c
			var p0 := Vector3(cx - 175.0, 0.0, cz + 160.0)
			p0.y = TerrainField.sample_height(p0.x, p0.z)
			return p0
	return Vector3.INF

# Detailed live progress for UI checklist, progress bar, and contextual diagnostic hint
func progress(main: Node) -> Dictionary:
	if finished():
		return {"done": false, "ratio": 1.0, "checklist": [], "hint": ""}
	var sim: CitySimulation = main.sim
	var chk: String = str(current()["check"])
	var items: Array = []
	var ratio := 0.0
	var done := false
	var hint := ""

	match chk:
		"camera":
			var moved := (main.cam.target as Vector3).distance_to(_base["cam_t"]) > 35.0
			var zoomed := absf(main.cam.distance - float(_base["cam_d"])) > 45.0
			var rotated := absf(main.cam.yaw_deg - float(_base["cam_y"])) > 18.0
			done = moved or zoomed or rotated
			ratio = 1.0 if done else 0.0
			items = [
				{"label": "지도 이동 / 확대·축소 / 회전 중 하나 실행", "ok": done, "detail": "완료" if done else "대기 중"}
			]
		"roads":
			var built := maxi(0, sim.roads.segments.size() - int(_base["segs"]))
			done = built >= 2
			ratio = clampf(float(built) / 2.0, 0.0, 1.0)
			items = [
				{"label": "진입로에 도로 2구간 이상 건설", "ok": done, "detail": "%d / 2구간" % mini(built, 2)}
			]
			if built == 1:
				hint = "좋아요! 1구간을 더 이어 마을 블록을 만들어 보세요."
		"res":
			var rc := _zone_cells(sim, [ZoneGrid.Zone.RES_LOW, ZoneGrid.Zone.RES_MID, ZoneGrid.Zone.RES_HIGH])
			done = rc >= 16
			ratio = clampf(float(rc) / 16.0, 0.0, 1.0)
			items = [
				{"label": "주거 구역(1종 주거) 16칸 이상 지정", "ok": done, "detail": "%d / 16칸" % mini(rc, 16)}
			]
			if rc == 0:
				hint = "도로 양옆에 보이는 희미한 네모 격자 위를 드래그하면 칠해집니다."
		"jobs":
			var cc := _zone_cells(sim, [ZoneGrid.Zone.COM_LOW, ZoneGrid.Zone.COM_HIGH, ZoneGrid.Zone.MIXED])
			var ic := _zone_cells(sim, [ZoneGrid.Zone.IND])
			var c_ok := cc >= 6
			var i_ok := ic >= 6
			done = c_ok and i_ok
			ratio = (clampf(float(cc) / 6.0, 0.0, 1.0) + clampf(float(ic) / 6.0, 0.0, 1.0)) * 0.5
			items = [
				{"label": "근린상업(파랑) 6칸 이상", "ok": c_ok, "detail": "%d / 6칸" % mini(cc, 6)},
				{"label": "준공업(주황) 6칸 이상", "ok": i_ok, "detail": "%d / 6칸" % mini(ic, 6)}
			]
			if c_ok and not i_ok:
				hint = "상업 지정 완료! 이제 [용도지역]에서 '준공업'(주황)을 선택해 칠하세요."
			elif i_ok and not c_ok:
				hint = "공업 지정 완료! 이제 [용도지역]에서 '근린상업'(파랑)을 선택해 칠하세요."
		"power":
			var has_gen := float(sim.state["power_prod"]) > 0.0
			var connected := has_gen and _has_powered_road_or_bld(sim)
			done = has_gen and connected
			ratio = (0.5 if has_gen else 0.0) + (0.5 if connected else 0.0)
			items = [
				{"label": "발전소(풍력 발전기) 건설", "ok": has_gen, "detail": "%.0f MW" % float(sim.state["power_prod"])},
				{"label": "마을 도로망에 전력 연결됨", "ok": connected, "detail": "송전 중" if connected else "미연결"}
			]
			if has_gen and not connected:
				hint = "[주의] 발전소가 도로와 떨어져 있습니다! [전력] → '송전선'으로 발전소와 도로를 이으면 하늘색으로 통전됩니다."
		"water":
			var has_w := float(sim.state["water_prod"]) > 0.0
			var w_conn := has_w and _has_water_connected_road(sim)
			done = has_w and w_conn
			ratio = (0.5 if has_w else 0.0) + (0.5 if w_conn else 0.0)
			items = [
				{"label": "강가에 취수장 건설", "ok": has_w, "detail": "%.0f ㎥" % float(sim.state["water_prod"])},
				{"label": "마을 도로망에 상수도 연결됨", "ok": w_conn, "detail": "급수 중" if w_conn else "미연결"}
			]
			if has_w and not w_conn:
				hint = "[주의] 취수장이 마을 도로와 떨어져 있습니다! 도로를 연장하거나 [수도] → '상수도관'으로 연결하세요."
		"pop":
			var pop := int(sim.state["population"])
			var sp_v := float(main.get("_speed_mult")) if main.get("_speed_mult") != null else 1.0
			var fast_on := sp_v >= 2.0
			done = pop >= 150
			ratio = clampf(float(pop) / 150.0, 0.0, 1.0)
			items = [
				{"label": "시간 배속 올리기 (권장: ▶▶ 이상)", "ok": fast_on or done, "detail": "%.1fx" % sp_v},
				{"label": "도시 인구 150명 달성", "ok": done, "detail": "%d / 150명" % mini(pop, 150)}
			]
			if sp_v <= 0.01:
				hint = "[일시정지] 시간이 멈춰 있습니다! ▶▶ 버튼을 눌러 시간을 흐르게 하세요."
			elif pop < 150 and int(sim.state.get("util_nogrid", 0)) > 0:
				hint = "[주의] 전기·수도가 닿지 않는 건물이 있습니다. 송전선·상수도관 연결을 확인하세요."
		"infoview":
			var mode: String = main.renderer.get_info_mode()
			done = mode != "none"
			ratio = 1.0 if done else 0.0
			items = [
				{"label": "정보 뷰 항목 1개 이상 선택", "ok": done, "detail": "완료" if done else "현재: 기본"}
			]
		"econ":
			done = main.hud.is_econ_open()
			ratio = 1.0 if done else 0.0
			items = [
				{"label": "예산 · 세금 창(₩) 열기", "ok": done, "detail": "열림" if done else "대기 중"}
			]
		"policy":
			done = main.hud.is_policy_or_stats_open()
			ratio = 1.0 if done else 0.0
			items = [
				{"label": "[정책] 또는 [도시 통계] 창 열기", "ok": done, "detail": "열림" if done else "대기 중"}
			]
		"end":
			done = false
			ratio = 1.0
			items = [
				{"label": "모든 기초 도시 건설 과정 완료!", "ok": true, "detail": "10 / 10"}
			]

	return {"done": done, "ratio": ratio, "checklist": items, "hint": hint}

# True when the current step's goal is met
func check(main: Node) -> bool:
	return bool(progress(main).get("done", false))
