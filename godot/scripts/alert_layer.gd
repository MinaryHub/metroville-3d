class_name AlertLayer
extends Control

# Warnings over the city, drawn flat on the screen above the 3D picture: sharp at every graphics level and only a
# handful of draw calls. Close by every building has its own badge; from afar one badge stands for a neighbourhood and
# says how many houses it speaks for. A badge that is clicked opens a card with the cause and the cure (CityAlerts).

signal go_requested(go: Dictionary)          # see CityAdvisor

const TEX := 96                              # pixels of one badge in the sheet
const LOOK_MS := 900                         # rest between two looks round the city
const LOOK_USEC := 1200                      # of a frame spent on looking
const AT_ONCE := 300                         # so many troubled houses are put in groups on the spot, more on another thread
const SQUARE := 1024.0                       # the groups by squares, to pass over those out of sight
const CROWD := 48                            # more badges than this on the screen: larger groups

var hud: SkylinesHUD
var sim: CitySimulation
var cam: SkylinesCamera
var renderer: CityRenderer
var radius := 15.0
# the look round the city, a few hundred or thousand buildings per frame
var _scan: Array = []
var _scan_i := -1
var _next: Array = []
var _next_sigs := {}
var _next_look := 0
var _list: Array = []                        # [kind, pos, bid] of the last complete look
var _sigs := {}                              # kind -> number that changes with the houses that have this trouble
# groups on the ground, badges on the screen
var _groups: Array = []
var _squares := {}                           # square -> numbers in _groups
var _work := -1                              # the thread that is grouping, and what it hands over
var _made: Array = []
var _bin := -1                               # the thread that throws things away
var _old: Array = []                         # what waits for it
var _coarser := 0                            # steps added to _level because of a crowd,
var _crowd := [Vector3.INF, 0]               # where that was, and how many houses were in trouble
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
var _card_title: Label
var _card_lines: Array[Label] = []
var _card_btns: Array[Button] = []
var _card_acts: Array = []                   # what the buttons do
var _card_form: Array = []                   # number of lines, kinds of buttons: new controls only when this changes
var _card_sig := []                          # houses and pollution maps when it was written,
var _card_due := 0                           # and when it may be written again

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
	sim.world_changed.connect(func():
		_stop_work()
		_list = []
		_groups = []
		_squares = {}
		_shown = []
		_coarser = 0
		_scan_i = -1
		_next_look = 0
		_sigs = {}
		close()
		queue_redraw())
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
	_stop_work()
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
	look()
	place()
	_empty_bin()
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

# Goes on with the look round the city, for a little while of this frame (usec 0: to the end)
func look(usec: int = LOOK_USEC) -> void:
	var t0 := Time.get_ticks_usec()
	var now := Time.get_ticks_msec()
	if _scan_i < 0:
		if now < _next_look:
			return
		_scan = sim.buildings.duplicate()      # (buildings may come and go meanwhile)
		_scan_i = 0
		_next = []
		_next_sigs = {}
	var end := _scan.size()
	while _scan_i < end:
		var b: Dictionary = _scan[_scan_i]
		_scan_i += 1
		var probs = b.get("problems")      # (nearly every building is fine: those have to be passed over quickly)
		if b["status"] != "active" or not b["has_power"] or not b["has_water"] or (probs != null and not probs.is_empty()):
			var k := CityAlerts.kind_of(b)
			if k != "":
				var p: Vector3 = b["pos"]
				_next.append([k, Vector3(p.x, p.y + float(b["h"]) + 5.0, p.z), int(b["id"])])
				_next_sigs[k] = hash([_next_sigs.get(k, 7), int(b["id"])])
		if usec > 0 and _scan_i % 32 == 0 and Time.get_ticks_usec() - t0 > usec:
			break
	if _scan_i >= end:
		_scan_i = -1
		_scan = []
		_next_look = now + LOOK_MS
		if _next_sigs != _sigs:
			_sigs = _next_sigs
			_drop(_list)
			_list = _next
			_regroup = true

# Metres on the ground that a badge covers, in steps of two; 0: every house for itself
static func cell_for(level: int) -> float:
	return 0.0 if level <= 0 else 14.0 * pow(2.0, float(level))

func _pick_level() -> void:
	var h := maxf(1.0, get_viewport_rect().size.y)
	var m_per_px := 2.0 * cam.distance * tan(deg_to_rad(cam.fov * 0.5)) / h
	var want := maxf(0.0, log(maxf(0.01, m_per_px * radius * 4.2) / 14.0) / log(2.0))
	if absf(want - float(_level)) > 0.68:      # (no flicker between two steps)
		_level = maxi(0, int(round(want)))
		_regroup = true

# Badges on the screen: once per frame while anything moves
func place(force: bool = false) -> void:
	_pick_level()
	var lv := _level + _coarser
	if lv == 0 and Vector2(cam.target.x - _near.x, cam.target.z - _near.z).length() > 180.0:
		_regroup = true
	if _work >= 0 and WorkerThreadPool.is_task_completed(_work):
		WorkerThreadPool.wait_for_task_completion(_work)
		_work = -1
		_take(_made)
		force = true
	if _regroup and _work < 0:
		_regroup = false
		_near = cam.target
		var src := _list
		var cell := cell_for(lv)
		var from := _near
		var r := maxf(500.0, cam.distance * 3.0) if lv == 0 else INF
		if src.size() <= AT_ONCE:
			_take(_sort_out(src, cell, from, r))
			force = true
		else:                          # (the old badges stay until the new ones are ready)
			_work = WorkerThreadPool.add_task(func(): _made = _sort_out(src, cell, from, r))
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
	if _work < 0 and not _regroup:
		if _shown.size() > CROWD and _coarser < 4:
			_coarser += 1
			_crowd = [xf.origin, _list.size()]
			_regroup = true
		elif _coarser > 0 and _shown.size() < CROWD / 6 and (_list.size() < int(_crowd[1]) * 0.6 or (_crowd[0] as Vector3).distance_to(xf.origin) > cam.distance * 0.2):
			_coarser -= 1          # (not where it was too crowded a moment ago)
			_regroup = true

# [groups, their numbers by square]; may run on another thread
static func _sort_out(src: Array, cell: float, from: Vector3, r: float) -> Array:
	if r < INF:
		src = src.filter(func(e): return absf(e[1].x - from.x) < r and absf(e[1].z - from.z) < r)
	var gs := CityAlerts.group(src, cell)
	var by := {}
	for i in range(gs.size()):
		var p: Vector3 = gs[i]["pos"]
		var k := Vector2i(int(floor(p.x / SQUARE)), int(floor(p.z / SQUARE)))
		if not by.has(k):
			by[k] = []
		(by[k] as Array).append(i)
	return [gs, by]

func _take(made: Array) -> void:
	_drop(_groups)
	_groups = made[0]
	_squares = made[1]

# Thousands of little arrays: even throwing them away would hold up a frame. (_empty_bin sees to it when nobody reads
# them any more: the thread that groups holds on to the list it was given.)
func _drop(old: Array) -> void:
	if old.size() >= 600:
		_old.append(old)

func _empty_bin() -> void:
	if _bin >= 0:
		if not WorkerThreadPool.is_task_completed(_bin):
			return
		WorkerThreadPool.wait_for_task_completion(_bin)
		_bin = -1
	if _work < 0 and not _old.is_empty():
		var out := _old
		_old = []
		_bin = WorkerThreadPool.add_task(func():
			for a in out:
				(a as Array).clear())

func _stop_work() -> void:
	for id in [_work, _bin]:
		if id >= 0:
			WorkerThreadPool.wait_for_task_completion(id)
	_work = -1
	_bin = -1

# Numbers of the groups that may be on the screen, the largest first
func _in_sight() -> PackedInt32Array:
	var out := PackedInt32Array()
	if _squares.size() <= 2:
		for k in _squares:
			out.append_array(PackedInt32Array(_squares[k]))
	else:
		var planes := cam.get_frustum()
		for k in _squares:
			var c := Vector3((float(k.x) + 0.5) * SQUARE, 100.0, (float(k.y) + 0.5) * SQUARE)
			var gone := false
			for pl in planes:
				if (pl as Plane).distance_to(c) > SQUARE * 0.71 + 400.0:
					gone = true
					break
			if not gone:
				out.append_array(PackedInt32Array(_squares[k]))
	out.sort()
	return out

# Badges of one trouble that would touch on the screen become one; different ones stand close together
const ASIDE := [Vector2(0, 0), Vector2(2.05, 0), Vector2(-2.05, 0), Vector2(1.03, 1.8), Vector2(-1.03, 1.8), Vector2(1.03, -1.8), Vector2(-1.03, -1.8),
	Vector2(4.1, 0), Vector2(-4.1, 0), Vector2(3.08, 1.8), Vector2(-3.08, 1.8), Vector2(3.08, -1.8), Vector2(-3.08, -1.8), Vector2(0, 3.6), Vector2(0, -3.6)]
func _merge(xf: Transform3D) -> void:
	var box := Rect2(Vector2.ZERO, size).grow(radius)
	var step := radius * 2.4
	var taken := {}                  # square of the screen -> badges
	var fwd := -xf.basis.z
	var far_lim := cam.far * 0.9
	for gi in _in_sight():
		var g: Dictionary = _groups[gi]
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
	hud.alert_card = card
	hud._root.add_child(hud._reg(card))
	_card_box = VBoxContainer.new()
	_card_box.add_theme_constant_override("separation", 8)
	card.add_child(_card_box)

func open(kind: String, ids: Array, pos: Vector3) -> void:
	_card_kind = kind
	_card_ids = ids
	_card_pos = pos
	_card_form = []
	_card_due = 0
	_card_sig = []
	card.visible = true
	_tend_card()
	hud.goals.step_aside()
	queue_redraw()

# The card for one building, with its neighbours that suffer from the same
func open_for(b: Dictionary) -> void:
	var kind := CityAlerts.kind_of(b)
	if kind == "":
		return
	var ids: Array = [int(b["id"])]
	var at: Vector3 = b["pos"]
	for g in CityAlerts.group(_list.filter(func(e): return e[0] == kind and absf(e[1].x - at.x) < 500.0 and absf(e[1].z - at.z) < 500.0), 180.0):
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
	var held := _card_btns.any(func(b): return b.is_pressed())      # (nothing changes under the finger)
	if Time.get_ticks_msec() >= _card_due and not held:
		var sig := [_sigs.get(_card_kind, 0), sim.maps_version]
		if _card_kind != "pollution" or sig != _card_sig:
			_card_sig = sig
			_fill_card()
			if not card.visible:
				return
	if not held:
		for i in range(_card_btns.size()):
			var poor := int(_card_acts[i].get("cost", 0)) > int(sim.state["treasury"])
			var t: String = _card_acts[i]["text"] + ("  (자금 부족)" if poor else "")
			if _card_btns[i].text != t:
				_card_btns[i].text = t
			_card_btns[i].disabled = poor
	var need := card.get_combined_minimum_size()
	if card.size != need:
		card.size = need
	_put_card()

func _fill_card() -> void:
	var t0 := Time.get_ticks_usec()
	var e := CityAlerts.explain(sim, _card_kind, _card_ids)
	# (the filters of a metropolis take a while to work out: the longer, the less often)
	_card_due = Time.get_ticks_msec() + clampi((Time.get_ticks_usec() - t0) / 12, 700, 6000)
	if int(e["n"]) == 0:
		close()
		hud.toast("해결되었습니다 · %s" % CityAlerts.KINDS[_card_kind][0])
		return
	_card_src = e.get("src", [])
	_card_acts = e["acts"]
	var form := [(e["lines"] as Array).size()] + _card_acts.map(func(a): return bool(a.get("main", false)))
	if form != _card_form:
		_card_form = form
		_make_rows()
	_card_title.text = e["title"]
	for i in range(_card_lines.size()):
		_card_lines[i].text = e["lines"][i]

func _make_rows() -> void:
	for c in _card_box.get_children():
		_card_box.remove_child(c)
		c.queue_free()
	_card_lines.clear()
	_card_btns.clear()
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
	_card_title = hud._label("", 16 + up)
	_card_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_card_title)
	var x := hud._icon_btn("close", Vector2(32, 32) if not hud.compact else Vector2(42, 42), "닫기")
	x.pressed.connect(close)
	head.add_child(x)
	for i in range(int(_card_form[0])):
		var t := hud._label("", 13 + up, Color(0.86, 0.92, 0.98))
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size.x = wide
		_card_box.add_child(t)
		_card_lines.append(t)
	for i in range(_card_acts.size()):
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(wide, 42 if not hud.compact else 50)
		b.add_theme_font_size_override("font_size", 14 + up)
		hud._style_btn(b, Color(0.08, 0.48, 0.32) if _card_form[i + 1] else SkylinesHUD.BTN_BG, 9)
		b.pressed.connect(func(): _do(_card_acts[i]))
		_card_box.add_child(b)
		_card_btns.append(b)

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
	var y := clampf(at.y - sz.y * 0.5, 86.0, maxf(86.0, vp.y - sz.y - 110.0))
	var x := at.x + radius + 16.0
	var left := at.x - radius - 16.0 - sz.x
	var todo: Control = hud.goals.card      # (not over the list of things to do either, if there is room on the other side)
	if x + sz.x > vp.x - 12.0 or left >= 12.0 and todo.visible and y < todo.position.y + todo.size.y and x + sz.x > todo.position.x - 8.0:
		x = left
	card.position = Vector2(clampf(x, 12.0, maxf(12.0, vp.x - sz.x - 12.0)), y)
