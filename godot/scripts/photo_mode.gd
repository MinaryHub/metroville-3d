class_name PhotoMode
extends CanvasLayer

# Photo mode (F8): the HUD steps aside and the city holds still. Hour, season, weather, lens and film are the
# photographer's; everything goes back to what it was afterwards. Pictures land in the Pictures folder.

const FILMS := [
	["plain", "원본", {}],
	["vivid", "선명", {"contrast": 1.12, "saturation": 1.28, "vignette": 0.18}],
	["film", "필름", {"contrast": 0.95, "saturation": 0.84, "lift": Color(0.015, 0.045, 0.06), "gain": Color(1.05, 1.0, 0.89), "vignette": 0.38, "grain": 0.055}],
	["warm", "노을빛", {"contrast": 1.05, "saturation": 1.12, "lift": Color(0.05, 0.0, 0.05), "gain": Color(1.12, 0.98, 0.80), "vignette": 0.25}],
	["cool", "새벽빛", {"contrast": 1.04, "saturation": 0.92, "lift": Color(0.0, 0.02, 0.09), "gain": Color(0.90, 1.0, 1.10), "vignette": 0.25}],
	["mono", "흑백", {"contrast": 1.20, "saturation": 0.0, "vignette": 0.42, "grain": 0.06}],
	["mini", "미니어처", {"contrast": 1.10, "saturation": 1.38, "tilt": 1.0, "vignette": 0.10}],
	["paint", "그림", {"contrast": 1.06, "saturation": 1.30, "paint": 1.0}],
]
const BASE := {"contrast": 1.0, "saturation": 1.0, "lift": Color(0, 0, 0), "gain": Color(1, 1, 1), "vignette": 0.0, "grain": 0.0, "tilt": 0.0, "paint": 0.0}
const RATIOS := [["화면 그대로", 0.0], ["16:9", 16.0 / 9.0], ["영화 2.4:1", 2.4], ["4:3", 4.0 / 3.0], ["1:1", 1.0], ["4:5", 0.8], ["9:16", 9.0 / 16.0]]
const SEASONS := [["지금", 0], ["봄꽃", 4], ["여름", 7], ["단풍", 10], ["눈 온 날", 1]]
const SKIES := ["지금", "맑음", "비", "흐림"]

var main: Node3D
var hud: SkylinesHUD
var cam: SkylinesCamera
var active := false
var flow := false                   # traffic and people keep moving
var film := "plain"
var taken := 0
var last_path := ""

var root: Control                   # the controls
var _film_rect: ColorRect
var _film_mat: ShaderMaterial
var _guide: Guide
var _flash: ColorRect
var _bar: PanelContainer
var _msg: Label
var _thumb: TextureRect
var _hour_sl: HSlider
var _hour_l: Label
var _lens_sl: HSlider
var _lens_l: Label
var _roll_sl: HSlider
var _roll_l: Label
var _films: Dictionary = {}
var _opts: Dictionary = {}
var _keep: Dictionary = {}
var _season := 0
var _sky := 0
var _ratio := 0
var _busy := false
var _sync := false
var _press := Vector2.INF

class Guide extends Control:
	var ratio := 0.0
	var thirds := false
	func frame() -> Rect2:
		if ratio <= 0.0:
			return Rect2(Vector2.ZERO, size)
		var s := Vector2(size.y * ratio, size.y) if size.x / size.y > ratio else Vector2(size.x, size.x / ratio)
		return Rect2((size - s) * 0.5, s)
	func _draw() -> void:
		var f := frame()
		var k := Color(0, 0, 0, 0.72)
		if ratio > 0.0:
			draw_rect(Rect2(0, 0, size.x, f.position.y), k)
			draw_rect(Rect2(0, f.end.y, size.x, size.y - f.end.y), k)
			draw_rect(Rect2(0, f.position.y, f.position.x, f.size.y), k)
			draw_rect(Rect2(f.end.x, f.position.y, size.x - f.end.x, f.size.y), k)
			draw_rect(f, Color(1, 1, 1, 0.55), false, 1.0)
		if thirds:
			for i in [1, 2]:
				var t := float(i) / 3.0
				draw_line(f.position + Vector2(f.size.x * t, 0), f.position + Vector2(f.size.x * t, f.size.y), Color(1, 1, 1, 0.38), 1.0)
				draw_line(f.position + Vector2(0, f.size.y * t), f.position + Vector2(f.size.x, f.size.y * t), Color(1, 1, 1, 0.38), 1.0)

func setup(m: Node3D) -> void:
	main = m
	hud = m.hud
	cam = m.cam
	layer = 6
	visible = false

func _build() -> void:
	_film_rect = ColorRect.new()
	_film_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_film_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_film_mat = ShaderMaterial.new()
	_film_mat.shader = load("res://shaders/photo.gdshader")
	_film_rect.material = _film_mat
	add_child(_film_rect)
	_guide = Guide.new()
	_guide.set_anchors_preset(Control.PRESET_FULL_RECT)
	_guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_guide)
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = hud._root.theme
	add_child(root)
	_msg = hud._label("", 15 if hud.compact else 14, Color(1, 1, 1, 0.96))
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_msg.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_msg.offset_top = 20
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.03, 0.05, 0.09, 0.66)
	plate.set_corner_radius_all(10)
	plate.set_content_margin_all(8)
	plate.content_margin_left = 16
	plate.content_margin_right = 16
	_msg.add_theme_stylebox_override("normal", plate)
	root.add_child(_msg)
	_thumb = TextureRect.new()
	_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_thumb.anchor_left = 1.0
	_thumb.anchor_right = 1.0
	_thumb.offset_left = -230
	_thumb.offset_right = -20
	_thumb.offset_top = 20
	_thumb.offset_bottom = 148
	_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_thumb.modulate.a = 0.0
	root.add_child(_thumb)

	_bar = hud._panel(Color(0.03, 0.05, 0.09, 0.80), 18, 12)
	_bar.anchor_left = 0.5
	_bar.anchor_right = 0.5
	_bar.anchor_top = 1.0
	_bar.anchor_bottom = 1.0
	_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bar.offset_bottom = -14
	root.add_child(_bar)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	_bar.add_child(h)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 2)
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(left)
	var a := _slider(left, "시각", 0.0, 23.9, 0.1, _on_hour)
	_hour_sl = a[0]
	_hour_l = a[1]
	a = _slider(left, "렌즈", 14.0, 135.0, 1.0, _on_lens)
	_lens_sl = a[0]
	_lens_l = a[1]
	a = _slider(left, "수평", -25.0, 25.0, 0.5, _on_roll)
	_roll_sl = a[0]
	_roll_l = a[1]
	var shut := Button.new()
	shut.custom_minimum_size = Vector2(72, 72)
	shut.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	shut.focus_mode = Control.FOCUS_NONE
	shut.tooltip_text = "찍기 (Enter)"
	for st in [["normal", Color(0.97, 0.98, 1.0)], ["hover", Color.WHITE], ["pressed", Color(0.75, 0.84, 0.95)], ["focus", Color(0, 0, 0, 0)]]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = st[1]
		sb.set_corner_radius_all(36)
		if st[0] != "focus":
			sb.set_border_width_all(6)
			sb.border_color = Color(0.30, 0.40, 0.54)
		shut.add_theme_stylebox_override(st[0], sb)
	shut.pressed.connect(shoot)
	h.add_child(shut)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 7)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(right)
	var fr := HBoxContainer.new()
	fr.add_theme_constant_override("separation", 5)
	right.add_child(fr)
	for f in FILMS:
		var id: String = f[0]
		var b := _chip(f[1], func(): set_film(id))
		fr.add_child(b)
		_films[id] = b
	var orow := HBoxContainer.new()
	orow.add_theme_constant_override("separation", 5)
	right.add_child(orow)
	for o in [["season", func(): _season = (_season + 1) % SEASONS.size(); _apply_air()], ["sky", func(): _sky = (_sky + 1) % SKIES.size(); _apply_air()],
			["ratio", func(): _ratio = (_ratio + 1) % RATIOS.size(); _refresh()], ["thirds", func(): _guide.thirds = not _guide.thirds; _refresh()],
			["flow", func(): flow = not flow; _refresh()]]:
		var b := _chip("", o[1])
		orow.add_child(b)
		_opts[o[0]] = b
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	orow.add_child(gap)
	var hide := _chip("화면 비우기", func(): root.visible = false)
	hide.tooltip_text = "단추를 숨깁니다. 화면을 누르면 다시 나옵니다 (H)"
	orow.add_child(hide)
	var out := _chip("나가기", close)
	hud._style_btn(out, Color(0.42, 0.14, 0.16))
	orow.add_child(out)

func _chip(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(62, 38 if hud.compact else 32)
	b.add_theme_font_size_override("font_size", 14 if hud.compact else 13)
	hud._style_btn(b, SkylinesHUD.BTN_BG)
	b.button_down.connect(func(): hud.ui_clicked.emit())
	b.pressed.connect(cb)
	return b

func _slider(box: VBoxContainer, title: String, lo: float, hi: float, step: float, cb: Callable) -> Array:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 8)
	box.add_child(r)
	var t := hud._label(title, 13, SkylinesHUD.TEXT_DIM)
	r.add_child(t)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_minimum_size = Vector2(170, 32 if hud.compact else 26)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	s.value_changed.connect(func(v: float): if not _sync: cb.call(v))
	r.add_child(s)
	var l := hud._label("", 13)
	l.custom_minimum_size.x = 74
	r.add_child(l)
	return [s, l]

# ---------------------------------------------------------------------------------------------------------------
func open() -> void:
	if active or main._busy or hud.council.blocks_input() or main._map_mode:
		return
	if root == null:
		_build()
	hud.close_panels()
	hud.close_inspector()
	main._cancel_draw()
	hud.reset_tools()
	hud.show_inspector({})
	main._set_infoview("none")
	hud.set_active_infoview("none")
	main.quick.cancel()
	active = true
	flow = false
	_season = 0
	_sky = 0
	var st: Dictionary = main.sim.state
	_keep = {"light": main._light_mode, "hours": main._vis_hours, "rain": st["rain"], "snow": st["snow"], "pm25": st["pm25"], "fov": cam.fov}
	hud._root.visible = false
	main.renderer.set_overlays_visible(false, main.sim)
	visible = true
	root.visible = true
	_sync = true
	_hour_sl.value = {0: 11.0, 1: 17.4, 2: 21.5}.get(int(main._light_mode), main._vis_hours)
	_lens_sl.value = mm_of(cam.fov)
	_roll_sl.value = 0.0
	_sync = false
	set_film("plain")
	_say("끌어서 구도를 잡고 가운데 단추로 찍으세요" if hud._touch_ui else "끌어서 구도를 잡고 Enter로 찍으세요  ·  H 단추 숨기기  ·  Esc 나가기", 6.0)
	_refresh()

func close() -> void:
	if not active:
		return
	active = false
	visible = false
	hud._root.visible = true
	main.renderer.set_overlays_visible(true, main.sim)
	var st: Dictionary = main.sim.state
	st["rain"] = _keep["rain"]
	st["snow"] = _keep["snow"]
	st["pm25"] = _keep["pm25"]
	cam.fov = _keep["fov"]
	cam.roll = 0.0
	main._light_mode = _keep["light"]
	main._vis_hours = _keep["hours"]
	main._sky_pushed = 0
	main._apply_lighting()
	main.fx.month_shown = 0

static func mm_of(fov: float) -> float:
	return roundf(12.0 / tan(deg_to_rad(fov) * 0.5))

static func fov_of(mm: float) -> float:
	return rad_to_deg(2.0 * atan(12.0 / mm))

func _on_hour(v: float) -> void:
	main._light_mode = 3        # AUTO: the sun follows the clock
	main._vis_hours = v
	main._sky_pushed = 0
	_refresh()

func _on_lens(v: float) -> void:
	cam.fov = fov_of(v)
	_refresh()

func _on_roll(v: float) -> void:
	cam.roll = v if absf(v) > 1.0 else 0.0
	_refresh()

func set_film(id: String) -> void:
	film = id
	for f in FILMS:
		if f[0] == id:
			for k in BASE.keys():
				var v = (f[2] as Dictionary).get(k, BASE[k])
				_film_mat.set_shader_parameter(k, Vector3(v.r, v.g, v.b) if v is Color else v)
	_film_rect.visible = id != "plain"
	if id == "mini":
		_say("화면을 누른 높이에 초점이 맞습니다", 4.0)
	_refresh()

func _apply_air() -> void:
	var st: Dictionary = main.sim.state
	var mo: int = SEASONS[_season][1]
	st["snow"] = _keep["snow"] if mo == 0 else (0.9 if mo == 1 else 0.0)
	st["rain"] = [_keep["rain"], 0.0, 1.0, 0.42][_sky]
	st["pm25"] = _keep["pm25"] if _sky == 0 else 18.0
	main.fx.month_shown = mo
	main._sky_pushed = 0
	main._apply_lighting()
	_refresh()

# The season the shaders show (blossom, autumn, snow, dormant): the picked one, or today's
func season(now: Vector4) -> Vector4:
	if not active or _season == 0:
		return now
	return [Vector4(1, 0, 0, 0), Vector4(0, 0, 0, 0), Vector4(0, 1, 0, 0), Vector4(0, 0, 0.9, 1)][_season - 1]

func _refresh() -> void:
	var hh := _hour_sl.value
	var hi := int(hh)
	_hour_l.text = "%s %d:%02d" % ["오전" if hi < 12 else "오후", 12 if hi % 12 == 0 else hi % 12, int((hh - hi) * 60.0)]
	_lens_l.text = "%d mm" % int(_lens_sl.value)
	_roll_l.text = "반듯이" if absf(_roll_sl.value) <= 1.0 else "%+.1f°" % _roll_sl.value
	for id in _films.keys():
		hud._style_btn(_films[id], SkylinesHUD.ACCENT if id == film else SkylinesHUD.BTN_BG)
	for o in [["season", "계절: %s" % SEASONS[_season][0], _season > 0], ["sky", "하늘: %s" % SKIES[_sky], _sky > 0], ["ratio", "비율: %s" % RATIOS[_ratio][0], _ratio > 0],
			["thirds", "구도선", _guide.thirds], ["flow", "거리: %s" % ("움직임" if flow else "멈춤"), flow]]:
		var b: Button = _opts[o[0]]
		b.text = o[1]
		hud._style_btn(b, SkylinesHUD.ACCENT.darkened(0.25) if o[2] else SkylinesHUD.BTN_BG)
	_guide.ratio = RATIOS[_ratio][1]
	_guide.queue_redraw()
	fit()

func fit() -> void:
	if _bar == null:
		return
	var vp := _bar.get_viewport_rect().size if _bar.is_inside_tree() else Vector2(1280, 720)
	var need := _bar.get_combined_minimum_size()
	var k := clampf((vp.x - 24.0) / maxf(1.0, need.x), 0.5, 1.0)
	_bar.pivot_offset = Vector2(_bar.size.x * 0.5, _bar.size.y)
	_bar.scale = Vector2(k, k)

func _say(text: String, secs: float) -> void:
	_msg.text = text
	_msg.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(secs)
	tw.tween_property(_msg, "modulate:a", 0.0, 0.6)
	if has_meta("tw") and (get_meta("tw") as Tween) != null:
		(get_meta("tw") as Tween).kill()
	set_meta("tw", tw)

func over_ui(p: Vector2) -> bool:
	return active and root.visible and _bar.get_global_rect().has_point(p)

# Keys, and a tap on the picture (brings the buttons back, sets the focus line of the miniature look)
func handle(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE, KEY_F8: close()
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: shoot()
			KEY_H: root.visible = not root.visible
			KEY_L: _hour_sl.value = {true: 17.5, false: 21.5}[_hour_sl.value < 16.0] if _hour_sl.value < 20.0 else 11.0
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press = event.position
		elif _press != Vector2.INF and _press.distance_to(event.position) < 8.0:
			_press = Vector2.INF
			if not root.visible:
				root.visible = true
			elif film == "mini" and not over_ui(event.position):
				_film_mat.set_shader_parameter("focus", event.position.y / maxf(1.0, _guide.size.y))

# ---------------------------------------------------------------------------------------------------------------
# Where pictures go: Pictures/METROVILLE, or the game's own folder where that is not allowed
static func folder() -> String:
	var base := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if base != "" and DirAccess.dir_exists_absolute(base):
		var d := base.path_join("METROVILLE")
		if DirAccess.dir_exists_absolute(d) or DirAccess.make_dir_recursive_absolute(d) == OK:
			return d
	var u := ProjectSettings.globalize_path("user://photos")
	DirAccess.make_dir_recursive_absolute(u)
	return u

func shoot() -> void:
	if _busy or not active:
		return
	_busy = true
	var bar_on := root.visible
	root.visible = false
	_guide.visible = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := main.get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		_busy = false
		root.visible = bar_on
		_guide.visible = true
		return
	var f := _guide.frame()
	var k := float(img.get_width()) / maxf(1.0, _guide.size.x)
	if _guide.ratio > 0.0:
		img = img.get_region(Rect2i(Vector2i(f.position * k), Vector2i(f.size * k)))
	_guide.visible = true
	root.visible = bar_on
	if main.audio != null:
		main.audio.play("shutter")
	_flash.color.a = 0.9
	create_tween().tween_property(_flash, "color:a", 0.0, 0.35)
	var dt := Time.get_datetime_dict_from_system()
	var name := "%s_%04d%02d%02d_%02d%02d%02d.png" % [str(main.sim.state["city_name"]).validate_filename(), dt["year"], dt["month"], dt["day"], dt["hour"], dt["minute"], dt["second"]]
	var path := folder().path_join(name)
	var err := img.save_png(path)
	if err != OK:
		path = ProjectSettings.globalize_path("user://photos").path_join(name)
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		err = img.save_png(path)
	_busy = false
	if err != OK:
		_say("사진을 저장하지 못했습니다 (오류 %d)" % err, 5.0)
		return
	taken += 1
	last_path = path
	CityAwards.count(main.sim, "photos")
	var small: Image = img.duplicate()
	small.resize(420, maxi(1, int(420.0 * img.get_height() / img.get_width())), Image.INTERPOLATE_BILINEAR)
	_thumb.texture = ImageTexture.create_from_image(small)
	var tw := create_tween()
	_thumb.modulate.a = 1.0
	tw.tween_interval(3.2)
	tw.tween_property(_thumb, "modulate:a", 0.0, 0.7)
	_say("저장했습니다: %s" % path, 5.0)

func update(delta: float) -> void:
	if active:
		main._vis_hours = _hour_sl.value if int(main._light_mode) == 3 else main._vis_hours
