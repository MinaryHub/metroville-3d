class_name CouncilUI
extends RefCounted

# HUD parts for CityCouncil: the start screen, the issue dialog, the petition card, the fiscal-crisis badge and the
# dismissal dialog. Built and refreshed by SkylinesHUD; button styles and panel fitting come from the HUD.

signal continue_requested(slot: String)
signal closed_start

var hud: SkylinesHUD
var start_screen: Control
var _start_card: PanelContainer
var _continue_btn: Button
var _continue_info: Label
var _continue_slot := ""
var _start_sc_btns := {}
var issue_modal: PanelContainer
var _issue_title: Label
var _issue_desc: Label
var _issue_left: Label
var _issue_btns: Array[Button] = []
var _issue_shown := ""
var issue_badge: Button
var fiscal_badge: Button
var pet_panel: PanelContainer
var _pet_head: Button
var _pet_lbl: Label
var _pet_open := true
var fired_modal: PanelContainer
var _fired_lbl: Label

func build(h: SkylinesHUD) -> void:
	hud = h
	_build_badges()
	_build_petitions()
	_build_issue_modal()
	_build_fired_modal()
	_build_start_screen()

func _button(text: String, col: Color, sz: Vector2, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = sz
	b.focus_mode = Control.FOCUS_NONE
	hud._style_btn(b, col, 8)
	b.pressed.connect(func(): hud.ui_clicked.emit(); cb.call())
	return b

func _wrap_label(text: String, sz: int, col: Color = Color.WHITE) -> Label:
	var l := hud._label(text, sz, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

func _modal(border: Color, half: Vector2, z: int) -> PanelContainer:
	var p := hud._panel(Color(0.05, 0.08, 0.14, 0.98), 14, 16)
	var sb := p.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	sb.border_color = border
	sb.set_border_width_all(2)
	p.add_theme_stylebox_override("panel", sb)
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.offset_left = -half.x; p.offset_right = half.x; p.offset_top = -half.y; p.offset_bottom = half.y
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.z_index = z
	p.visible = false
	hud._root.add_child(hud._reg(p))
	return p

# ---------------------------------------------------------------------------
# State queries used by the game
# ---------------------------------------------------------------------------
# The simulation waits while the player reads one of these dialogs
func holds_time() -> bool:
	return start_screen.visible or issue_modal.visible or fired_modal.visible

func blocks_input() -> bool:
	return start_screen.visible or fired_modal.visible

# Esc / Android back. True when the key was used here
func cancel() -> bool:
	if blocks_input():
		return true
	if issue_modal.visible:
		issue_modal.visible = false
		return true
	return false

func refresh(sim: CitySimulation) -> void:
	var st := sim.state
	var iss: Dictionary = st["issue"]
	issue_badge.visible = not iss.is_empty() and not issue_modal.visible
	if iss.is_empty():
		issue_modal.visible = false
	else:
		issue_badge.text = "시정 현안: %s · %d일 안에 결정" % [CityCouncil.ISSUES[iss["id"]]["title"], int(iss["days_left"])]
		if issue_modal.visible:
			_fill_issue(sim)
	var left := CityCouncil.days_to_dismissal(sim)
	fiscal_badge.visible = left >= 0 and CityCouncil.active(sim)
	if fiscal_badge.visible:
		fiscal_badge.text = "재정 위기 · 해임까지 %d일" % left
	fired_modal.visible = bool(st["dismissed"]) and not hud._menu_panel.visible and not hud._confirm_modal.visible and not start_screen.visible
	if fired_modal.visible:
		_fired_lbl.text = "시 금고가 %d일 넘게 적자였습니다.\n%s · 인구 %s명 · 자금 ₩%s\n\n비상 재정으로 계속하면 빚은 정리되지만, 신용등급이 최하로 떨어지고 모든 정책이 폐지되며 24일간 행복도가 5%% 낮아집니다." % [
			CityCouncil.DISMISS_DAY, st["city_name"], SkylinesHUD._fmt_num(int(st["population"])), SkylinesHUD._fmt_num(int(st["treasury"]))]
	_refresh_petitions(sim)

# ---------------------------------------------------------------------------
# Badges (next to the pause badge)
# ---------------------------------------------------------------------------
func _build_badges() -> void:
	var row: Control = hud._pause_badge.get_parent()
	for i in range(2):
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 28)
		b.focus_mode = Control.FOCUS_NONE
		b.visible = false
		b.add_theme_font_size_override("font_size", 12)
		row.add_child(hud._reg(b))
		if i == 0:
			issue_badge = b
			hud._style_btn(b, Color(0.12, 0.36, 0.62, 0.96), 14)
			b.pressed.connect(func(): hud.ui_clicked.emit(); open_issue())
		else:
			fiscal_badge = b
			hud._style_btn(b, Color(0.66, 0.14, 0.16, 0.96), 14)
			b.pressed.connect(func(): hud.ui_clicked.emit(); hud.open_panel_by_key("econ"))
		b.visibility_changed.connect(hud._sync_status_badges)

# ---------------------------------------------------------------------------
# Issues
# ---------------------------------------------------------------------------
func _build_issue_modal() -> void:
	issue_modal = _modal(Color(0.40, 0.72, 1.0, 0.72), Vector2(250, 135), 46)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	issue_modal.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	_issue_title = _wrap_label("", 17, Color(0.70, 0.88, 1.0))
	head.add_child(_issue_title)
	_issue_left = hud._label("", 12, Color(1.0, 0.82, 0.40))
	head.add_child(_issue_left)
	var x := hud._icon_btn("bulldoze", Vector2(28, 28), "나중에 결정", Color(0.5, 0.16, 0.18))
	x.pressed.connect(func(): issue_modal.visible = false; refresh(hud._sim))
	head.add_child(x)
	_issue_desc = _wrap_label("", 13, Color(0.90, 0.94, 0.98))
	vb.add_child(_issue_desc)
	for i in range(3):
		var idx := i
		var b := _button("", SkylinesHUD.BTN_BG, Vector2(460, 50), func(): _choose(idx))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		vb.add_child(b)
		_issue_btns.append(b)

# A new issue opens by itself only when that does not interrupt building or another window
func on_issue_raised() -> void:
	if hud._cur_tool in ["", "inspect"] and not hud._has_blocking_panel_open() and not start_screen.visible \
			and not hud._tut_panel.visible:
		open_issue()

func open_issue() -> void:
	if hud._sim == null or (hud._sim.state["issue"] as Dictionary).is_empty():
		return
	hud.close_panels()
	hud.close_inspector()
	_fill_issue(hud._sim)
	issue_modal.visible = true
	issue_badge.visible = false
	hud.fit_now(issue_modal)

func _fill_issue(sim: CitySimulation) -> void:
	var iss: Dictionary = sim.state["issue"]
	var d: Dictionary = CityCouncil.ISSUES[iss["id"]]
	_issue_title.text = "시정 현안 · %s" % d["title"]
	_issue_left.text = "%d일 안에 결정  " % int(iss["days_left"])
	_issue_desc.text = d["desc"]
	var ch: Array = d["choices"]
	for i in range(_issue_btns.size()):
		var b := _issue_btns[i]
		b.visible = i < ch.size()
		if not b.visible:
			continue
		var cost := CityCouncil.cost_of(sim, ch[i])
		var per_day := CityCouncil.is_per_day(str(iss["id"]), i)
		var price := "무료" if cost == 0 else ("₩%s%s" % [SkylinesHUD._fmt_num(cost), " / 일" if per_day else ""])
		if str(iss["id"]) == "bailout" and i == 0:
			price = "+₩%s" % SkylinesHUD._fmt_num(CityCouncil.bailout_amount(sim))
		b.text = " %s  (%s)\n %s" % [ch[i]["label"], price, ch[i]["note"]]
		b.disabled = not per_day and cost > 0 and int(sim.state["treasury"]) < cost

func _choose(idx: int) -> void:
	var err := CityCouncil.resolve_issue(hud._sim, idx)
	if err != "":
		hud.toast(err)
		return
	issue_modal.visible = false
	hud.refresh_telemetry(hud._sim)

# ---------------------------------------------------------------------------
# Petitions
# ---------------------------------------------------------------------------
func _build_petitions() -> void:
	pet_panel = hud._panel(Color(0.06, 0.10, 0.16, 0.90), 10, 6)
	pet_panel.position = Vector2(14, 66)
	pet_panel.visible = false
	hud._root.add_child(hud._reg(pet_panel))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	pet_panel.add_child(vb)
	_pet_head = Button.new()
	_pet_head.flat = true
	_pet_head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_pet_head.focus_mode = Control.FOCUS_NONE
	_pet_head.add_theme_font_size_override("font_size", 12)
	_pet_head.add_theme_color_override("font_color", Color(1.0, 0.84, 0.45))
	_pet_head.pressed.connect(func():
		hud.ui_clicked.emit()
		_pet_open = not _pet_open
		if hud._sim != null:
			_refresh_petitions(hud._sim))
	vb.add_child(_pet_head)
	_pet_lbl = _wrap_label("", 12)
	_pet_lbl.custom_minimum_size = Vector2(290, 0)
	vb.add_child(_pet_lbl)

func _refresh_petitions(sim: CitySimulation) -> void:
	var list: Array = sim.state["petitions"]
	var busy: bool = hud._iv_panel.visible or hud._ms_panel.visible or hud._sc_panel.visible or start_screen.visible \
		or (hud._dist_panel != null and hud._dist_panel.visible) or (hud._sim_panel != null and hud._sim_panel.visible) \
		or (hud._sim_mini_bar != null and hud._sim_mini_bar.visible)
	pet_panel.visible = not list.is_empty() and not busy and CityCouncil.active(sim)
	if not pet_panel.visible:
		return
	_pet_head.text = "%s 시민 민원 %d건" % ["▼" if _pet_open else "▶", list.size()]
	var lines: Array[String] = []
	for p in list:
		var v := CityCouncil.metric(sim, CityCouncil.PETITIONS[p["id"]]["m"])
		lines.append("· %s\n   현재 %s%s · %d일 남음 · 보상 ₩%s" % [CityCouncil.petition_text(p), SkylinesHUD._fmt_num(int(round(v))), CityCouncil.PETITIONS[p["id"]].get("unit", "%"), int(p["days_left"]), SkylinesHUD._fmt_num(int(p["reward"]))])
	_pet_lbl.text = "\n".join(lines)
	_pet_lbl.visible = _pet_open
	pet_panel.reset_size()

# ---------------------------------------------------------------------------
# Dismissal
# ---------------------------------------------------------------------------
func _build_fired_modal() -> void:
	fired_modal = _modal(Color(1.0, 0.36, 0.32, 0.8), Vector2(240, 150), 47)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	fired_modal.add_child(vb)
	vb.add_child(hud._label("시장직에서 해임되었습니다", 19, Color(1.0, 0.55, 0.50)))
	_fired_lbl = _wrap_label("", 13)
	_fired_lbl.custom_minimum_size.x = 440
	vb.add_child(_fired_lbl)
	vb.add_child(_button("비상 재정으로 계속하기", Color(0.60, 0.30, 0.08), Vector2(0, 40), func():
		CityCouncil.reinstate(hud._sim)
		hud.refresh_telemetry(hud._sim)))
	vb.add_child(_button("저장한 도시 불러오기", SkylinesHUD.BTN_BG, Vector2(0, 36), func(): _open_menu(1)))
	vb.add_child(_button("새 도시 · 시나리오 고르기", SkylinesHUD.BTN_BG, Vector2(0, 36), func(): _open_menu(0)))

func _open_menu(tab: int) -> void:
	hud.open_menu()
	hud.select_menu_tab(tab)
	if hud._sim != null:
		refresh(hud._sim)

# ---------------------------------------------------------------------------
# Start screen
# ---------------------------------------------------------------------------
func _build_start_screen() -> void:
	start_screen = ColorRect.new()
	(start_screen as ColorRect).color = Color(0.02, 0.04, 0.08, 0.55)
	start_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	start_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	start_screen.z_index = 48
	start_screen.visible = false
	hud._root.add_child(start_screen)
	_start_card = hud._panel(Color(0.05, 0.08, 0.14, 0.95), 16, 20)
	_start_card.set_anchors_preset(Control.PRESET_CENTER)
	_start_card.offset_left = -370; _start_card.offset_right = 370; _start_card.offset_top = -225; _start_card.offset_bottom = 225
	start_screen.add_child(hud._reg(_start_card))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_start_card.add_child(vb)
	vb.add_child(hud._label("Metroville 3D", 30, Color(0.80, 0.93, 1.0)))
	vb.add_child(hud._label("도로를 깔고, 구역을 나누고, 시민의 도시를 운영하세요", 13, SkylinesHUD.TEXT_DIM))
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 22)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(cols)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(left)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	_continue_btn = _button("이어하기", SkylinesHUD.ACCENT, Vector2(330, 52), func(): continue_requested.emit(_continue_slot))
	_continue_btn.add_theme_font_size_override("font_size", 18)
	left.add_child(_continue_btn)
	_continue_info = _wrap_label("", 12, SkylinesHUD.TEXT_DIM)
	left.add_child(_continue_info)
	left.add_child(_button("튜토리얼 (처음 하는 분께 추천)", Color(0.46, 0.34, 0.06), Vector2(330, 42), func(): hide_start(); hud.tutorial_requested.emit()))
	left.add_child(_button("새 도시 시작 (₩%s)" % SkylinesHUD._fmt_num(CitySimulation.START_MONEY), Color(0.08, 0.40, 0.30), Vector2(330, 42), func(): hide_start(); hud.new_city_requested.emit()))
	left.add_child(_button("예시 도시 둘러보기", SkylinesHUD.BTN_BG, Vector2(330, 38), hide_start))
	left.add_child(_button("저장 목록 · 실제 도시 · 설정", SkylinesHUD.BTN_BG, Vector2(330, 38), func(): hide_start(); _open_menu(0)))
	right.add_child(hud._label("시나리오", 14, Color(0.70, 0.88, 1.0)))
	for sc in CitySimulation.SCENARIOS:
		var sid: String = sc["id"]
		var b := _button("", Color(0.12, 0.22, 0.34), Vector2(330, 44), func(): hide_start(); hud.scenario_requested.emit(sid))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.tooltip_text = sc["brief"]
		right.add_child(b)
		_start_sc_btns[sid] = b
	vb.add_child(hud._label(GameVersion.display(), 11, Color(0.5, 0.6, 0.7)))

static func scenario_caption(sc: Dictionary) -> String:
	var rec := ScenarioRecords.best(sc["id"])
	return " %s (%d개월)  %s" % [sc["name"], int(sc["days"]) / CitySimulation.DAYS_PER_MONTH,
		"미도전" if rec.is_empty() else "%s 최단 %d일" % [ScenarioRecords.stars_text(int(rec["stars"])), int(rec["days"])]]

func show_start() -> void:
	var newest := SaveSystem.latest()
	_continue_slot = str(newest.get("slot", ""))
	_continue_btn.visible = _continue_slot != ""
	_continue_info.visible = _continue_btn.visible
	if _continue_btn.visible:
		_continue_info.text = "%s · 인구 %s명 · %d일차 · %s" % [newest.get("city", "?"), SkylinesHUD._fmt_num(int(newest.get("population", 0))), int(newest.get("day", 0)), hud.saved_at_text(int(newest["saved_at"]))]
	for sc in CitySimulation.SCENARIOS:
		(_start_sc_btns[sc["id"]] as Button).text = scenario_caption(sc)
	start_screen.visible = true
	hud.fit_now(_start_card)

func hide_start() -> void:
	if start_screen.visible:
		start_screen.visible = false
		closed_start.emit()
