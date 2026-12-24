class_name NewsFeed
extends RefCounted

# The news line between the buttons at the top (on phones: above the dock) and, behind its icon, the list of the
# latest news. Long news rolls through the line; a click takes the camera to where it happened.

const LOOK := {   # kind -> [icon, colour]
	"warn": ["info", Color(1.0, 0.62, 0.30)],
	"error": ["info", Color(1.0, 0.45, 0.42)],
	"milestone": ["star", Color(1.0, 0.82, 0.34)],
	"chirp": ["chat", Color(0.45, 0.80, 1.0)],
	"info": ["info", Color(0.45, 0.80, 1.0)],
}
const ROLL := 46.0            # px per second
const REST := 2.2             # seconds at either end

var hud: SkylinesHUD
var cc: CenterContainer
var btn: Button
var list: PanelContainer
var _ic: UiIcons
var _badge: Button
var _line: Label
var _rows: VBoxContainer
var _scroll: ScrollContainer
var _t := 0.0
var _text := ""
var _shown := ""              # what the list was made from
var _pos := Vector3.ZERO
var _bid := -1
var fresh := 0.0              # seconds the line stays up on a phone

func build(h: SkylinesHUD) -> void:
	hud = h
	var compact: bool = hud.compact
	cc = CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_BOTTOM_WIDE if compact else Control.PRESET_TOP_WIDE)
	cc.offset_top = -136.0 if compact else 12.0
	cc.offset_bottom = -98.0 if compact else 62.0
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud._root.add_child(cc)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(hb)
	var tall := 38.0 if compact else 44.0
	_badge = hud._icon_btn("info", Vector2(tall, tall), "지난 소식 보기", Color(0.07, 0.12, 0.19, 0.95))
	_ic = _badge.get_child(0)
	_badge.pressed.connect(toggle)
	hb.add_child(hud._reg(_badge))
	btn = Button.new()
	btn.custom_minimum_size = Vector2(500, tall)
	btn.focus_mode = Control.FOCUS_NONE
	btn.tooltip_text = "누르면 그곳으로 이동합니다"
	btn.clip_contents = true
	hud._style_btn(btn, Color(0.07, 0.12, 0.19, 0.90), 10)
	btn.pressed.connect(func(): hud.event_clicked.emit(_pos, _bid))
	hb.add_child(hud._reg(btn))
	_line = hud._label("", 14, Color(0.92, 0.96, 1.0))
	_line.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	btn.add_child(_line)

	list = hud._panel()
	list.visible = false
	list.set_anchors_preset(Control.PRESET_CENTER_BOTTOM if compact else Control.PRESET_CENTER_TOP)
	list.grow_horizontal = Control.GROW_DIRECTION_BOTH
	if compact:
		list.grow_vertical = Control.GROW_DIRECTION_BEGIN
	list.offset_top = -104.0 if compact else 68.0
	list.offset_bottom = list.offset_top
	hud.add_side_panel(list)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	list.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var tl := hud._label("지난 소식", 15, Color(0.70, 0.88, 1.0))
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tl)
	var x := hud._icon_btn("bulldoze", Vector2(36, 36) if compact else Vector2(26, 26), "닫기", Color(0.5, 0.16, 0.18))
	x.pressed.connect(func(): list.visible = false)
	head.add_child(x)
	_scroll = ScrollContainer.new()
	_scroll.scroll_deadzone = 12
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size = Vector2(500, 300 if compact else 420)
	vb.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 5)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_rows)

func toggle() -> void:
	hud._toggle_panel(list)
	if list.visible:
		hud.clear_toasts()
		_shown = ""
		_fill()

# Is this news in plain sight already? (then it need not pop up over the list as well)
func on_list(text: String) -> bool:
	return list.visible and hud._sim != null and not hud._sim.news.is_empty() and str(hud._sim.news[0]["text"]) == text

# The latest news, from the once-a-second refresh of the figures
func refresh(sim: CitySimulation) -> void:
	if sim.news.is_empty():
		return
	var n: Dictionary = sim.news[0]
	_pos = n["pos"]
	_bid = int(n["bid"])
	if _text != str(n["text"]):
		_text = str(n["text"])
		fresh = 9.0
		_t = 0.0
		_line.text = _text
		var look: Array = LOOK.get(str(n["kind"]), LOOK["info"])
		_ic.set_icon(look[0], look[1])
		_line.add_theme_color_override("font_color", Color(0.93, 0.96, 1.0).lerp(look[1], 0.35 if str(n["kind"]) in ["warn", "milestone"] else 0.0))
	if list.visible:
		_fill()

func set_width(w: float) -> void:
	btn.custom_minimum_size.x = w

# Rolls a line that does not fit from its beginning to its end and back
func tick(delta: float) -> void:
	fresh -= delta
	if not btn.is_visible_in_tree():
		return
	_t += delta
	var pad := 12.0
	var over := _line.get_combined_minimum_size().x + pad * 2.0 - btn.size.x
	var x := pad
	if over > 1.0:
		var go := over / ROLL
		var at := fmod(_t, REST * 2.0 + go + 0.5)
		if at > REST:
			x = pad - minf(at - REST, go) * ROLL
		if at > REST * 2.0 + go:
			x = lerpf(x, pad, smoothstep(0.0, 1.0, (at - REST * 2.0 - go) / 0.5))
	_line.position.x = x

func _fill() -> void:
	var sim: CitySimulation = hud._sim
	if sim == null or sim.news.is_empty():
		return
	var sig := "%d|%s" % [sim.news.size(), str(sim.news[0]["text"])]
	if sig == _shown:
		return
	_shown = sig
	for c in _rows.get_children():
		c.queue_free()
	for n in sim.news:
		_rows.add_child(_row(n, int(sim.state["day"])))

func _row(n: Dictionary, today: int) -> Button:
	var look: Array = LOOK.get(str(n["kind"]), LOOK["info"])
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = "그곳으로 이동"
	hud._style_btn(b, Color(0.10, 0.15, 0.22, 0.9), 8)
	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 10; hb.offset_right = -10
	hb.add_theme_constant_override("separation", 10)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hb)
	var ic := UiIcons.new()
	ic.custom_minimum_size = Vector2(20, 20)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.set_icon(look[0], look[1])
	hb.add_child(ic)
	var l := hud._label(str(n["text"]), 15 if hud.compact else 13, Color(0.92, 0.95, 1.0))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(l)
	var ago := today - int(n["day"])
	var d := hud._label("오늘" if ago <= 0 else "%d일 전" % ago, 13 if hud.compact else 11, Color(0.62, 0.72, 0.82))
	d.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(d)
	# two lines of text for the longer ones
	var wide := ThemeDB.fallback_font.get_string_size(str(n["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15 if hud.compact else 13).x
	var lines := clampi(int(ceil(wide / 370.0)), 1, 4)
	b.custom_minimum_size = Vector2(0, 20.0 + float(lines) * (21.0 if hud.compact else 18.0))
	b.pressed.connect(func():
		hud.ui_clicked.emit()
		hud.event_clicked.emit(n["pos"], int(n["bid"])))
	return b
