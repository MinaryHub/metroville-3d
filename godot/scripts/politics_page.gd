class_name PoliticsPage
extends RefCounted

# The page "공약 · 선거" of the goals window: the pledges to choose from or to keep, how the citizens would vote today and why.
# The rules live in CityPolitics.

const RIVAL := Color(1.0, 0.50, 0.42)
const LV_COLORS: Array[Color] = [Color(0.50, 0.90, 0.56), Color(0.45, 0.78, 1.0), Color(1.0, 0.68, 0.32)]

var ui: GoalsUI
var page: HBoxContainer
var _left: VBoxContainer
var _right: VBoxContainer
var _sig := ""

# How the votes would split: the mayor from the left, the rival from the right, the line to pass in the middle
class Gauge extends Control:
	var share := 50.0
	var px := 13
	var me := "현 시장"
	var them := ""
	func _draw() -> void:
		var f := get_theme_default_font()
		var h := 26.0
		var y := size.y - h
		var x := size.x * clampf(share / 100.0, 0.06, 0.94)
		var a := StyleBoxFlat.new()
		a.bg_color = SkylinesHUD.ACCENT
		a.corner_radius_top_left = 8; a.corner_radius_bottom_left = 8
		var b := StyleBoxFlat.new()
		b.bg_color = PoliticsPage.RIVAL.darkened(0.28)
		b.corner_radius_top_right = 8; b.corner_radius_bottom_right = 8
		draw_style_box(a, Rect2(0, y, x - 1.0, h))
		draw_style_box(b, Rect2(x + 1.0, y, size.x - x - 1.0, h))
		draw_line(Vector2(size.x * 0.5, y - 5.0), Vector2(size.x * 0.5, y + h), Color(1, 1, 1, 0.9), 2.0)
		draw_string(f, Vector2(2, y - 9.0), me, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0.80, 0.92, 1.0))
		draw_string(f, Vector2(0, y - 9.0), them, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 2.0, px, PoliticsPage.RIVAL)
		draw_string(f, Vector2(9, y + h * 0.5 + px * 0.38), "%.1f%%" % share, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0.02, 0.08, 0.14))
		draw_string(f, Vector2(0, y + h * 0.5 + px * 0.38), "%.1f%%" % (100.0 - share), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 9.0, px, Color.WHITE)

func build(g: GoalsUI) -> Control:
	ui = g
	page = HBoxContainer.new()
	page.add_theme_constant_override("separation", 18)
	_left = VBoxContainer.new()
	_right = VBoxContainer.new()
	for e in [[_left, 1.45], [_right, 1.0]]:
		var vb: VBoxContainer = e[0]
		vb.add_theme_constant_override("separation", 8)
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.size_flags_stretch_ratio = e[1]
		page.add_child(vb)
	return page

func reset() -> void:
	_sig = ""

func fill(sim: CitySimulation) -> void:
	var d := CityPolitics.data(sim)
	var share := CityPolitics.forecast(sim) if CityPolitics.active(sim) and int(d["vote"]) > 0 else 0.0
	var sig := "%s|%s|%s|%s|%d|%d|%d" % [d["on"], str(d["offer"]).hash(), str(d["pick"]), d.has("ready"), int(sim.state["day"]), int(share * 4.0), int(sim.state["population"]) / 50 if int(d["vote"]) == 0 else 0]
	for p in d["pledges"]:
		sig += "|%d" % int(CityPolitics.progress(sim, p) * 40.0)
	if sig == _sig:
		return
	_sig = sig
	for vb in [_left, _right]:
		for c in vb.get_children():
			vb.remove_child(c)
			c.queue_free()
	_right.visible = false
	if not CityPolitics.allowed(sim):
		_notice("선거가 없는 도시입니다", "시나리오와 오늘의 도전, 창작 모드에는 정해진 목표가 따로 있어 선거를 치르지 않습니다.")
		return
	if not bool(d["on"]):
		_notice("선거를 껐습니다", "공약과 선거 없이 도시를 운영합니다. 다시 켜면 다음 공약부터 시작합니다.")
		_left.add_child(ui._btn("선거 켜기", Color(0.08, 0.48, 0.32), Vector2(180, 44), func(): CityPolitics.set_on(sim, true); CityPolitics.on_day(sim); _again(sim), 15))
		return
	if int(d["vote"]) == 0:
		_notice("인구 %d명이 되면 첫 공약을 고릅니다" % CityPolitics.FIRST_POP, "공약을 지키면 발전 점수를 받고, 해마다 %d월에 열리는 시장 선거에서 표를 얻습니다. 투표는 인구 %s명부터 합니다." % [CityPolitics.ELECTION_MONTH, SkylinesHUD._fmt_num(CityPolitics.VOTE_POP)])
		var bar := ui._bar(SkylinesHUD.ACCENT, 12)
		bar.max_value = CityPolitics.FIRST_POP
		bar.value = int(sim.state["population"])
		_left.add_child(bar)
		return
	_right.visible = true
	if CityPolitics.choosing(sim):
		_fill_offer(sim, d)
	else:
		_fill_term(sim, d)
	_fill_poll(sim, d, share)

func _again(sim: CitySimulation) -> void:
	_sig = ""
	fill(sim)

func _notice(title: String, line: String) -> void:
	_left.add_child(ui._lbl(title, 19, GoalsUI.GOLD))
	_left.add_child(ui._lbl(line, 14, Color(0.86, 0.92, 0.98), true))

func _badge(text: String, col: Color) -> Control:
	var p := PanelContainer.new()
	var sb := GoalsUI._box(Color(col.r, col.g, col.b, 0.20), Color(col.r, col.g, col.b, 0.8), 1, 7, 0)
	sb.content_margin_left = 7; sb.content_margin_right = 7
	p.add_theme_stylebox_override("panel", sb)
	p.add_child(ui._lbl(text, 11, col))
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return p

# --- choosing ---------------------------------------------------------------------------------------------------
func _fill_offer(sim: CitySimulation, d: Dictionary) -> void:
	var vote := str(d["why"]) == "vote"
	_left.add_child(ui._lbl("시장 선거까지 %d일 — 다음 임기의 공약을 고르세요" % CityPolitics.days_to_vote(sim) if vote else "이번 임기에 지킬 공약을 고르세요", 18, GoalsUI.GOLD))
	_left.add_child(ui._lbl("최대 %d개. 어려운 공약일수록 표와 발전 점수를 많이 얻지만, 지키지 못하면 다음 선거에서 표를 잃습니다." % CityPolitics.MAX_PLEDGES, 12, SkylinesHUD.TEXT_DIM, true))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_left.add_child(ui._scroll(grid))
	for i in range((d["offer"] as Array).size()):
		grid.add_child(_offer_card(sim, i, d["offer"][i], vote))

func _offer_card(sim: CitySimulation, i: int, p: Dictionary, vote: bool) -> Button:
	var on := CityPolitics.picked(sim, i)
	var lv := int(p["lv"])
	var col := LV_COLORS[lv]
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(220, 112 if ui.hud.compact else 98)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_contents = true
	var bg := Color(0.08, 0.28, 0.42) if on else Color(0.11, 0.155, 0.225)
	for st in ["normal", "disabled"]:
		b.add_theme_stylebox_override(st, GoalsUI._box(bg, SkylinesHUD.ACCENT if on else Color(0.5, 0.65, 0.8, 0.25), 2 if on else 1))
	for st in ["hover", "pressed"]:
		b.add_theme_stylebox_override(st, GoalsUI._box(bg.lightened(0.07), SkylinesHUD.ACCENT, 2))
	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 11; hb.offset_right = -10; hb.offset_top = 6; hb.offset_bottom = -6
	hb.add_theme_constant_override("separation", 11)
	b.add_child(hb)
	hb.add_child(ui._icon(CityPolitics.KINDS[p["m"]][0], 32, col))
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 4)
	hb.add_child(vb)
	vb.add_child(ui._lbl(CityPolitics.text(p), 15, Color.WHITE, true))
	vb.add_child(ui._lbl("지금 %s" % CityPolitics.amount(p["m"], CityPolitics.metric(sim, p["m"])), 12, Color(0.76, 0.84, 0.92)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	row.add_child(_badge(CityPolitics.LV_NAMES[lv], col))
	row.add_child(ui._lbl("지키면 발전 점수 +%d%s" % [CityPolitics.LV_POINTS[lv], " · 지금 표 +%s" % _num(CityPolitics.HOPE[lv]) if vote else ""], 11, Color(0.96, 0.84, 0.52)))
	vb.add_child(row)
	hb.add_child(ui._icon("check" if on else "none", 22, SkylinesHUD.ACCENT if on else Color(0, 0, 0, 0)))
	GoalsUI._ignore_mouse(b)
	b.pressed.connect(func():
		ui.hud.ui_clicked.emit()
		if CityPolitics.toggle(sim, i):
			CityPolitics.data(sim).erase("ready")
			_again(sim)
		else:
			ui.hud.toast("공약은 %d개까지 고를 수 있습니다" % CityPolitics.MAX_PLEDGES))
	return b

static func _num(v: float) -> String:
	return ("%.1f" % v).trim_suffix(".0")

# --- between the elections ----------------------------------------------------------------------------------------
func _fill_term(sim: CitySimulation, d: Dictionary) -> void:
	var left := CityPolitics.days_to_vote(sim)
	var pledges: Array = d["pledges"]
	if bool(d["joint"]):
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", GoalsUI._box(Color(0.30, 0.12, 0.09, 0.95), RIVAL, 1, 10, 9))
		box.add_child(ui._lbl("공동 시정 · 지난 선거에서 져서 %s 후보와 시정을 함께 맡고 있습니다. 다음 선거까지 행정비가 %d%% 더 들고, 상대의 공약 하나도 함께 지켜야 합니다." % [
			(d["hist"] as Array)[-1]["rival"] if not (d["hist"] as Array).is_empty() else d["rival"], int(CityPolitics.JOINT_ADMIN * 100.0)], 13, Color(1.0, 0.88, 0.84), true))
		_left.add_child(box)
	_left.add_child(ui._lbl("이번 임기 공약", 18, GoalsUI.GOLD))
	if pledges.is_empty():
		_left.add_child(ui._lbl("지금은 공약이 없습니다. 다음 선거 %d일 전부터 새 공약을 고를 수 있습니다." % CityPolitics.CAMPAIGN_DAYS, 13, SkylinesHUD.TEXT_DIM, true))
	for p in pledges:
		_left.add_child(_pledge_row(sim, p))
	_left.add_child(ui._lbl("다음 시장 선거까지 %d일%s" % [left, "" if int(sim.state["population"]) >= CityPolitics.VOTE_POP else " · 인구 %s명이 되어야 투표가 열립니다" % SkylinesHUD._fmt_num(CityPolitics.VOTE_POP)], 13, Color(0.80, 0.90, 1.0)))
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left.add_child(gap)
	_left.add_child(ui._lbl("지난 선거", 14, Color(0.70, 0.88, 1.0)))
	var hist: Array = d["hist"]
	if hist.is_empty():
		_left.add_child(ui._lbl("첫 선거를 치르면 여기에 기록이 쌓입니다", 12, SkylinesHUD.TEXT_DIM))
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for i in range(maxi(0, hist.size() - 6), hist.size()):
		var h: Dictionary = hist[i]
		var win: bool = h["win"]
		var cell := PanelContainer.new()
		cell.add_theme_stylebox_override("panel", GoalsUI._box(Color(0.07, 0.22, 0.32) if win else Color(0.28, 0.11, 0.09), SkylinesHUD.ACCENT if win else RIVAL, 1, 8, 6))
		cell.tooltip_text = "%d년 · 상대 %s · 지킨 공약 %d/%d" % [int(h["year"]), h["rival"], int(h["kept"]), int(h["of"])]
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.add_child(ui._lbl("%d년 %s" % [int(h["year"]), "당선" if win else "낙선"], 12, Color.WHITE))
		v.add_child(ui._lbl("%.1f%% · 공약 %d/%d" % [float(h["share"]), int(h["kept"]), int(h["of"])], 11, SkylinesHUD.TEXT_DIM))
		cell.add_child(v)
		row.add_child(cell)
	_left.add_child(row)

func _pledge_row(sim: CitySimulation, p: Dictionary) -> Control:
	var kept := bool(p.get("kept", false))
	var lv := int(p["lv"])
	var col := CityAdvisor.GREEN if kept else (RIVAL if p.has("rival") else LV_COLORS[lv])
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", GoalsUI._box(Color(0.08, 0.22, 0.15) if kept else Color(0.10, 0.145, 0.21), Color(col.r, col.g, col.b, 0.6), 1, 10, 9))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	box.add_child(hb)
	hb.add_child(ui._icon(CityPolitics.KINDS[p["m"]][0], 30, col))
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 4)
	hb.add_child(vb)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	vb.add_child(top)
	top.add_child(ui._lbl(CityPolitics.text(p), 15, Color.WHITE, true))
	if p.has("rival"):
		top.add_child(_badge("상대 공약", RIVAL))
	top.add_child(_badge("지켰습니다" if kept else CityPolitics.LV_NAMES[lv], col))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	vb.add_child(row)
	var bar := ui._bar(col, 9)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.max_value = 1.0
	bar.value = CityPolitics.progress(sim, p)
	row.add_child(bar)
	row.add_child(ui._lbl("지금 %s · 발전 점수 +%d" % [CityPolitics.amount(p["m"], CityPolitics.metric(sim, p["m"])), CityPolitics.LV_POINTS[lv]], 12, Color(0.80, 0.87, 0.94)))
	return box

# --- the poll -------------------------------------------------------------------------------------------------------
func _fill_poll(sim: CitySimulation, d: Dictionary, share: float) -> void:
	_right.add_child(ui._lbl("오늘 투표한다면", 16, Color(0.70, 0.88, 1.0)))
	var g := Gauge.new()
	g.custom_minimum_size.y = 54 + (4 if ui.hud.compact else 0)
	g.px = ui._fs(13)
	g.share = share
	g.them = "%s 후보" % d["rival"]
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right.add_child(g)
	_right.add_child(ui._lbl("“%s”" % CityPolitics.attack_line(sim), 12, Color(1.0, 0.72, 0.66), true))
	_right.add_child(ui._lbl("시장 지지율 %d%% · 이렇게 정해집니다" % int(round(CityPolitics.approval(sim))), 13, Color(0.86, 0.92, 0.98)))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 3)
	_right.add_child(ui._scroll(list))
	for r in CityPolitics.reasons(sim):
		var v := float(r[1])
		_reason(list, r[0], v, CityAdvisor.GREEN if v > 0.0 else (CityAdvisor.RED if v < 0.0 else SkylinesHUD.TEXT_DIM))
	list.add_child(ui._lbl("%s 후보 지지율 %d%%" % [d["rival"], int(round(CityPolitics.rival_power(sim)))], 13, RIVAL))
	for r in CityPolitics.rival_reasons(sim):
		_reason(list, r[0], float(r[1]), RIVAL)
	if CityPolitics.choosing(sim):
		var n := (d["pick"] as Array).size()
		var vote := str(d["why"]) == "vote"
		var done := d.has("ready")
		var go := ui._btn("발표했습니다 · 투표일까지 바꿀 수 있습니다" if done else ("공약을 골라 주세요" if n == 0 else ("공약 %d개 발표하기" if vote else "공약 %d개로 확정하기") % n), Color(0.08, 0.48, 0.32), Vector2(0, 48), func():
			var err := CityPolitics.confirm(sim)
			if err != "":
				ui.hud.toast(err)
				return
			ui.cheer.emit("grade")
			_again(sim), 16)
		go.disabled = n == 0 or done
		_right.add_child(go)
	else:
		var off := ui._btn("이 도시에서 선거 끄기", SkylinesHUD.BTN_BG, Vector2(0, 34), func():
			ui.hud.ask_confirm("선거 끄기", "이 도시에서는 공약과 시장 선거를 하지 않습니다. 지금 공약은 사라지고, 언제든 다시 켤 수 있습니다.", "끄기", func():
				CityPolitics.set_on(sim, false)
				CityPolitics.data(sim)["pledges"] = []
				_again(sim), false), 12)
		_right.add_child(off)

func _reason(list: VBoxContainer, text: String, v: float, col: Color) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(ui._lbl(text, 13, Color(0.84, 0.90, 0.96), true))
	row.add_child(ui._lbl(("+" if v > 0.0 else "") + _num(v), 13, col))
	list.add_child(row)
