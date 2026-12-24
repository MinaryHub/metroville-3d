class_name AlertLayer
extends Control

# Warnings over the city, drawn flat on the screen above the 3D picture: sharp at every graphics level and only a
# handful of draw calls. Close by every building has its own badge; from afar one badge stands for a neighbourhood and
# says how many houses it speaks for. A badge that is clicked opens a card with the cause and the cure (CityAlerts).

signal go_requested(go: Dictionary)          # see CityAdvisor

const TEX := 96                              # pixels of one badge in the sheet
const LOOK_MS := 900                         # rest between two looks round the city

var hud: SkylinesHUD
var sim: CitySimulation
var cam: SkylinesCamera
var renderer: CityRenderer
var radius := 15.0
# the look round the city, a few hundred buildings per frame
var _scan: Array = []
var _scan_i := -1
var _next: Array = []
var _next_sig := 0
var _next_look := 0
var _list: Array = []                        # [kind, pos, bid] of the last complete look
var _sig := -1
# groups on the ground, badges on the screen
var _groups: Array = []
var _level := -99                            # step of the raster, see _cell()
var _regroup := true
var _near := Vector3.INF                     # where the camera looked when single badges were chosen
var _shown: Array = []                       # {"kind", "pos", "n", "ids", "home" and "at" (where it belongs and stands on the screen)}
var _xf := Transform3D()
var _hover := -1
# the sheet of badges is painted once, beside the game
static var _sheet: ImageTexture
static var _painted: Image
static var _task := -1
# the card
var card: PanelContainer
var _card_kind := ""
var _card_ids: Array = []
var _card_src: Array = []
var _card_pos := Vector3.INF
var _card_box: VBoxContainer
var _card_sig := ""

func setup(h: SkylinesHUD, s: CitySimulation, c: SkylinesCamera, r: CityRenderer) -> void:
	hud = h
	sim = s
	cam = c
	renderer = r
	name = "Alerts"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	radius = 20.0 if hud.compact else 15.0
	hud._root.add_child(self)
	hud._root.move_child(self, 0)
	sim.world_changed.connect(func(): _list.clear(); _groups.clear(); _shown.clear(); _scan_i = -1; _next_look = 0; _sig = -1; close(); queue_redraw())
	sim.building_removed.connect(func(_bid): _next_look = mini(_next_look, Time.get_ticks_msec() + 150))
	if _task < 0 and _sheet == null:
		_task = WorkerThreadPool.add_task(func(): _painted = _paint())
	_build_card()

static func _paint() -> Image:
	var kinds := CityAlerts.KINDS.keys()
	var img := Image.create(TEX * kinds.size(), TEX, false, Image.FORMAT_RGBA8)
	for i in range(kinds.size()):
		var one := UiIcons.make_problem_icon(kinds[i], TEX)
		one.clear_mipmaps()
		img.blit_rect(one, Rect2i(0, 0, TEX, TEX), Vector2i(TEX * i, 0))
	img.generate_mipmaps()
	return img

func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

# ---------------------------------------------------------------------------
# Looking round
# ---------------------------------------------------------------------------
func _process(_dt: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_sheet = ImageTexture.create_from_image(_painted)
		_painted = null
		queue_redraw()
	if sim == null:
		return
	var on: bool = renderer.icons_root.visible and not hud.council.start_screen.visible
	if visible != on:
		visible = on
		if not on:
			close()
	if not on:
		return
	look(maxi(150, sim.buildings.size() / 14))
	place()
	var h := -1
	if not hud._touch_ui and not _shown.is_empty():
		var m := get_viewport().get_mouse_position()
		if not hud.is_pointer_over_ui(m):
			h = _at(m)
	if h != _hover:
		_hover = h
		queue_redraw()
	if card.visible:
		_tend_card()

# Goes on with the look round the city by so many buildings
func look(n: int) -> void:
	var now := Time.get_ticks_msec()
	if _scan_i < 0:
		if now < _next_look:
			return
		_scan = sim.buildings.duplicate()      # (buildings may come and go meanwhile)
		_scan_i = 0
		_next = []
		_next_sig = 7
	var end := mini(_scan.size(), _scan_i + n)
	for i in range(_scan_i, end):
		var b: Dictionary = _scan[i]
		var k := CityAlerts.kind_of(b)
		if k != "":
			var p: Vector3 = b["pos"]
			_next.append([k, Vector3(p.x, p.y + float(b["h"]) + 5.0, p.z), int(b["id"])])
			_next_sig = hash([_next_sig, int(b["id"]), k])
	_scan_i = end
	if end >= _scan.size():
		_scan_i = -1
		_scan = []
		_next_look = now + LOOK_MS
		if _next_sig != _sig:
			_sig = _next_sig
			_list = _next
			_regroup = true

# Metres on the ground that a badge covers, in steps of two; 0: every house for itself
static func cell_for(level: int) -> float:
	return 0.0 if level <= 0 else 14.0 * pow(2.0, float(level))

func _pick_level() -> void:
	var h := maxf(1.0, get_viewport_rect().size.y)
	var m_per_px := 2.0 * cam.distance * tan(deg_to_rad(cam.fov * 0.5)) / h
	var want := log(maxf(0.01, m_per_px * radius * 4.2) / 14.0) / log(2.0)
	if absf(want - float(_level)) > 0.68:      # (no flicker between two steps)
		_level = maxi(0, int(round(want)))
		_regroup = true

# Badges on the screen: once per frame while anything moves
func place(force: bool = false) -> void:
	_pick_level()
	if _level == 0 and Vector2(cam.target.x - _near.x, cam.target.z - _near.z).length() > 180.0:
		_regroup = true
	if _regroup:
		_regroup = false
		var src := _list
		if _level == 0:
			_near = cam.target
			var r := maxf(500.0, cam.distance * 3.0)
			src = _list.filter(func(e): return absf(e[1].x - _near.x) < r and absf(e[1].z - _near.z) < r)
		_groups = CityAlerts.group(src, cell_for(_level))
		force = true
	var xf := cam.global_transform
	if not force and xf.is_equal_approx(_xf):
		return
	_xf = xf
	var had := _shown.size()
	_shown = []
	if not _groups.is_empty():
		_merge(xf)
	if had + _shown.size() > 0:
		queue_redraw()

# Badges of one trouble that would touch on the screen become one; different ones stand close together
const ASIDE := [Vector2(0, 0), Vector2(2.05, 0), Vector2(-2.05, 0), Vector2(1.03, 1.8), Vector2(-1.03, 1.8), Vector2(1.03, -1.8), Vector2(-1.03, -1.8),
	Vector2(4.1, 0), Vector2(-4.1, 0), Vector2(3.08, 1.8), Vector2(-3.08, 1.8), Vector2(3.08, -1.8), Vector2(-3.08, -1.8), Vector2(0, 3.6), Vector2(0, -3.6)]
func _merge(xf: Transform3D) -> void:
	var box := Rect2(Vector2.ZERO, size).grow(radius)
	var step := radius * 2.4
	var taken := {}                  # square of the screen -> badges
	var fwd := -xf.basis.z
	var far_lim := cam.far * 0.9
	for g in _groups:
		var p: Vector3 = g["pos"]
		var depth := (p - xf.origin).dot(fwd)
		if depth < 2.0 or depth > far_lim:
			continue
		var home := cam.unproject_position(p)
		if not box.has_point(home):
			continue
		var same := {}
		for q in _around(taken, home, step):
			if same.is_empty() and q["kind"] == g["kind"] and (q["home"] as Vector2).distance_to(home) < step:
				same = q
		if not same.is_empty():
			same["n"] = int(same["n"]) + int(g["n"])
			same["more"].append(g["ids"])
			continue
		var at := home
		for o in ASIDE:                        # its own place, or the nearest free one round it
			var free := true
			for q in _around(taken, home + o * radius, step):
				if (q["at"] as Vector2).distance_to(home + o * radius) < radius * 1.8:
					free = false
					break
			if free:
				at = home + o * radius
				break
		var s := {"kind": g["kind"], "pos": p, "n": g["n"], "ids": g["ids"], "more": [], "home": home, "at": at}
		for e in ([home] if at == home else [home, at]):
			var key := Vector2i(int(floor(e.x / step)), int(floor(e.y / step)))
			if not taken.has(key):
				taken[key] = []
			(taken[key] as Array).append(s)
		_shown.append(s)

static func _around(taken: Dictionary, at: Vector2, step: float) -> Array:
	var cx := int(floor(at.x / step))
	var cy := int(floor(at.y / step))
	var out: Array = []
	for ox in range(-1, 2):
		for oy in range(-1, 2):
			var c: Array = taken.get(Vector2i(cx + ox, cy + oy), [])
			if not c.is_empty():
				out.append_array(c)
	return out

# ---------------------------------------------------------------------------
# Drawing: all badges, then all plates, then all figures (three batches)
# ---------------------------------------------------------------------------
static var _plate: StyleBoxFlat
static var _tag: StyleBoxFlat

func _size_of(s: Dictionary) -> float:
	return radius * (1.0 + minf(0.45, 0.09 * log(float(s["n"])) / log(2.0)))

func _draw() -> void:
	if _shown.is_empty() and not card.visible:
		return
	if _plate == null:
		_plate = StyleBoxFlat.new()
		_plate.bg_color = Color(0.06, 0.09, 0.14, 0.95)
		_plate.border_color = Color(1, 1, 1, 0.85)
		_plate.set_border_width_all(1)
		_plate.set_corner_radius_all(8)
		_tag = _plate.duplicate()
		_tag.border_color = Color(0.5, 0.75, 0.95, 0.5)
	var f := get_theme_default_font()
	var px := 15 if hud.compact else 12
	if card.visible and _card_pos != Vector3.INF:
		_draw_sources()
	var kinds := CityAlerts.KINDS.keys()
	for i in range(_shown.size()):
		var s: Dictionary = _shown[i]
		var r := _size_of(s) * (1.14 if i == _hover else 1.0)
		var at: Vector2 = s["at"]
		if _sheet != null:
			draw_texture_rect_region(_sheet, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), Rect2(TEX * kinds.find(s["kind"]), 0, TEX, TEX))
		else:
			draw_circle(at, r, CityAlerts.KINDS[s["kind"]][1])
	var marks: Array = []
	for i in range(_shown.size()):
		var s: Dictionary = _shown[i]
		if int(s["n"]) < 2 and i != _hover:
			continue
		var r := _size_of(s)
		var txt := str(s["n"]) if i != _hover else "%s %d동" % [CityAlerts.KINDS[s["kind"]][0], int(s["n"])]
		var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var at: Vector2 = (s["at"] as Vector2) + (Vector2(r * 0.45, -r * 1.25) if i != _hover else Vector2(-w * 0.5 - 7.0, -r * 1.2 - float(px) - 12.0))
		draw_style_box(_plate if i != _hover else _tag, Rect2(at, Vector2(w + (10.0 if i != _hover else 14.0), float(px) + 6.0)))
		marks.append([at + Vector2(5.0 if i != _hover else 7.0, float(px) + 1.0), txt])
	for m in marks:
		draw_string(f, m[0], m[1], HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color.WHITE)

# The factories the open card speaks of, tied to the badge
func _draw_sources() -> void:
	if cam.is_position_behind(_card_pos):
		return
	var a := cam.unproject_position(_card_pos)
	var col: Color = CityAlerts.KINDS[_card_kind][1]
	for id in _card_src.slice(0, 60):
		var b := sim.get_building(int(id))
		if b.is_empty():
			continue
		var p: Vector3 = b["pos"] + Vector3(0, float(b["h"]) * 0.6, 0)
		if cam.is_position_behind(p):
			continue
		var q := cam.unproject_position(p)
		draw_line(a, q, Color(col.r, col.g, col.b, 0.55), 2.0, true)
		draw_arc(q, radius * 0.8, 0, TAU, 24, Color(1.0, 0.74, 0.30), 2.5, true)

func _at(p: Vector2) -> int:
	var best := -1
	var bd := radius * (1.7 if hud._touch_ui else 1.25)
	for i in range(_shown.size()):
		var d := (_shown[i]["at"] as Vector2).distance_to(p)
		if d < bd:
			bd = d
			best = i
	return best

# A click or tap on the map: true when it hit a badge
func tap(p: Vector2) -> bool:
	if not visible:
		return false
	var i := _at(p)
	if i < 0:
		return false
	var s: Dictionary = _shown[i]
	var ids: Array = (s["ids"] as Array).duplicate()
	for m in s["more"]:
		ids.append_array(m)
	hud.ui_clicked.emit()
	hud.close_inspector()
	open(s["kind"], ids, s["pos"])
	return true

# ---------------------------------------------------------------------------
# The card
# ---------------------------------------------------------------------------
func _build_card() -> void:
	card = hud._panel(Color(0.045, 0.07, 0.115, 0.97), 14, 12)
	card.visible = false
	card.z_index = 34
	hud._root.add_child(hud._reg(card))
	_card_box = VBoxContainer.new()
	_card_box.add_theme_constant_override("separation", 8)
	card.add_child(_card_box)

func open(kind: String, ids: Array, pos: Vector3) -> void:
	_card_kind = kind
	_card_ids = ids
	_card_pos = pos
	_card_sig = ""
	card.visible = true
	_tend_card()
	queue_redraw()

# The card for one building, with its neighbours that suffer from the same
func open_for(b: Dictionary) -> void:
	var kind := CityAlerts.kind_of(b)
	if kind == "":
		return
	var ids: Array = [int(b["id"])]
	for g in CityAlerts.group(_list.filter(func(e): return e[0] == kind), 180.0):
		if (g["ids"] as Array).has(int(b["id"])):
			ids = g["ids"]
	open(kind, ids, b["pos"] + Vector3(0, float(b["h"]) + 5.0, 0))

# All houses of the city with one trouble (from the advice card)
func open_kind(kind: String) -> Vector3:
	var gs := CityAlerts.group(_list.filter(func(e): return e[0] == kind), 180.0)
	if gs.is_empty():
		return Vector3.INF
	open(kind, gs[0]["ids"], gs[0]["pos"])
	return gs[0]["pos"]

func close() -> void:
	if card != null and card.visible:
		card.visible = false
		_card_src = []
		queue_redraw()

func _tend_card() -> void:
	if hud._has_blocking_panel_open():
		close()
		return
	var sig := "%d|%d" % [_sig, int(sim.state["treasury"]) / 500]
	if sig != _card_sig:
		_card_sig = sig
		_fill_card()
	_put_card()

func _fill_card() -> void:
	var e := CityAlerts.explain(sim, _card_kind, _card_ids)
	if int(e["n"]) == 0:
		close()
		hud.toast("해결되었습니다 · %s" % CityAlerts.KINDS[_card_kind][0])
		return
	_card_src = e.get("src", [])
	for c in _card_box.get_children():
		_card_box.remove_child(c)
		c.queue_free()
	var wide := 340.0 if not hud.compact else minf(560.0, get_viewport_rect().size.x - 60.0)
	var up := 4 if hud.compact else 0
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 9)
	_card_box.add_child(head)
	if _sheet != null:
		var t := AtlasTexture.new()
		t.atlas = _sheet
		t.region = Rect2(TEX * CityAlerts.KINDS.keys().find(_card_kind), 0, TEX, TEX)
		var pic := TextureRect.new()
		pic.texture = t
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = Vector2(30, 30)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(pic)
	var title := hud._label(e["title"], 16 + up)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var x := hud._icon_btn("close", Vector2(32, 32) if not hud.compact else Vector2(42, 42), "닫기")
	x.pressed.connect(close)
	head.add_child(x)
	for l in e["lines"]:
		var t := hud._label(l, 13 + up, Color(0.86, 0.92, 0.98))
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size.x = wide
		_card_box.add_child(t)
	for a in e["acts"]:
		var b := Button.new()
		b.text = a["text"]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(wide, 42 if not hud.compact else 50)
		b.add_theme_font_size_override("font_size", 14 + up)
		hud._style_btn(b, Color(0.08, 0.48, 0.32) if a.get("main", false) else SkylinesHUD.BTN_BG, 9)
		if int(a.get("cost", 0)) > int(sim.state["treasury"]):
			b.disabled = true
			b.text += "  (자금 부족)"
		b.pressed.connect(_do.bind(a))
		_card_box.add_child(b)
	card.reset_size()

func _do(a: Dictionary) -> void:
	hud.ui_clicked.emit()
	if a.has("go"):
		close()
		go_requested.emit(a["go"])
		return
	var err := CityAlerts.act(sim, a)
	if err != "":
		hud.toast(err)
		return
	_next_look = 0
	hud.refresh_telemetry(sim)
	if a["do"] == "filter":
		hud.toast("공장 %d곳에 저감장치를 달았습니다. 곧 매연이 걷힙니다." % (a["ids"] as Array).size())
		close()

# Beside its badge, never over the edge; on a phone at the bottom
func _put_card() -> void:
	var vp := get_viewport_rect().size
	var sz := card.size
	if hud.compact:
		card.position = Vector2((vp.x - sz.x) * 0.5, vp.y - sz.y - 14.0)
		return
	var at := cam.unproject_position(_card_pos) if not cam.is_position_behind(_card_pos) else vp * 0.5
	var p := at + Vector2(radius + 16.0, -sz.y * 0.5)
	if p.x + sz.x > vp.x - 12.0:
		p.x = at.x - radius - 16.0 - sz.x
	card.position = Vector2(clampf(p.x, 12.0, maxf(12.0, vp.x - sz.x - 12.0)), clampf(p.y, 86.0, maxf(86.0, vp.y - sz.y - 110.0)))
