class_name GoalsUI
extends RefCounted

# Everything the player works towards, in one window with five tabs — 발전 계획 (G), 국책 사업 (K), 공약 · 선거, 업적 (J), 성적표 · 순위 —
# plus the "다음 할 일" card at the right edge and the banners that celebrate what has been achieved.
# The rules live in CityGrowth, GrandProjects, CityPolitics, CityAwards and CityAdvisor; this file only shows them.

signal go_requested(go: Dictionary)          # see CityAdvisor: tool, window, place
signal pick_site_requested(btype: String)    # choose the building site of a national project
signal cheer(kind: String)                   # "award" | "grade" | "grand": sound and light for the occasion

const TAB_NAMES := ["발전 계획", "국책 사업", "업적", "성적표 · 순위", "공약 · 선거"]
const TAB_ICONS := ["growth", "crane", "trophy", "chart", "vote"]
const TAB_ORDER: Array[int] = [0, 1, 4, 2, 3]      # as they stand in the window
const GOLD := Color(1.0, 0.82, 0.36)
const CARD_W := 268.0

var hud: SkylinesHUD
var sim: CitySimulation
var window: PanelContainer
var tab := 0
var _tab_btns: Array[Button] = []
var _pages: Array[Control] = []
var _pts_lbl: Label
var _how_lbl: Label
var _cols: HBoxContainer
var _plan_sig := ""
# national projects
var _gp_list: VBoxContainer
var _gp_side: VBoxContainer
var _gp_sel := "gp_wheel"
var _gp_sig := ""
var _gp_bar: ProgressBar
var _gp_state: Label
var _view: SubViewport
var _view_box: SubViewportContainer
var _view_root: Node3D
var _view_disc: MeshInstance3D
var _view_key := ""
var _view_fit := Vector2(100, 40)      # radius of the site, height of the model
# achievements
var _aw_grid: GridContainer
var _aw_head: Label
var _aw_sig := ""
# pledges and elections
var politics := PoliticsPage.new()
# report card and ranking
var _radar: Radar
var _grade_lbl: Label
var _rep_lbl: Label
var _rows_box: VBoxContainer
var _hist_box: HBoxContainer
var _rank_box: VBoxContainer
var _rank_sig := ""
# the card at the edge
var card: PanelContainer
var pill: Button
var _card_open := true
var _ms_lbl: Label
var _ms_bar: ProgressBar
var _gp_row: Button
var _gp_mini: ProgressBar
var _tips_box: VBoxContainer
var _pts_btn: Button
var _tips: Array = []
var _tips_sig := ""
var _next_scan := 0
var _pill_bad := -1
# banners
var _ban: PanelContainer
var _ban_icon: UiIcons
var _ban_big: Label
var _ban_title: Label
var _ban_line: Label
var _ban_queue: Array = []
var _ban_go := {}
var _ban_tw: Tween
var _ban_wait := false

func build(h: SkylinesHUD) -> void:
	hud = h
	_build_window()
	_build_card()
	_build_banner()

# Called by the game when a simulation is there; signals reach the UI from here
func bind(s: CitySimulation) -> void:
	sim = s
	sim.growth_changed.connect(func(): _plan_sig = ""; _next_scan = 0; refresh(sim))
	sim.award_won.connect(func(id: String, _fresh: bool): _aw_sig = ""; banner("trophy", GOLD, "", "업적 달성 · %s" % CityAwards.LIST[id][0], CityAwards.LIST[id][1] + "  ·  발전 점수 +1", {"goals": 2}); cheer.emit("award"))
	sim.report_ready.connect(func(rep: Dictionary):
		_rank_sig = ""
		var g := CityAwards.grade(float(rep["avg"]))
		banner("chart", grade_color(g), g, "%s 도시 성적표" % rep["date"], "종합 %d점  ·  눌러서 자세히 보기" % int(round(float(rep["avg"]))), {"goals": 3})
		cheer.emit("grade"))
	sim.grand_finished.connect(func(b: Dictionary):
		_gp_sig = ""
		var lv := GrandProjects.level(b)
		var ext: Array = GrandProjects.EXT[b["type"]][lv - 1] if lv > 0 else []
		banner("star", GOLD, "", "증축 완공 · %s" % ext[0] if lv > 0 else "국책 사업 완공 · %s" % GrandProjects.name_of(b["type"]), str(ext[1]) if lv > 0 else str(GrandProjects.DATA[b["type"]]["gain"]), {"pos": b["pos"], "bid": b["id"]})
		cheer.emit("grand"))
	sim.campaign_started.connect(func(kind: String):
		politics.reset()
		if window.visible and tab == 4:      # already looking at it
			return
		if kind == "vote":
			banner("vote", GOLD, "", "시장 선거 D-%d" % CityPolitics.days_to_vote(sim), "예상 득표율 %.1f%%  ·  눌러서 다음 임기 공약 고르기" % CityPolitics.forecast(sim), {"goals": 4})
		else:
			banner("vote", GOLD, "", "시민들이 공약을 기다립니다", "이번 임기에 지킬 목표를 고르세요", {"goals": 4}))
	sim.pledge_kept.connect(func(p: Dictionary):
		politics.reset()
		banner("vote", CityAdvisor.GREEN, "", "공약 이행 · %s" % CityPolitics.text(p), "발전 점수 +%d  ·  다음 선거에서 표를 얻습니다" % CityPolitics.LV_POINTS[int(p["lv"])], {"goals": 4})
		cheer.emit("award"))
	sim.vote_held.connect(func(rec: Dictionary):
		politics.reset()
		var win: bool = rec["win"]
		banner("vote", GOLD if win else PoliticsPage.RIVAL, "", "시장 선거 %s · 득표율 %.1f%%" % ["당선" if win else "낙선", float(rec["share"])],
			"%s 후보를 이겼습니다  ·  발전 점수 +%d" % [rec["rival"], CityPolitics.WIN_POINTS] if win else "%s 후보와 1년 동안 시정을 함께 맡습니다" % rec["rival"], {"goals": 4})
		cheer.emit("vote" if win else "grade"))
	sim.world_changed.connect(func(): _plan_sig = ""; _gp_sig = ""; _aw_sig = ""; _rank_sig = ""; politics.reset(); _next_scan = 0; _ban_queue.clear())

static func grade_color(g: String) -> Color:
	return {"S": Color(1.0, 0.82, 0.30), "A": Color(0.46, 0.90, 0.54), "B": Color(0.42, 0.76, 1.0), "C": Color(1.0, 0.68, 0.32)}.get(g, Color(1.0, 0.42, 0.40))

# ---------------------------------------------------------------------------------------------------------------
# Little helpers
# ---------------------------------------------------------------------------------------------------------------
func _fs(px: int) -> int:
	return px + (4 if hud.compact else 0)

func _lbl(text: String, px: int, col: Color = Color.WHITE, wrap: bool = false) -> Label:
	var l := hud._label(text, _fs(px), col)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

func _btn(text: String, col: Color, sz: Vector2, cb: Callable, px: int = 13) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = sz
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", _fs(px))
	hud._style_btn(b, col, 9)
	b.pressed.connect(func(): hud.ui_clicked.emit(); cb.call())
	return b

func _bar(col: Color, h: float) -> ProgressBar:
	var p := ProgressBar.new()
	p.show_percentage = false
	p.custom_minimum_size = Vector2(0, h)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.02, 0.04, 0.07, 0.9)
	bg.set_corner_radius_all(int(h * 0.5))
	var fg := StyleBoxFlat.new()
	fg.bg_color = col
	fg.set_corner_radius_all(int(h * 0.5))
	p.add_theme_stylebox_override("background", bg)
	p.add_theme_stylebox_override("fill", fg)
	return p

func _icon(key: String, sz: float, col: Color) -> UiIcons:
	var ic := UiIcons.new()
	ic.custom_minimum_size = Vector2(sz, sz)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.set_icon(key, col)
	return ic

static func _box(bg: Color, border: Color, width: int = 1, radius: int = 10, margin: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	return sb

func _scroll(content: Control) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.scroll_deadzone = 12
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(content)
	return sc

static func _ignore_mouse(n: Node) -> void:
	for c in n.get_children():
		if c is Control:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ignore_mouse(c)

# ---------------------------------------------------------------------------------------------------------------
# The window
# ---------------------------------------------------------------------------------------------------------------
func _build_window() -> void:
	window = hud._panel(Color(0.045, 0.07, 0.115, 0.985), 18, 14)
	window.set_anchors_preset(Control.PRESET_CENTER)
	window.z_index = 40
	window.visible = false
	window.visibility_changed.connect(func(): hud.goals_shown(window.visible))
	hud.add_side_panel(window)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	window.add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	vb.add_child(head)
	_tab_btns.resize(TAB_NAMES.size())
	for i in TAB_ORDER:
		var idx := i
		var b := _btn("      " + TAB_NAMES[i], SkylinesHUD.BTN_BG, Vector2(140 if i == 3 else (128 if i == 4 else 122), 40), func(): show_tab(idx), 14)
		var ic := _icon(TAB_ICONS[i], 20, Color(0.92, 0.96, 1.0))
		ic.position = Vector2(12, 10)
		ic.size = Vector2(20, 20)
		b.add_child(ic)
		head.add_child(b)
		_tab_btns[i] = b
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(gap)
	head.add_child(_icon("growth", 20, GOLD))
	_pts_lbl = _lbl("발전 점수 0", 15, GOLD)
	head.add_child(_pts_lbl)
	var x := hud._icon_btn("close", Vector2(40, 40), "닫기 (Esc)")
	x.pressed.connect(func(): window.visible = false)
	head.add_child(x)
	_pages = [_page_plan(), _page_grand(), _page_awards(), _page_report(), politics.build(self)]
	for p in _pages:
		p.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vb.add_child(p)

func is_open() -> bool:
	return window.visible

func toggle(t: int) -> void:
	if window.visible and tab == t:
		window.visible = false
	else:
		open(t)

func open(t: int) -> void:
	if not window.visible:
		hud._toggle_panel(window)
	show_tab(t)

# As large as the screen allows (called by the HUD whenever its size changes)
func fit(vp: Vector2) -> void:
	var sz := Vector2(minf(1010.0, vp.x - 24.0), 624.0)
	var top := 68.0 + (vp.y - 68.0 - 98.0 - sz.y) * 0.5      # between the two rows of buttons
	if hud.compact:       # the whole screen: half-covered buttons behind it only confuse
		sz = Vector2(minf(1560.0, vp.x - 12.0), vp.y - 12.0)
		top = 6.0
	elif top < 68.0:      # no room there: the upper row stays clear, the lower one is covered
		top = 68.0
		sz.y = vp.y - 6.0 - top
	window.offset_left = -sz.x * 0.5; window.offset_right = sz.x * 0.5
	window.offset_top = top - vp.y * 0.5; window.offset_bottom = top + sz.y - vp.y * 0.5

func show_tab(t: int) -> void:
	tab = clampi(t, 0, _pages.size() - 1)
	for i in range(_pages.size()):
		_pages[i].visible = i == tab
		hud._style_btn(_tab_btns[i], SkylinesHUD.ACCENT if i == tab else SkylinesHUD.BTN_BG, 9)
	_plan_sig = ""; _gp_sig = ""; _aw_sig = ""; _rank_sig = ""
	politics.reset()
	if sim != null:
		refresh(sim)

func refresh(s: CitySimulation) -> void:
	if s == null:
		return
	# (new controls under a finger that is down would swallow the click)
	if window.visible and not (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and window.get_global_rect().has_point(window.get_global_mouse_position())):
		_pts_lbl.text = "발전 점수 %d" % CityGrowth.points(s)
		match tab:
			0: _fill_plan()
			1: _fill_grand()
			2: _fill_awards()
			3: _fill_report()
			4: politics.fill(s)
	refresh_card()

# ---------------------------------------------------------------------------------------------------------------
# 발전 계획
# ---------------------------------------------------------------------------------------------------------------
func _page_plan() -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_cols = HBoxContainer.new()
	_cols.add_theme_constant_override("separation", 10)
	_cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_scroll(_cols))
	_how_lbl = _lbl("", 12, SkylinesHUD.TEXT_DIM, true)
	vb.add_child(_how_lbl)
	return vb

func _fill_plan() -> void:
	var d := CityGrowth.data(sim)
	var sig := "%d|%s|%d" % [int(d["pts"]), str(d["have"]), int(sim.state["population"]) / 500]
	if sig == _plan_sig:
		return
	_plan_sig = sig
	_how_lbl.text = "시행 중인 계획의 운영비 하루 ₩%s (시민이 늘면 함께 늘어납니다)  ·  점수 얻기: 도시 등급 상승 +2 · 업적 +1 · 성적표 S +3 / A +2 / B +1 · 공약 이행 +1~3 · 선거 당선 +2 · 민원 2건 해결 +1 · 국책 사업 완공 +3" % SkylinesHUD._fmt_num(CityGrowth.upkeep(sim))
	for c in _cols.get_children():
		_cols.remove_child(c)
		c.queue_free()
	for br in CityGrowth.BRANCHES:
		var col: Color = br["color"]
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 0)
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.size_flags_stretch_ratio = 1.0
		_cols.add_child(vb)
		var have := 0
		for i in range(5):
			have += int(CityGrowth.has(sim, CityGrowth.node_at(br["id"], i)))
		var head := HBoxContainer.new()
		head.custom_minimum_size.y = 34
		head.add_theme_constant_override("separation", 6)
		head.add_child(_icon(br["icon"], 22, col))
		var t := _lbl(br["name"], 15, col)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(t)
		head.add_child(_lbl("%d/5" % have, 13, col if have > 0 else SkylinesHUD.TEXT_DIM))
		vb.add_child(head)
		for i in range(5):
			var id := CityGrowth.node_at(br["id"], i)
			if i > 0:
				var ln := ColorRect.new()
				ln.color = col if CityGrowth.has(sim, CityGrowth.node_at(br["id"], i - 1)) else Color(0.35, 0.42, 0.52, 0.5)
				ln.custom_minimum_size = Vector2(3, 10)
				ln.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				ln.mouse_filter = Control.MOUSE_FILTER_IGNORE
				vb.add_child(ln)
			vb.add_child(_plan_card(id, col))

func _plan_card(id: String, col: Color) -> Button:
	var n: Array = CityGrowth.NODES[id]
	var owned := CityGrowth.has(sim, id)
	var why := CityGrowth.why_not(sim, id)
	var ready := why == ""
	var opened := int(n[1]) == 0 or CityGrowth.has(sim, CityGrowth.node_at(n[0], int(n[1]) - 1))
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(150, 98 if hud.compact else 84)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_contents = true
	var bg := Color(col.r * 0.30, col.g * 0.30, col.b * 0.30, 0.96) if owned else (Color(0.13, 0.19, 0.27) if opened else Color(0.075, 0.105, 0.155))
	var bd := col if owned or ready else Color(0.45, 0.55, 0.68, 0.45 if opened else 0.18)
	var nb := _box(bg, bd, 2 if owned or ready else 1)
	var hb := _box(bg.lightened(0.10), col, 2)
	for st in ["normal", "disabled"]:
		b.add_theme_stylebox_override(st, nb)
	for st in ["hover", "pressed"]:
		b.add_theme_stylebox_override(st, hb)
	var run := SkylinesHUD._fmt_num(CityGrowth.run_cost(sim, id))
	b.tooltip_text = "%s\n%s\n운영비 하루 ₩%s\n%s" % [n[3], n[4], run, "시행 중" if owned else ("눌러서 채택" if ready else why)]
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for e in ["left", "right"]:
		m.add_theme_constant_override("margin_" + e, 9)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_bottom", 5)
	b.add_child(m)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 1)
	m.add_child(vb)
	var top := HBoxContainer.new()
	vb.add_child(top)
	var fade := 1.0 if owned or opened else 0.55
	var nm := _lbl(n[3], 14, Color(1, 1, 1, fade))
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.add_child(nm)
	if owned:
		top.add_child(_icon("check", 16, col))
	elif not opened:
		top.add_child(_icon("lock", 14, Color(0.6, 0.68, 0.78, 0.6)))
	else:
		top.add_child(_lbl("%d점" % int(n[2]), 12, GOLD if ready else Color(0.75, 0.66, 0.50)))
	var ef := _lbl(n[4], 12, Color(0.80, 0.88, 0.96, fade), true)
	ef.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(ef)
	_ignore_mouse(b)
	b.pressed.connect(func():
		hud.ui_clicked.emit()
		if owned:
			return
		if not ready:
			hud.toast(why)
			return
		hud.ask_confirm("발전 계획 · %s" % n[3], "%s\n\n발전 점수 %d점을 쓰고, 운영비가 하루 ₩%s씩 듭니다. 한번 시행한 계획은 되돌릴 수 없습니다." % [n[4], int(n[2]), run], "채택", func():
			var err := CityGrowth.adopt(sim, id)
			if err != "":
				hud.toast(err)
			else:
				cheer.emit("grade")
				hud.refresh_telemetry(sim), false))
	return b

# ---------------------------------------------------------------------------------------------------------------
# 국책 사업
# ---------------------------------------------------------------------------------------------------------------
func _page_grand() -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	_gp_list = VBoxContainer.new()
	_gp_list.add_theme_constant_override("separation", 5)
	var sl := _scroll(_gp_list)
	sl.size_flags_horizontal = Control.SIZE_FILL
	sl.custom_minimum_size.x = 330 if hud.compact else 310
	hb.add_child(sl)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(right)
	_view_box = SubViewportContainer.new()
	_view_box.stretch = true
	_view_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_view_box.custom_minimum_size.y = 120
	_view_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view_box.resized.connect(_aim_view)
	right.add_child(_view_box)
	_gp_side = VBoxContainer.new()
	_gp_side.add_theme_constant_override("separation", 6)
	right.add_child(_gp_side)
	return hb

func pick_project(t: String) -> void:
	_gp_sel = t
	_gp_sig = ""

func _gp_status(t: String) -> Array:      # [text, colour]
	var b := GrandProjects.site(sim, t)
	if not b.is_empty():
		if b.has("gpx"):
			return ["증축 공사 %d%%" % int(GrandProjects.ext_progress(b) * 100.0), CityAdvisor.AMBER]
		if not b.has("gp"):
			return ["완공" + (" · 증축 %d단계" % GrandProjects.level(b) if GrandProjects.level(b) > 0 else ""), GOLD]
		if bool(b["gp"]["wait"]):
			return ["예산 부족으로 중단", CityAdvisor.RED]
		return ["%s %d%%" % [GrandProjects.STAGES[int(b["gp"]["s"])], int(GrandProjects.progress(b) * 100.0)], CityAdvisor.AMBER]
	var why := GrandProjects.why_not(sim, t)
	if why == "":
		return ["착공할 수 있습니다", CityAdvisor.GREEN]
	if not GrandProjects.busy(sim).is_empty():
		return ["다른 사업이 공사 중입니다", SkylinesHUD.TEXT_DIM]
	return [why, SkylinesHUD.TEXT_DIM]

func _fill_grand() -> void:
	var sig := _gp_sel
	for t in GrandProjects.TYPES:
		sig += "|" + str(_gp_status(t)[0]) + str(int(sim.state["treasury"]) >= int(CitySimulation.BUILDING_SPECS[t]["cost"]))
	var need: Array = GrandProjects.DATA[_gp_sel]["need"]
	sig += "|%d" % int(GrandProjects.metric(sim, need[0]) * 2.0)
	var own := GrandProjects.site(sim, _gp_sel)
	if not own.is_empty() and GrandProjects.level(own) < 2:
		sig += "|" + GrandProjects.ext_why_not(sim, own)
	if sig == _gp_sig:
		return
	_gp_sig = sig
	for c in _gp_list.get_children():
		_gp_list.remove_child(c)
		c.queue_free()
	for t in GrandProjects.TYPES:
		_gp_list.add_child(_gp_row_for(t))
	_fill_gp_side()

func _gp_row_for(t: String) -> Button:
	var s := _gp_status(t)
	var sel := t == _gp_sel
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 62)
	var bg := Color(0.10, 0.28, 0.42) if sel else Color(0.11, 0.155, 0.225)
	for st in ["normal", "disabled"]:
		b.add_theme_stylebox_override(st, _box(bg, SkylinesHUD.ACCENT if sel else Color(0.5, 0.65, 0.8, 0.2), 2 if sel else 1))
	for st in ["hover", "pressed"]:
		b.add_theme_stylebox_override(st, _box(bg.lightened(0.08), SkylinesHUD.ACCENT, 2 if sel else 1))
	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 12; hb.offset_right = -10
	hb.add_theme_constant_override("separation", 12)
	b.add_child(hb)
	hb.add_child(_icon(GrandProjects.DATA[t]["icon"], 32, s[1] if s[1] != SkylinesHUD.TEXT_DIM else Color(0.62, 0.70, 0.80)))
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 1)
	hb.add_child(vb)
	vb.add_child(_lbl(GrandProjects.name_of(t), 15))
	var l := _lbl(s[0], 12, s[1])
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	vb.add_child(l)
	_ignore_mouse(b)
	b.pressed.connect(func(): hud.ui_clicked.emit(); _gp_sel = t; _gp_sig = ""; _fill_grand())
	return b

func _fill_gp_side() -> void:
	for c in _gp_side.get_children():
		_gp_side.remove_child(c)
		c.queue_free()
	_gp_bar = null
	_gp_state = null
	var t := _gp_sel
	var d: Dictionary = GrandProjects.DATA[t]
	var sp: Dictionary = CitySimulation.BUILDING_SPECS[t]
	var b := GrandProjects.site(sim, t)
	_show_model(t, b)
	_gp_side.add_child(_lbl(GrandProjects.name_of(t), 19, GOLD))
	_gp_side.add_child(_lbl(d["line"], 13, Color(0.88, 0.93, 0.98), true))
	var lv := GrandProjects.level(b) if not b.is_empty() else 0
	_gp_side.add_child(_lbl("효과   " + str(d["gain"]) + ("  (증축으로 +%d%%)" % int(GrandProjects.EXT_FX * 100.0 * float(lv)) if lv > 0 else ""), 13, CityAdvisor.GREEN, true))
	if b.is_empty():
		_gp_side.add_child(_lbl("비용   착공 ₩%s, 이후 두 번에 걸쳐 ₩%s씩 · 공사 약 %d일 · 완공 후 유지비 ₩%s/일" % [SkylinesHUD._fmt_num(int(sp["cost"])), SkylinesHUD._fmt_num(int(d["stage"])),
			int(ceil(float(d["days"]) * 3.0)), SkylinesHUD._fmt_num(int(sp["upkeep"]))], 13, Color(0.86, 0.90, 0.96), true))
		var need: Array = d["need"]
		var v := GrandProjects.metric(sim, need[0])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.add_child(_lbl("조건   %s" % need[2], 13, CityAdvisor.GREEN if v >= float(need[1]) else CityAdvisor.AMBER))
		var pb := _bar(CityAdvisor.GREEN if v >= float(need[1]) else CityAdvisor.AMBER, 10)
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pb.max_value = float(need[1])
		pb.value = v
		row.add_child(pb)
		row.add_child(_lbl("현재 %s" % SkylinesHUD._fmt_num(int(v)), 12, SkylinesHUD.TEXT_DIM))
		_gp_side.add_child(row)
		var why := GrandProjects.why_not(sim, t)
		var poor := int(sim.state["treasury"]) < int(sp["cost"])
		var go := _btn("지을 자리 고르기 · ₩%s" % SkylinesHUD._fmt_num(int(sp["cost"])), Color(0.08, 0.48, 0.32), Vector2(0, 46), func():
			window.visible = false
			pick_site_requested.emit(t), 16)
		go.disabled = why != "" or poor
		if go.disabled:
			go.text = why if why != "" else "자금이 부족합니다 (₩%s 필요)" % SkylinesHUD._fmt_num(int(sp["cost"]))
		_gp_side.add_child(go)
		return
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 8)
	if b.has("gp"):
		var g: Dictionary = b["gp"]
		_gp_state = _lbl("%d단계 %s · 전체 %d%% · 약 %d일 남음" % [int(g["s"]) + 1, GrandProjects.STAGES[int(g["s"])], int(GrandProjects.progress(b) * 100.0), int(ceil(GrandProjects.days_left(b)))], 14, CityAdvisor.AMBER)
		_gp_side.add_child(_gp_state)
		_gp_bar = _bar(CityAdvisor.AMBER, 14)
		_gp_bar.max_value = 1.0
		_gp_bar.value = GrandProjects.progress(b)
		_gp_side.add_child(_gp_bar)
		if int(g["s"]) < 2:
			_gp_side.add_child(_lbl("다음 단계 예산 ₩%s — 금고에 있어야 이어서 짓습니다" % SkylinesHUD._fmt_num(GrandProjects.stage_cost(b)), 12, SkylinesHUD.TEXT_DIM))
		var rush: bool = g["rush"]
		acts.add_child(_btn("  %s  " % ("2배속 공사 중 · 누르면 보통 속도로" if rush else "2배속으로 짓기 (남은 단계 예산 1.4배)"), Color(0.55, 0.33, 0.06) if rush else SkylinesHUD.BTN_BG, Vector2(0, 42), func():
			GrandProjects.set_rush(sim, b, not rush)
			_gp_sig = ""
			_fill_grand()))
	else:
		for i in range(2):
			_gp_side.add_child(_ext_row(b, i))
	acts.add_child(_btn("현장 보기", SkylinesHUD.ACCENT, Vector2(130, 42), func(): window.visible = false; go_requested.emit({"pos": b["pos"], "bid": b["id"]})))
	_gp_side.add_child(acts)

# One of the two extensions of a finished project: done, going up, or for sale
func _ext_row(b: Dictionary, i: int) -> Control:
	var t: String = b["type"]
	var e: Array = GrandProjects.EXT[t][i]
	var lv := GrandProjects.level(b)
	var now := i == lv
	var up := now and b.has("gpx")
	var col := GOLD if i < lv else (CityAdvisor.AMBER if up else (SkylinesHUD.ACCENT if now else Color(0.55, 0.63, 0.73)))
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", _box(Color(0.20, 0.16, 0.06, 0.95) if i < lv else Color(0.10, 0.145, 0.21), Color(col.r, col.g, col.b, 0.6 if i <= lv else 0.25), 1, 10, 8))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	box.add_child(hb)
	hb.add_child(_icon("check" if i < lv else ("crane" if now else "lock"), 24, col))
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2)
	hb.add_child(vb)
	vb.add_child(_lbl("증축 %d단계 · %s" % [i + 1, e[0]], 14, Color.WHITE if i <= lv else Color(1, 1, 1, 0.6)))
	vb.add_child(_lbl(e[1], 12, Color(0.80, 0.88, 0.96, 1.0 if i <= lv else 0.55), true))
	if up:
		_gp_state = _lbl("공사 %d%% · 약 %d일 남음" % [int(GrandProjects.ext_progress(b) * 100.0), int(ceil(GrandProjects.ext_days_left(b)))], 12, CityAdvisor.AMBER)
		vb.add_child(_gp_state)
		_gp_bar = _bar(CityAdvisor.AMBER, 10)
		_gp_bar.max_value = 1.0
		_gp_bar.value = GrandProjects.ext_progress(b)
		vb.add_child(_gp_bar)
	elif now:
		var why := GrandProjects.ext_why_not(sim, b)
		vb.add_child(_lbl("₩%s · 발전 점수 %d점 · 공사 약 %d일%s" % [SkylinesHUD._fmt_num(GrandProjects.ext_cost(t, i)), GrandProjects.EXT_POINTS[i], int(ceil(GrandProjects.ext_len(t, i) / CitySimulation.DAY_SECONDS)),
			"  —  " + why if why != "" else ""], 12, CityAdvisor.AMBER if why != "" else CityAdvisor.GREEN, true))
		var go := _btn("증축 시작", Color(0.08, 0.48, 0.32), Vector2(112, 44), func():
			var err := GrandProjects.extend(sim, b)
			if err != "":
				hud.toast(err)
			else:
				cheer.emit("grade")
			_gp_sig = ""
			hud.refresh_telemetry(sim), 14)
		go.disabled = why != ""
		go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(go)
	return box

# A turning model of the project, as far as it has been built
func _show_model(t: String, b: Dictionary) -> void:
	var p := 1.0 if b.is_empty() else GrandProjects.progress(b)
	var key := "%s|%d|%d" % [t, int(p * 24.0), 0 if b.is_empty() else GrandProjects.level(b)]
	if key == _view_key and _view != null:
		return
	_view_key = key
	if _view == null:
		_view = SubViewport.new()
		_view.own_world_3d = true
		_view.msaa_3d = Viewport.MSAA_2X if hud.compact else Viewport.MSAA_4X
		_view.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
		_view_box.add_child(_view)
		var we := WorldEnvironment.new()
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.075, 0.12, 0.185)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.60, 0.72, 0.92)
		env.ambient_light_energy = 0.42
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		we.environment = env
		_view.add_child(we)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-36, 42, 0)
		sun.light_color = Color(1.0, 0.93, 0.82)
		sun.light_energy = 0.78
		sun.shadow_enabled = not hud.compact
		sun.directional_shadow_max_distance = 1200.0
		_view.add_child(sun)
		var cam := Camera3D.new()
		cam.name = "Cam"
		cam.fov = 30.0
		cam.far = 4000.0
		_view.add_child(cam)
		_view_root = Turntable.new()
		_view.add_child(_view_root)
		var floor_mat := StandardMaterial3D.new()
		floor_mat.albedo_color = Color(0.095, 0.145, 0.21)
		floor_mat.roughness = 1.0
		_view_disc = MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.radial_segments = 64
		disc.height = 1.0
		_view_disc.mesh = disc
		_view_disc.material_override = floor_mat
		_view.add_child(_view_disc)
	for c in _view_root.get_children():
		_view_root.remove_child(c)
		c.queue_free()
	var bb := hud.model_builder
	if bb == null:
		return
	var sp: Dictionary = CitySimulation.BUILDING_SPECS[t]
	var rec := {"id": 1, "type": t, "w": float(sp["w"]), "d": float(sp["d"])}
	if p < 1.0:
		rec["gp"] = b["gp"]
	elif not b.is_empty():
		rec["gpl"] = GrandProjects.level(b)
	var holder := Node3D.new()
	GrandModels.build(bb, holder, rec, hud.compact)
	bb.batch(holder)
	_view_root.add_child(holder)
	_view_root.rotation.y = 0.5
	var r := Vector2(sp["w"], sp["d"]).length() * 0.5
	var disc_r := r * 1.07
	(_view_disc.mesh as CylinderMesh).top_radius = disc_r
	(_view_disc.mesh as CylinderMesh).bottom_radius = disc_r
	_view_disc.position.y = -0.62
	var h := GrandModels.top_of(t)
	_view_fit = Vector2(r, h)
	_aim_view()

# As close as the frame allows: the sides, the near edge and the top of the turning site all stay in view
func _aim_view() -> void:
	if _view == null or _view_box.size.x < 40.0 or _view_box.size.y < 40.0:
		return
	var r := _view_fit.x
	var h := _view_fit.y
	var c := _view.get_node("Cam") as Camera3D
	var tilt := remap(clampf(h / r, 0.25, 0.9), 0.25, 0.9, 0.52, 0.34)      # (wide, low sites are seen from higher up)
	var half := tan(deg_to_rad(c.fov * 0.5))
	var dist := maxf(r / sin(atan(half * _view_box.size.x / _view_box.size.y)),
		maxf(r * cos(tilt) + (r * sin(tilt) + h * 0.4 * cos(tilt)) / half, h * 0.6 * (sin(tilt) + cos(tilt) / half)))
	var at := Vector3(0, h * 0.40, 0)
	c.look_at_from_position(at + Vector3(0, sin(tilt), cos(tilt)) * dist * 1.04, at)

class Turntable extends Node3D:
	func _process(dt: float) -> void:
		if is_visible_in_tree() and (get_viewport() as SubViewport).get_parent().is_visible_in_tree():
			rotation.y += dt * 0.28

# ---------------------------------------------------------------------------------------------------------------
# 업적
# ---------------------------------------------------------------------------------------------------------------
func _page_awards() -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_aw_head = _lbl("", 13, SkylinesHUD.TEXT_DIM)
	vb.add_child(_aw_head)
	_aw_grid = GridContainer.new()
	_aw_grid.columns = 4 if hud.compact else 3
	_aw_grid.add_theme_constant_override("h_separation", 8)
	_aw_grid.add_theme_constant_override("v_separation", 8)
	vb.add_child(_scroll(_aw_grid))
	return vb

static func _amount(id: String, v: float) -> String:
	var key: String = CityAwards.LIST[id][2]
	match key:
		"tfr": return "%.2f" % v
		"happy", "flow", "transit", "degree", "unemp", "clean": return "%d%%" % int(v)
		"treasury", "net", "trade", "tourism": return "₩" + SkylinesHUD._fmt_num(int(v))
		"rank": return "%d위" % int(v)
		"years": return "%.1f년" % v
		"pm": return "%d㎍" % int(v)
		"best_report": return "%d점" % int(v)
	return SkylinesHUD._fmt_num(int(v))

func _fill_awards() -> void:
	var have: Array = CityAwards.data(sim)["have"]
	var sig := "%d|%d" % [int(sim.state["day"]), have.size()]
	if sig == _aw_sig:
		return
	_aw_sig = sig
	_aw_head.text = "이 도시 %d / %d  ·  지금까지 모은 업적 %d / %d%s" % [have.size(), CityAwards.LIST.size(), CityAwards.trophies().size(), CityAwards.LIST.size(),
		"  ·  창작 모드에서는 기록되지 않습니다" if GameModes.creative(sim) else "  ·  하나 달성할 때마다 발전 점수 +1"]
	for c in _aw_grid.get_children():
		_aw_grid.remove_child(c)
		c.queue_free()
	var order: Array = []
	for id in CityAwards.LIST.keys():
		var pr := CityAwards.progress(sim, id)
		var goal: float = CityAwards.LIST[id][3]
		var share := 0.0
		if goal >= 0.0:
			share = clampf(float(pr[0]) / maxf(0.001, float(pr[1])), 0.0, 1.0)
		else:
			share = clampf(float(pr[1]) / maxf(0.001, float(pr[0])), 0.0, 1.0)
		var need_pop := int(CityAwards.LIST[id][4])
		if need_pop > 0:
			share = minf(share, float(sim.state["population"]) / float(need_pop))
		var got := have.has(id)
		order.append([id, 2.0 if got else share, got, pr])
	order.sort_custom(func(a, b): return (float(a[1]) if not a[2] else -1.0) > (float(b[1]) if not b[2] else -1.0))
	for e in order:
		_aw_grid.add_child(_award_card(e[0], minf(1.0, e[1]), e[2], e[3]))

func _award_card(id: String, share: float, got: bool, pr: Array) -> Control:
	var a: Array = CityAwards.LIST[id]
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(Color(0.24, 0.19, 0.07, 0.95) if got else Color(0.10, 0.145, 0.21), Color(GOLD.r, GOLD.g, GOLD.b, 0.75) if got else Color(0.5, 0.65, 0.8, 0.18), 1, 10, 9))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.custom_minimum_size = Vector2(200, 70)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	p.add_child(hb)
	hb.add_child(_icon("trophy", 30, GOLD if got else Color(0.42, 0.50, 0.60, 0.8)))
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2)
	hb.add_child(vb)
	vb.add_child(_lbl(a[0], 14, GOLD if got else Color.WHITE))
	vb.add_child(_lbl(a[1], 11, Color(0.78, 0.86, 0.94), true))
	if not got:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var bar := _bar(SkylinesHUD.ACCENT, 6)
		bar.max_value = 1.0
		bar.value = share
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		row.add_child(_lbl(_amount(id, pr[0]), 11, SkylinesHUD.TEXT_DIM))
		vb.add_child(row)
	_ignore_mouse(p)
	return p

# ---------------------------------------------------------------------------------------------------------------
# 성적표 · 순위
# ---------------------------------------------------------------------------------------------------------------
class Radar extends Control:
	var now: Array = []
	var last: Array = []
	var px := 12
	func _draw() -> void:
		if now.is_empty():
			return
		var c := size * 0.5
		var r := minf(size.x * 0.5 - 62.0, size.y * 0.5 - 24.0)
		var n := now.size()
		var f := get_theme_default_font()
		for ring in range(1, 5):
			var pts := PackedVector2Array()
			for i in range(n + 1):
				pts.append(c + Vector2.UP.rotated(TAU * float(i % n) / float(n)) * r * float(ring) / 4.0)
			draw_polyline(pts, Color(0.6, 0.75, 0.9, 0.30 if ring == 4 else 0.14), 1.0, true)
		for set_i in range(2):
			var sc: Array = last if set_i == 0 else now
			if sc.size() != n:
				continue
			var pts := PackedVector2Array()
			for i in range(n):
				pts.append(c + Vector2.UP.rotated(TAU * float(i) / float(n)) * r * clampf(float(sc[i]) / 100.0, 0.04, 1.0))
			var col := Color(0.65, 0.72, 0.80, 0.45) if set_i == 0 else Color(0.22, 0.74, 1.0)
			if set_i == 1:
				draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.26))
			pts.append(pts[0])
			draw_polyline(pts, col, 2.0, true)
		for i in range(n):
			var d := Vector2.UP.rotated(TAU * float(i) / float(n))
			draw_line(c, c + d * r, Color(0.6, 0.75, 0.9, 0.14), 1.0)
			var txt := "%s %s" % [CityAwards.FIELDS[i], CityAwards.grade(float(now[i]))]
			var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			var at := c + d * (r + 14.0)
			at.x -= w * (0.5 - 0.5 * clampf(d.x * 1.6, -1.0, 1.0))
			at.y += px * 0.36
			draw_string(f, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, px, GoalsUI.grade_color(CityAwards.grade(float(now[i]))))

func _page_report() -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 18)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.15
	left.add_theme_constant_override("separation", 6)
	hb.add_child(left)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	left.add_child(top)
	_grade_lbl = _lbl("B", 50, GOLD)
	_grade_lbl.custom_minimum_size.x = 60
	_grade_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_grade_lbl)
	_rep_lbl = _lbl("", 13, Color(0.86, 0.92, 0.98), true)
	_rep_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_rep_lbl)
	_radar = Radar.new()
	_radar.px = _fs(13)
	_radar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_radar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_radar.custom_minimum_size.y = 170
	_radar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(_radar)
	_hist_box = HBoxContainer.new()
	_hist_box.add_theme_constant_override("separation", 5)
	left.add_child(_hist_box)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	hb.add_child(right)
	right.add_child(_lbl("전국 도시 순위", 16, Color(0.70, 0.88, 1.0)))
	_rank_box = VBoxContainer.new()
	_rank_box.add_theme_constant_override("separation", 4)
	right.add_child(_scroll(_rank_box))
	return hb

func _fill_report() -> void:
	var d := CityAwards.data(sim)
	var sig := "%d|%d|%s" % [int(sim.state["day"]), (d["reports"] as Array).size(), sim.state["city_name"]]
	if sig == _rank_sig:
		return
	_rank_sig = sig
	var sc := CityAwards.scores(sim)
	var avg := CityAwards.average(sc)
	var g := CityAwards.grade(avg)
	_grade_lbl.text = g
	_grade_lbl.add_theme_color_override("font_color", grade_color(g))
	var left := maxi(0, CityAwards.REPORT_DAYS - (int(sim.state["day"]) - int(d["rep_day"])))
	_rep_lbl.text = "지금 성적 %d점 · 다음 성적표까지 %d일\n가장 약한 분야: %s\n받는 발전 점수: S 3점 · A 2점 · B 1점" % [int(round(avg)), left, CityAwards.FIELDS[CityAwards.weakest(sc)]]
	_radar.now = sc
	var reps: Array = d["reports"]
	_radar.last = reps[reps.size() - 1]["sc"] if not reps.is_empty() else []
	_radar.queue_redraw()
	for c in _hist_box.get_children():
		_hist_box.remove_child(c)
		c.queue_free()
	if reps.is_empty():
		_hist_box.add_child(_lbl("첫 성적표가 나오면 여기에 기록이 쌓입니다", 12, SkylinesHUD.TEXT_DIM))
	for i in range(maxi(0, reps.size() - 8), reps.size()):
		var r: Dictionary = reps[i]
		var gr := CityAwards.grade(float(r["avg"]))
		var cell := PanelContainer.new()
		cell.add_theme_stylebox_override("panel", _box(Color(0.10, 0.145, 0.21), Color(0.5, 0.65, 0.8, 0.2), 1, 8, 5))
		cell.tooltip_text = "%s · %d점 · 인구 %s명" % [r["date"], int(r["avg"]), SkylinesHUD._fmt_num(int(r["pop"]))]
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		var gl := _lbl(gr, 17, grade_color(gr))
		gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(gl)
		v.add_child(_lbl(str(r["date"]).split(" ")[-1], 11, SkylinesHUD.TEXT_DIM))
		cell.add_child(v)
		_hist_box.add_child(cell)
	for c in _rank_box.get_children():
		_rank_box.remove_child(c)
		c.queue_free()
	var list := CityAwards.ranking(sim)
	var best := maxf(1.0, float(list[0][1]))
	for i in range(list.size()):
		var e: Array = list[i]
		var me: bool = e[2]
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", _box(Color(0.08, 0.30, 0.44) if me else Color(0.09, 0.13, 0.19), SkylinesHUD.ACCENT if me else Color(0.5, 0.65, 0.8, 0.12), 1, 8, 6))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		row.add_child(h)
		var nl := _lbl(str(i + 1), 15, GOLD if i < 3 else SkylinesHUD.TEXT_DIM)
		nl.custom_minimum_size.x = 26
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(nl)
		var nm := _lbl(e[0], 14, Color.WHITE if me else Color(0.84, 0.90, 0.96))
		nm.custom_minimum_size.x = 118
		nm.clip_text = true
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		h.add_child(nm)
		var bar := _bar(SkylinesHUD.ACCENT if me else Color(0.36, 0.46, 0.58), 8)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.max_value = best
		bar.value = float(e[1])
		h.add_child(bar)
		h.add_child(_lbl(SkylinesHUD._fmt_num(int(e[1])), 12, SkylinesHUD.TEXT_DIM))
		_rank_box.add_child(row)

# ---------------------------------------------------------------------------------------------------------------
# 다음 할 일 (the card at the right edge)
# ---------------------------------------------------------------------------------------------------------------
func _build_card() -> void:
	card = hud._panel(Color(0.05, 0.08, 0.13, 0.90), 14, 9)
	card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	card.offset_left = -CARD_W - 14.0; card.offset_right = -14; card.offset_top = 68
	card.visible = false
	hud._root.add_child(hud._reg(card))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	vb.add_child(head)
	head.add_child(_icon("milestone", 16, Color(0.70, 0.88, 1.0)))
	_ms_lbl = _lbl("", 12, Color(0.86, 0.93, 1.0))
	_ms_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ms_lbl.clip_text = true
	head.add_child(_ms_lbl)
	var fold := hud._icon_btn("close", Vector2(24, 24), "접기")
	fold.pressed.connect(func(): _card_open = false; refresh_card())
	head.add_child(fold)
	_ms_bar = _bar(SkylinesHUD.ACCENT, 7)
	_ms_bar.max_value = 1.0
	vb.add_child(_ms_bar)
	_gp_row = _btn("", Color(0.34, 0.23, 0.06), Vector2(0, 34), func(): open(1), 12)
	_gp_row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_gp_mini = _bar(CityAdvisor.AMBER, 5)
	_gp_mini.max_value = 1.0
	_gp_mini.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_gp_mini.offset_left = 8; _gp_mini.offset_right = -8; _gp_mini.offset_top = -8; _gp_mini.offset_bottom = -3
	_gp_row.add_child(_gp_mini)
	vb.add_child(_gp_row)
	_tips_box = VBoxContainer.new()
	_tips_box.add_theme_constant_override("separation", 5)
	vb.add_child(_tips_box)
	pill = _btn("할 일", Color(0.06, 0.24, 0.36, 0.95), Vector2(104, 36 if not hud.compact else 44), func(): _card_open = true; _next_scan = 0; refresh_card(), 13)
	pill.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	pill.offset_left = -118; pill.offset_right = -14; pill.offset_top = 68
	pill.visible = false
	hud._root.add_child(hud._reg(pill))
	_card_open = not hud.compact

func _card_allowed() -> bool:
	return sim != null and not hud._has_blocking_panel_open() and not hud._tut_panel.visible and not hud._ms_panel.visible and (not hud._touch_ui or hud._cur_tool in ["", "inspect"])

func refresh_card() -> void:
	step_aside()
	var ok := _card_allowed()
	card.visible = ok and _card_open
	pill.visible = ok and not _card_open
	if not ok:
		return
	var now := Time.get_ticks_msec()
	if now >= _next_scan:
		_next_scan = now + (1500 if sim.buildings.size() < 1200 else 5000)
		_tips = CityAdvisor.tips(sim, 3)
	if pill.visible:
		var bad := 0
		for t in _tips:
			bad += int(float(t["sev"]) >= 56.0)
		var txt := "할 일 %d" % _tips.size() if not _tips.is_empty() else "도시 목표"
		if pill.text != txt:
			pill.text = txt
		if int(bad > 0) != _pill_bad:      # (new styles are dear: only when the colour changes)
			_pill_bad = int(bad > 0)
			hud._style_btn(pill, Color(0.52, 0.26, 0.08, 0.95) if bad > 0 else Color(0.06, 0.24, 0.36, 0.95), 9)
		return
	var cur := int(sim.state["milestone"])
	var pop := int(sim.state["population"])
	if cur < CitySimulation.MILESTONES.size() - 1:
		var nx: Dictionary = CitySimulation.MILESTONES[cur + 1]
		var from := int(CitySimulation.MILESTONES[cur]["pop"])
		if pop < from:   # a town that has shrunk below its grade
			from = 0
		_ms_lbl.text = "%s까지 %s명" % [nx["name"], SkylinesHUD._fmt_num(maxi(0, int(nx["pop"]) - pop))]
		_ms_bar.value = clampf(float(pop - from) / float(maxi(1, int(nx["pop"]) - from)), 0.0, 1.0)
	else:
		_ms_lbl.text = "최고 등급 도시"
		_ms_bar.value = 1.0
	var g := GrandProjects.busy(sim)
	_gp_row.visible = not g.is_empty()
	if _gp_row.visible and g.has("gpx"):
		_gp_row.text = " %s · 증축 %d%%" % [GrandProjects.name_of(g["type"]), int(GrandProjects.ext_progress(g) * 100.0)]
		_gp_mini.value = GrandProjects.ext_progress(g)
	elif _gp_row.visible:
		_gp_row.text = " %s %s" % [GrandProjects.name_of(g["type"]), "공사 중단" if bool(g["gp"]["wait"]) else "· %s %d%%" % [GrandProjects.STAGES[int(g["gp"]["s"])], int(GrandProjects.progress(g) * 100.0)]]
		_gp_mini.value = GrandProjects.progress(g)
	var sig := ""
	for t in _tips:
		sig += "%s|%s|%s;" % [t["id"], t["title"], t["line"]]
	if sig == _tips_sig:
		return
	_tips_sig = sig
	for c in _tips_box.get_children():
		_tips_box.remove_child(c)
		c.queue_free()
	if _tips.is_empty():
		_tips_box.add_child(_lbl("도시가 잘 돌아가고 있습니다", 12, CityAdvisor.GREEN))
	for t in _tips:
		_tips_box.add_child(_tip_btn(t))
	card.reset_size()

func _tip_btn(t: Dictionary) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(CARD_W - 18.0, 50 if hud.compact else 46)
	var col: Color = t["color"]
	for st in ["normal", "disabled"]:
		b.add_theme_stylebox_override(st, _box(Color(0.10, 0.15, 0.215, 0.96), Color(col.r, col.g, col.b, 0.45), 1, 9, 4))
	for st in ["hover", "pressed"]:
		b.add_theme_stylebox_override(st, _box(Color(0.14, 0.21, 0.30, 0.98), col, 1, 9, 4))
	b.tooltip_text = "%s\n%s\n▸ %s" % [t["title"], t["line"], t["act"]]
	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 9; hb.offset_right = -8
	hb.add_theme_constant_override("separation", 9)
	b.add_child(hb)
	hb.add_child(_icon(t["icon"], 24, col))
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 0)
	hb.add_child(vb)
	for e in [[t["title"], 13, Color.WHITE], [t["line"], 11, Color(0.74, 0.82, 0.90)]]:
		var l := _lbl(e[0], e[1], e[2])
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		vb.add_child(l)
	_ignore_mouse(b)
	b.pressed.connect(func(): hud.ui_clicked.emit(); go_requested.emit(t["go"]))
	return b

# ---------------------------------------------------------------------------------------------------------------
# Banners
# ---------------------------------------------------------------------------------------------------------------
func _build_banner() -> void:
	_ban = PanelContainer.new()
	_ban.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_ban.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_ban.offset_top = 104
	_ban.z_index = 58
	_ban.visible = false
	_ban.mouse_filter = Control.MOUSE_FILTER_STOP
	_ban.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	hud._root.add_child(hud._reg(_ban))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	_ban.add_child(hb)
	_ban_icon = _icon("trophy", 38, GOLD)
	hb.add_child(_ban_icon)
	_ban_big = _lbl("", 38, GOLD)
	hb.add_child(_ban_big)
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 1)
	hb.add_child(vb)
	_ban_title = _lbl("", 18)
	vb.add_child(_ban_title)
	_ban_line = _lbl("", 13, Color(0.86, 0.92, 0.98))
	vb.add_child(_ban_line)
	_ignore_mouse(_ban)
	_ban.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			hud.ui_clicked.emit()
			var go := _ban_go
			_hide_banner()
			go_requested.emit(go))

func banner(icon: String, col: Color, big: String, title: String, line: String, go: Dictionary = {}) -> void:
	if sim != null and sim.quiet:
		return
	hud.drop_new_toasts()
	_ban_queue.append([icon, col, big, title, line, go])
	if _ban_queue.size() > 6:
		_ban_queue.pop_front()
	if not _ban.visible:
		_next_banner()

# Where the banner on the screen ends, 0: there is none
func banner_end() -> float:
	return 104.0 + _ban.size.y if _ban != null and _ban.visible else 0.0

# A window in the middle of the screen is being read: a banner would lie on top of it
func _reading() -> bool:
	return hud._has_blocking_panel_open() and not hud._insp.visible \
		or not hud.compact and hud.alert_card != null and hud.alert_card.visible      # (on a phone that one is at the bottom)

func step_aside() -> void:
	if _ban.visible and _reading():
		_hide_banner()

func _next_banner() -> void:
	if _ban_queue.is_empty() or hud._root == null or not hud._root.is_inside_tree():
		_ban.visible = false
		return
	if _reading():      # ... so it comes when the window is closed
		_ban.visible = false
		if not _ban_wait:
			_ban_wait = true
			hud.get_tree().create_timer(0.4).timeout.connect(func():
				_ban_wait = false
				if not _ban.visible:
					_next_banner())
		return
	var e: Array = _ban_queue.pop_front()
	var col: Color = e[1]
	var sb := _box(Color(0.05, 0.08, 0.13, 0.96), col, 2, 16, 14)
	sb.shadow_color = Color(col.r, col.g, col.b, 0.35)
	sb.shadow_size = 16
	_ban.add_theme_stylebox_override("panel", sb)
	_ban_icon.visible = e[2] == ""
	_ban_big.visible = e[2] != ""
	_ban_icon.set_icon(e[0], col)
	_ban_big.text = e[2]
	_ban_big.add_theme_color_override("font_color", col)
	_ban_title.text = e[3]
	_ban_line.text = e[4]
	_ban_go = e[5]
	_ban.reset_size()
	var half := _ban.size.x * 0.5      # (left to itself, its left edge stays where the banner before had it)
	_ban.offset_left = -half
	_ban.offset_right = half
	_ban.visible = true
	hud.place_toasts()
	_ban.modulate = Color(1, 1, 1, 0)
	_ban.offset_top = 78
	if _ban_tw != null and _ban_tw.is_valid():
		_ban_tw.kill()
	_ban_tw = hud.create_tween()
	_ban_tw.tween_property(_ban, "modulate:a", 1.0, 0.25)
	_ban_tw.parallel().tween_property(_ban, "offset_top", 104.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_ban_tw.tween_interval(3.6 if _ban_queue.is_empty() else 2.2)
	_ban_tw.tween_property(_ban, "modulate:a", 0.0, 0.35)
	_ban_tw.tween_callback(func(): _ban.visible = false; _next_banner())

func _hide_banner() -> void:
	if _ban_tw != null and _ban_tw.is_valid():
		_ban_tw.kill()
	_ban.visible = false
	_next_banner()
