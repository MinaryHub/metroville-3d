class_name StartUI
extends RefCounted

# The title screen. The city turns slowly behind it; the left side lists what can be played, the card on the right
# shows the details of the choice (a new city, the challenge of the day, the scenarios). The same card founds a new
# city from the game menu, then without the title around it.

signal opened
signal closed
signal continue_requested(slot: String)
signal found_requested(opts: Dictionary)      # {"name", "map", "level"}

const CITY_NAMES := ["새빛시", "한솔시", "누리시", "가온시", "다솜시", "해오름시", "별가람시", "솔내시", "아라시", "미르시", "윤슬시", "늘봄시", "하람시", "온새미시", "푸른솔시", "달맞이시"]
const NAV_W := 356.0
# offset from the centre, yaw, pitch, distance, degrees per second, share of the picture the subject moves right
const SHOTS := [
	[Vector3(-30, 0, -10), 200.0, 17.0, 560.0, 2.6, 0.20],
	[Vector3(120, 0, 60), 96.0, 13.0, 330.0, 2.2, 0.16],
	[Vector3(-60, 0, 40), 318.0, 24.0, 880.0, -2.2, 0.20],
]
const SHOT_SECS := 15.0

var hud: SkylinesHUD
var root: Control
var title := false                 # the title screen itself (not just the card over a running city)
var center := Vector3(TerrainField.WORLD_CENTER, 24.0, TerrainField.WORLD_CENTER)   # what the camera circles
var _look_btn: Button
var continue_btn: Button
var _continue_sub: Label
var _daily_sub: Label
var _sc_sub: Label
var _slot := ""
var _dim: ColorRect
var _shade: TextureRect
var _cut: ColorRect
var _nav: VBoxContainer
var _foot: Label
var _notice: Label
var _card: PanelContainer
var _card_title: Label
var _body: VBoxContainer
var _page := ""
var _name_edit: LineEdit
var _map := "default"
var _level := "normal"
var _shot := 0
var _shot_t := 0.0
var _tw: Tween

func build(h: SkylinesHUD) -> void:
	hud = h
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.theme = hud._root.theme
	root.z_index = 48
	root.visible = false
	hud.add_child(root)
	_dim = ColorRect.new()
	_dim.color = Color(0.02, 0.04, 0.08, 0.60)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_dim)
	_cut = ColorRect.new()
	_cut.color = Color(0.01, 0.02, 0.04, 0.0)
	_cut.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cut.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_cut)
	_shade = TextureRect.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(0.015, 0.035, 0.075, 0.94), Color(0.02, 0.045, 0.09, 0.66), Color(0.02, 0.05, 0.10, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 128
	gt.height = 4
	_shade.texture = gt
	_shade.stretch_mode = TextureRect.STRETCH_SCALE
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.anchor_right = 0.62
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_shade)
	_build_nav()
	_build_card()

func _fs(px: int) -> int:
	return px + (1 if hud.compact else 0)

func _lbl(text: String, px: int, col: Color = Color.WHITE, wrap: bool = false) -> Label:
	var l := hud._label(text, _fs(px), col)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

func _icon(key: String, sz: float, col: Color) -> UiIcons:
	var ic := UiIcons.new()
	ic.custom_minimum_size = Vector2(sz, sz)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.set_icon(key, col)
	return ic

# ---------------------------------------------------------------------------------------------------------------
# Left side
# ---------------------------------------------------------------------------------------------------------------
class Skyline extends Control:
	const BARS := [0.36, 0.58, 0.44, 0.82, 1.0, 0.66, 0.50, 0.74, 0.40]
	func _draw() -> void:
		var n := BARS.size()
		var w := size.x / float(n)
		for i in range(n):
			var h: float = size.y * BARS[i]
			var k := float(i) / float(n - 1)
			draw_rect(Rect2(w * float(i) + 1.0, size.y - h, w - 2.0, h), Color(0.22, 0.70, 1.0).lerp(Color(1.0, 0.72, 0.36), k))
			for j in range(int(h / 7.0) - 1):
				if (i * 7 + j * 3) % 4 != 0:
					draw_rect(Rect2(w * float(i) + w * 0.34, size.y - h + 5.0 + float(j) * 7.0, w * 0.32, 2.6), Color(1.0, 1.0, 0.92, 0.75))

func _build_nav() -> void:
	_nav = VBoxContainer.new()
	_nav.add_theme_constant_override("separation", 7)
	_nav.anchor_top = 0.5
	_nav.anchor_bottom = 0.5
	_nav.grow_vertical = Control.GROW_DIRECTION_BOTH
	_nav.offset_left = 46
	_nav.offset_right = 46 + NAV_W
	root.add_child(_nav)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	_nav.add_child(head)
	var sky := Skyline.new()
	sky.custom_minimum_size = Vector2(62, 46)
	sky.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(sky)
	var heavy := FontVariation.new()
	heavy.base_font = hud._ui_font
	heavy.variation_embolden = 0.9
	heavy.spacing_glyph = 2
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", -4)
	head.add_child(tv)
	var t1 := _lbl("METROVILLE", 34, Color(0.94, 0.98, 1.0))
	t1.add_theme_font_override("font", heavy)
	tv.add_child(t1)
	tv.add_child(_lbl("당신이 만드는 3D 도시", 14, Color(0.62, 0.84, 1.0)))
	var gap := Control.new()
	gap.custom_minimum_size.y = 4 if hud.compact else 14
	_nav.add_child(gap)
	var c := _nav_btn("play", "이어하기", "", SkylinesHUD.ACCENT, func(): continue_requested.emit(_slot), true)
	continue_btn = c[0]
	_continue_sub = c[1]
	_nav_btn("crane", "새 도시", "지형과 난이도를 골라 빈 땅에서 시작", Color(0.36, 0.84, 0.52), func(): show_page("new"))
	_daily_sub = _nav_btn("dice", "오늘의 도전", "", Color(1.0, 0.72, 0.30), func(): show_page("daily"))[1]
	_sc_sub = _nav_btn("trophy", "시나리오", "", Color(1.0, 0.56, 0.52), func(): show_page("scenario"))[1]
	_nav_btn("edu", "튜토리얼", "처음이라면 여기부터", Color(0.76, 0.62, 1.0), func(): close(); hud.tutorial_requested.emit())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	_nav.add_child(row)
	for e in [["예시 도시 둘러보기", func(): close()], ["저장 목록 · 설정", func(): close(); hud.open_menu(); hud.select_menu_tab(1)]]:
		var b := Button.new()
		b.text = e[0]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2((NAV_W - 7.0) * 0.5, 40)
		b.add_theme_font_size_override("font_size", _fs(13))
		hud._style_btn(b, Color(0.07, 0.11, 0.17, 0.80), 10)
		var cb: Callable = e[1]
		b.pressed.connect(func(): hud.ui_clicked.emit(); cb.call())
		row.add_child(b)
		if _look_btn == null:
			_look_btn = b
	_foot = _lbl("", 11, Color(0.60, 0.70, 0.80))
	_nav.add_child(_foot)
	_notice = _lbl("", 13, Color(1.0, 0.72, 0.40), true)
	_notice.visible = false
	_nav.add_child(_notice)

func _nav_btn(icon: String, text: String, sub: String, col: Color, cb: Callable, strong: bool = false) -> Array:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(NAV_W, 54 if not hud.compact else 50)
	b.clip_contents = true
	var nb := GoalsUI._box(Color(0.06, 0.10, 0.16, 0.78) if not strong else Color(col.r * 0.55, col.g * 0.62, col.b * 0.72, 0.96), Color(col.r, col.g, col.b, 0.0), 0, 10, 4)
	nb.border_width_left = 4
	nb.border_color = col
	var hb := nb.duplicate() as StyleBoxFlat
	hb.bg_color = Color(col.r * 0.42 + 0.03, col.g * 0.42 + 0.03, col.b * 0.42 + 0.04, 0.95) if not strong else nb.bg_color.lightened(0.14)
	hb.border_width_left = 7
	b.add_theme_stylebox_override("normal", nb)
	b.add_theme_stylebox_override("disabled", nb)
	b.add_theme_stylebox_override("hover", hb)
	b.add_theme_stylebox_override("pressed", hb)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 18
	row.offset_right = -10
	row.add_theme_constant_override("separation", 14)
	b.add_child(row)
	row.add_child(_icon(icon, 24, Color.WHITE if strong else col))
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", -1)
	row.add_child(vb)
	vb.add_child(_lbl(text, 17))
	var s := _lbl(sub, 12, Color(0.80, 0.88, 0.96) if not strong else Color(0.92, 0.97, 1.0))
	s.clip_text = true
	s.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	vb.add_child(s)
	GoalsUI._ignore_mouse(b)
	b.mouse_entered.connect(func(): if b.is_inside_tree(): b.create_tween().tween_property(row, "offset_left", 26.0, 0.12))
	b.mouse_exited.connect(func(): if b.is_inside_tree(): b.create_tween().tween_property(row, "offset_left", 18.0, 0.16))
	b.pressed.connect(func(): hud.ui_clicked.emit(); cb.call())
	_nav.add_child(b)
	return [b, s]

# ---------------------------------------------------------------------------------------------------------------
# The card
# ---------------------------------------------------------------------------------------------------------------
func _build_card() -> void:
	_card = hud._panel(Color(0.045, 0.075, 0.125, 0.96), 18, 18)
	_card.visible = false
	_card.anchor_top = 0.5
	_card.anchor_bottom = 0.5
	root.add_child(_card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_card.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	_card_title = _lbl("", 21, Color(0.86, 0.95, 1.0))
	_card_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_card_title)
	var x := hud._icon_btn("close", Vector2(38, 38), "닫기 (Esc)")
	x.pressed.connect(func(): back())
	head.add_child(x)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 9)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.scroll_deadzone = 12
	sc.add_child(_body)
	vb.add_child(sc)

func _vp() -> Vector2:
	return hud.get_viewport().get_visible_rect().size if hud.get_viewport() != null else Vector2(1280, 720)

func fit(vp: Vector2) -> void:
	if root == null:
		return
	var tall: float = {"new": 524.0, "daily": 446.0, "scenario": 560.0}.get(_page, 540.0)
	var h := minf(tall, vp.y - 28.0)
	var w := minf(560.0, vp.x - 28.0)
	if title:
		w = minf(w, maxf(360.0, vp.x - 46.0 - NAV_W - 60.0))
		_card.anchor_left = 1.0
		_card.anchor_right = 1.0
		_card.offset_right = -minf(46.0, vp.x * 0.03)
		_card.offset_left = _card.offset_right - w
	else:
		_card.anchor_left = 0.5
		_card.anchor_right = 0.5
		_card.offset_left = -w * 0.5
		_card.offset_right = w * 0.5
	_card.offset_top = -h * 0.5
	_card.offset_bottom = h * 0.5
	# short windows: the list of buttons shrinks to fit
	var need := _nav.get_combined_minimum_size().y
	var k := clampf((vp.y - 20.0) / maxf(1.0, need), 0.55, 1.0)
	_nav.pivot_offset = Vector2(0, _nav.size.y * 0.5)
	_nav.scale = Vector2(k, k)

func _clear_body() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()

func show_page(p: String) -> void:
	if _page == p and _card.visible:
		back()
		return
	_page = p
	_clear_body()
	match p:
		"new": _fill_new()
		"daily": _fill_daily()
		"scenario": _fill_scenarios()
	_card.visible = true
	fit(_vp())
	if hud.is_inside_tree():
		_card.modulate.a = 0.0
		var tw := hud.create_tween()
		tw.tween_property(_card, "modulate:a", 1.0, 0.18)

func _big(text: String, col: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 50)
	b.add_theme_font_size_override("font_size", _fs(17))
	hud._style_btn(b, col, 11)
	b.pressed.connect(func(): hud.ui_clicked.emit(); cb.call())
	return b

func _choice(sel: bool, col: Color, h: float, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, h)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_contents = true
	var bg := Color(col.r * 0.26 + 0.03, col.g * 0.26 + 0.04, col.b * 0.26 + 0.05) if sel else Color(0.095, 0.14, 0.205)
	for st in ["normal", "disabled"]:
		b.add_theme_stylebox_override(st, GoalsUI._box(bg, col if sel else Color(0.5, 0.65, 0.8, 0.20), 2 if sel else 1, 10, 4))
	for st in ["hover", "pressed"]:
		b.add_theme_stylebox_override(st, GoalsUI._box(bg.lightened(0.08), col, 2, 10, 4))
	b.pressed.connect(func(): hud.ui_clicked.emit(); cb.call())
	return b

func _row_in(b: Button, icon: String, col: Color, head: String, sub: String, right: String = "") -> void:
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 11; row.offset_right = -10; row.offset_top = 5; row.offset_bottom = -5
	row.add_theme_constant_override("separation", 11)
	b.add_child(row)
	if icon != "":
		row.add_child(_icon(icon, 26, col))
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 0)
	row.add_child(vb)
	var top := HBoxContainer.new()
	vb.add_child(top)
	var hl := _lbl(head, 15)
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(hl)
	if right != "":
		top.add_child(_lbl(right, 13, GoalsUI.GOLD))
	if sub != "":
		vb.add_child(_lbl(sub, 12, Color(0.76, 0.84, 0.92), true))
	GoalsUI._ignore_mouse(b)

func _head(text: String) -> Label:
	return _lbl(text, 13, Color(0.62, 0.84, 1.0))

# --- a new city --------------------------------------------------------------------------------------------------
func _fill_new() -> void:
	_card_title.text = "새 도시"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_body.add_child(row)
	var was := _name_edit.text if _name_edit != null and is_instance_valid(_name_edit) else ""
	_name_edit = LineEdit.new()
	_name_edit.text = was if was != "" else CITY_NAMES[randi() % CITY_NAMES.size()]
	_name_edit.max_length = 12
	_name_edit.placeholder_text = "도시 이름"
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.custom_minimum_size.y = 44
	_name_edit.add_theme_font_size_override("font_size", _fs(18))
	row.add_child(_name_edit)
	var dice := hud._icon_btn("dice", Vector2(46, 44), "다른 이름")
	dice.pressed.connect(func(): _name_edit.text = CITY_NAMES[(CITY_NAMES.find(_name_edit.text) + 1 + randi() % (CITY_NAMES.size() - 2)) % CITY_NAMES.size()])
	row.add_child(dice)
	_body.add_child(_head("지형"))
	var maps := GridContainer.new()
	maps.columns = 4 if fit_width() > 470.0 else 2
	maps.add_theme_constant_override("h_separation", 7)
	maps.add_theme_constant_override("v_separation", 7)
	_body.add_child(maps)
	var tip := ""
	for t in TerrainField.TEMPLATES:
		var id: String = t["id"]
		var b := _choice(id == _map, SkylinesHUD.ACCENT, 42, func(): _map = id; _refill())
		b.text = t["name"]
		b.add_theme_font_size_override("font_size", _fs(14))
		b.tooltip_text = t["tip"]
		maps.add_child(b)
		if id == _map:
			tip = t["tip"]
	_body.add_child(_lbl(tip, 12, Color(0.76, 0.84, 0.92), true))
	_body.add_child(_head("난이도"))
	var lv := GridContainer.new()
	lv.columns = 2
	lv.add_theme_constant_override("h_separation", 7)
	lv.add_theme_constant_override("v_separation", 7)
	_body.add_child(lv)
	for k in GameModes.LEVELS.keys():
		var key: String = k
		var d: Dictionary = GameModes.LEVELS[k]
		var b := _choice(key == _level, d["color"], 92, func(): _level = key; _refill())
		_row_in(b, d["icon"], d["color"], d["name"], d["line"])
		lv.add_child(b)
	if not title:
		_body.add_child(_lbl("지금 도시는 저장하지 않으면 사라집니다.", 12, Color(1.0, 0.72, 0.40), true))
	var money: String = "무제한" if _level == "creative" else "₩" + SkylinesHUD._fmt_num(int(CitySimulation.START_MONEY * float(GameModes.LEVELS[_level]["money"])))
	_body.add_child(_big("도시 세우기 · 시작 자금 %s" % money, Color(0.07, 0.50, 0.34), _found))

func _found() -> void:
	var o := {"name": _name_edit.text.strip_edges(), "map": _map, "level": _level}
	close()
	found_requested.emit(o)

func fit_width() -> float:
	return minf(560.0, _vp().x - (46.0 + NAV_W + 60.0 if title else 28.0))

func _refill() -> void:
	_clear_body()
	match _page:
		"new": _fill_new()
		"daily": _fill_daily()
		"scenario": _fill_scenarios()

# --- the challenge of the day --------------------------------------------------------------------------------------
func _fill_daily() -> void:
	var d := GameModes.daily(GameModes.today())
	_card_title.text = d["name"]
	_body.add_child(_lbl("모두에게 같은 조건, 날마다 새로운 과제입니다. %s에서 %d일 안에 목표를 이루세요." % ["다 자란 도시" if d["base"] == "demo" else "빈 땅", int(d["days"])], 13, Color(0.84, 0.90, 0.96), true))
	_body.add_child(_head("오늘의 조건"))
	var tw := HBoxContainer.new()
	tw.add_theme_constant_override("separation", 8)
	_body.add_child(tw)
	for t in d["twists"]:
		var good: bool = t in ["visitors", "boom", "influx", "grants"]
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.add_theme_stylebox_override("panel", GoalsUI._box(Color(0.08, 0.20, 0.15) if good else Color(0.24, 0.13, 0.09), CityAdvisor.GREEN if good else CityAdvisor.AMBER, 1, 10, 10))
		var v := VBoxContainer.new()
		v.add_child(_lbl(GameModes.TWISTS[t]["name"], 16, CityAdvisor.GREEN if good else CityAdvisor.AMBER))
		v.add_child(_lbl(GameModes.TWISTS[t]["line"], 12, Color(0.86, 0.92, 0.98), true))
		p.add_child(v)
		tw.add_child(p)
	_body.add_child(_head("목표"))
	for g in d["goals"]:
		_body.add_child(_lbl("○  " + str(g["label"]), 14))
	_body.add_child(_head("별점"))
	_body.add_child(_lbl("★ 목표 달성   ★★ %d일 안에   ★★★ %d일 안에" % [int(float(d["days"]) * 0.88), int(float(d["days"]) * 0.70)], 13, GoalsUI.GOLD))
	var best := GameModes.daily_best(d["date"])
	var run := GameModes.streak(d["date"])
	_body.add_child(_lbl("%s%s" % ["아직 도전하지 않았습니다" if best.is_empty() else "오늘 기록  %s  %d일" % [ScenarioRecords.stars_text(int(best["stars"])), int(best["days"])],
		"   ·   %d일 연속 성공 중" % run if run > 1 else ""], 13, Color(0.84, 0.90, 0.96)))
	if not title:
		_body.add_child(_lbl("지금 도시는 저장하지 않으면 사라집니다.", 12, Color(1.0, 0.72, 0.40), true))
	_body.add_child(_big("도전 시작", Color(0.62, 0.38, 0.05), func(): close(); hud.scenario_requested.emit("daily")))

# --- scenarios ---------------------------------------------------------------------------------------------------
func _fill_scenarios() -> void:
	_card_title.text = "시나리오"
	for sc in CitySimulation.SCENARIOS:
		var sid: String = sc["id"]
		var rec := ScenarioRecords.best(sid)
		var b := _choice(false, Color(1.0, 0.56, 0.52), 82, func(): close(); hud.scenario_requested.emit(sid))
		_row_in(b, {"newtown": "crane", "monsoon": "water", "dust": "pollution", "birth": "happy", "renewal": "city"}.get(sid, "trophy"), Color(1.0, 0.66, 0.60),
			"%s · %d개월" % [sc["name"], int(sc["days"]) / CitySimulation.DAYS_PER_MONTH], sc["brief"], "미도전" if rec.is_empty() else "%s %d일" % [ScenarioRecords.stars_text(int(rec["stars"])), int(rec["days"])])
		_body.add_child(b)

# ---------------------------------------------------------------------------------------------------------------
# Opening and closing
# ---------------------------------------------------------------------------------------------------------------
func show_title(running: bool = false) -> void:
	title = true
	_look_btn.text = "지금 도시로 돌아가기" if running else "예시 도시 둘러보기"
	_dim.visible = false
	_nav.visible = true
	_shade.visible = true
	_notice.visible = false
	_page = ""
	_card.visible = false
	var newest := SaveSystem.latest()
	_slot = str(newest.get("slot", ""))
	continue_btn.visible = _slot != ""
	if continue_btn.visible:
		_continue_sub.text = "%s · 인구 %s명 · %s" % [newest.get("city", "?"), SkylinesHUD._fmt_num(int(newest.get("population", 0))), hud.saved_at_text(int(newest["saved_at"]))]
	var d := GameModes.daily(GameModes.today())
	var best := GameModes.daily_best(d["date"])
	_daily_sub.text = " + ".join(d["twist_names"]) + ("  ·  " + ScenarioRecords.stars_text(int(best["stars"])) if not best.is_empty() else "")
	var got := 0
	for sc in CitySimulation.SCENARIOS:
		got += int(ScenarioRecords.best(sc["id"]).get("stars", 0))
	_sc_sub.text = "과제 %d개 · 모은 별 %d / %d" % [CitySimulation.SCENARIOS.size(), got, CitySimulation.SCENARIOS.size() * 3]
	_foot.text = "%s   ·   업적 %d / %d" % [GameVersion.display(), CityAwards.trophies().size(), CityAwards.LIST.size()]
	_shot = 0
	_shot_t = 0.0
	hud._root.visible = false
	root.visible = true
	fit(_vp())
	opened.emit()
	_first_shot = true

# Only the card, over the city that is being played (from the menu)
func open_page(p: String) -> void:
	title = false
	_dim.visible = true
	_nav.visible = false
	_shade.visible = false
	_cut.color.a = 0.0
	_page = ""
	root.visible = true
	show_page(p)

func notice(text: String) -> void:
	_notice.text = text
	_notice.visible = text != ""

# Esc: first the card, then the window (the title screen itself stays)
func back() -> void:
	if not title:
		close()
	elif _card.visible:
		_card.visible = false
		_page = ""

func close() -> void:
	if not root.visible:
		return
	root.visible = false
	_card.visible = false
	hud._root.visible = true
	title = false
	closed.emit()

# ---------------------------------------------------------------------------------------------------------------
# The camera wanders around the city while the title is up
# ---------------------------------------------------------------------------------------------------------------
var _first_shot := true
var still := false                # screenshots: the camera holds its place

func tick(dt: float, cam: SkylinesCamera) -> void:
	if not title or not root.visible:
		return
	var s: Array = SHOTS[_shot]
	if _first_shot:
		_first_shot = false
		_cut.color.a = 1.0
		_place(cam, s)
	if still:
		_cut.color.a = 0.0
		return
	_shot_t += minf(dt, 0.1)
	cam.yaw_deg += float(s[4]) * minf(dt, 0.1)
	cam._cur_yaw = cam.yaw_deg
	_cut.color.a = clampf(maxf(1.0 - _shot_t / 0.9, 1.0 - (SHOT_SECS - _shot_t) / 0.7), 0.0, 1.0)
	if _shot_t >= SHOT_SECS:
		_shot_t = 0.0
		_shot = (_shot + 1) % SHOTS.size()
		_place(cam, SHOTS[_shot])

func _place(cam: SkylinesCamera, s: Array) -> void:
	cam.target = center + (s[0] as Vector3)
	cam.yaw_deg = s[1]
	cam.pitch_deg = s[2]
	cam.distance = s[3]
	cam.shift = float(s[5])
	cam.snap_immediately()
