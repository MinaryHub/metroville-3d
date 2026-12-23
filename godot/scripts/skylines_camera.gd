class_name SkylinesCamera
extends Camera3D

signal user_panned
signal user_moved            # any hands-on camera input (tutorial, title screen)

# City-builder orbit camera. The ground sticks to the pointer: dragging, pinching and twisting move the point that
# was grabbed, a flick glides on, zooming keeps the place under the cursor. Long jumps fly there.

var target := Vector3(TerrainField.WORLD_CENTER, 24.0, TerrainField.WORLD_CENTER)
var yaw_deg: float = 32.0
var pitch_deg: float = 34.0
var distance: float = 360.0

var _cur_target := Vector3(TerrainField.WORLD_CENTER, 24.0, TerrainField.WORLD_CENTER)
var _cur_yaw: float = 32.0
var _cur_pitch: float = 34.0
var _cur_dist: float = 360.0

var _dragging_orbit := false
var _dragging_pan := false
var allow_left_pan: bool = true
var allow_right_orbit: bool = true
var allow_page_pitch: bool = true
var ui_block_check: Callable = Callable()
var left_drag_moved_px: float = 0.0
var orbit_drag_px: float = 0.0       # how far the right button has dragged (a still click opens the quick menu)
var is_multi_touching: bool = false
var _touches: Dictionary = {}
var edge_scroll: bool = false        # move when the pointer rests at the window edge
var speed: float = 1.0               # keyboard, edge and stick speed
var frozen: bool = false             # title screen, photo mode: no hands-on input

# The spot of ground that was taken hold of (INF: sky, or too close to the horizon to hold on to)
var _grab := Vector3.INF
# drag inertia
var _vel := Vector3.ZERO
var _track: Array = []               # [[msec, target], ...] of the last moments of a drag
# double tap and drag: zoom with one hand
var _tap_zoom := -1
var _tap_zoom_y := 0.0
var _tap_zoom_d := 0.0
# two fingers
var _pinch_prev: Array = []          # [p0, p1] at the last event
var _pinch_start: Array = []
var _twist_sum: float = 0.0
var _gesture: String = ""            # "" undecided | "move" | "tilt"
# flight
var _fly_t: float = 1.0
var _fly_len: float = 0.6
var _fly_from: Array = []
var _fly_hump: float = 0.0
var shake: float = 0.0               # metres of tremor (big completions), dies away by itself
var shift: float = 0.0               # moves the subject aside by this share of the distance (title screen)
var roll: float = 0.0                # degrees, photo mode

const MIN_DIST: float = 24.0
const MAX_DIST: float = 11000.0
const MAX_PITCH: float = 86.0

func _ready() -> void:
	fov = 40.0
	near = 1.0
	far = 60000.0
	snap_immediately()

static func _clamp_pos(p: Vector3) -> Vector3:
	p.x = clampf(p.x, 180.0, TerrainField.WORLD_SIZE - 180.0)
	p.z = clampf(p.z, 180.0, TerrainField.WORLD_SIZE - 180.0)
	p.y = maxf(TerrainField.WATER_LEVEL, TerrainField.sample_height(p.x, p.z))
	return p

func focus_on(world_pos: Vector3, zoom_dist: float = 155.0) -> void:
	fly_to(world_pos, clampf(minf(distance, zoom_dist), MIN_DIST, MAX_DIST))

# A smooth flight; far targets rise over the city on the way. The goal is in target / distance at once.
func fly_to(world_pos: Vector3, dist: float, yaw: float = INF, pitch: float = INF, secs: float = 0.0) -> void:
	_vel = Vector3.ZERO
	target = _clamp_pos(world_pos)
	distance = clampf(dist, MIN_DIST, MAX_DIST)
	if yaw != INF:
		yaw_deg = _cur_yaw + wrapf(yaw - _cur_yaw, -180.0, 180.0)
	if pitch != INF:
		pitch_deg = pitch
	_fly_from = [_cur_target, _cur_dist, _cur_yaw, _cur_pitch]
	var way := _cur_target.distance_to(target)
	_fly_hump = clampf(way * 0.45 - maxf(_cur_dist, distance) * 0.5, 0.0, 2600.0)
	_fly_len = secs if secs > 0.0 else clampf(0.45 + way / 3200.0, 0.45, 1.6)
	_fly_t = 0.0

func flying() -> bool:
	return _fly_t < 1.0

func _stop_flight() -> void:
	if _fly_t < 1.0:
		_fly_t = 1.0
		target = _cur_target
		distance = _cur_dist
		yaw_deg = _cur_yaw
		pitch_deg = _cur_pitch

func set_satellite_overview() -> void:
	fly_to(Vector3(TerrainField.WORLD_CENTER - 400.0, 26.0, TerrainField.WORLD_CENTER + 600.0), 5200.0, 18.0, 42.0)

func set_downtown_view() -> void:
	fly_to(Vector3(TerrainField.WORLD_CENTER - 30.0, 24.0, TerrainField.WORLD_CENTER - 10.0), 420.0, 26.0, 32.0)

func snap_immediately() -> void:
	_fly_t = 1.0
	_vel = Vector3.ZERO
	_cur_target = target
	_cur_yaw = yaw_deg
	_cur_pitch = pitch_deg
	_cur_dist = distance
	_apply_transform()

static func min_pitch_for(dist: float) -> float:
	return lerpf(6.0, 34.0, clampf((dist - 60.0) / 1500.0, 0.0, 1.0)) + clampf((dist - 3000.0) / 8000.0, 0.0, 1.0) * 30.0

# Where the pointer meets the level `y` (INF: at or above the horizon, or far beyond the view)
func plane_at(screen_pos: Vector2, y: float) -> Vector3:
	var from := project_ray_origin(screen_pos)
	var dir := project_ray_normal(screen_pos)
	if dir.y > -0.035:
		return Vector3.INF
	var t := (y - from.y) / dir.y
	if t <= 0.0 or t > maxf(_cur_dist * 9.0, 600.0):
		return Vector3.INF
	return from + dir * t

# The ground under the pointer
func ground_at(screen_pos: Vector2) -> Vector3:
	if plane_at(screen_pos, _cur_target.y) == Vector3.INF:
		return Vector3.INF
	var hit := TerrainField.raycast(project_ray_origin(screen_pos), project_ray_normal(screen_pos), maxf(_cur_dist * 9.0, 600.0))
	return hit["pos"] if hit["hit"] else Vector3.INF

func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	_stop_flight()
	var new_dist := clampf(distance * factor, MIN_DIST, MAX_DIST)
	# Move the pivot so that the place under the cursor is still there when the zoom has settled; target and
	# distance glide together, so it stays there on the way too
	var hit := ground_at(screen_pos)
	if hit != Vector3.INF:
		var ry := deg_to_rad(_cur_yaw)
		var rp := deg_to_rad(_cur_pitch)
		var back := Vector3(sin(ry) * cos(rp), sin(rp), cos(ry) * cos(rp)) * new_dist
		var dir := project_ray_normal(screen_pos)
		var to := _cur_target
		for i in range(3):
			var s := (hit.y - to.y - back.y) / dir.y
			var q := hit - back - dir * s
			to = _clamp_pos(_cur_target + Vector3(q.x - _cur_target.x, 0.0, q.z - _cur_target.z).limit_length(maxf(_cur_dist * 2.0, 80.0)))
		target = to
	distance = new_dist
	user_moved.emit()

# Slide the world so that the ground point `from` comes to lie under the pointer
func _drag_ground(from: Vector3, screen_pos: Vector2, rel: Vector2) -> void:
	var to := plane_at(screen_pos, from.y) if from != Vector3.INF else Vector3.INF
	var shift: Vector3
	if from != Vector3.INF and to != Vector3.INF:
		shift = from - to
	else:
		var rad := deg_to_rad(_cur_yaw)
		var sc := _cur_dist * 0.0019
		shift = Vector3(-cos(rad), 0.0, sin(rad)) * rel.x * sc + Vector3(-sin(rad), 0.0, -cos(rad)) * rel.y * sc
	shift.y = 0.0
	_cur_target += shift.limit_length(_cur_dist * 1.2)
	_cur_target.x = clampf(_cur_target.x, 180.0, TerrainField.WORLD_SIZE - 180.0)
	_cur_target.z = clampf(_cur_target.z, 180.0, TerrainField.WORLD_SIZE - 180.0)
	target = _cur_target
	_apply_transform()

func _track_drag() -> void:
	var now := Time.get_ticks_msec()
	_track.append([now, _cur_target])
	while _track.size() > 2 and now - int(_track[0][0]) > 110:
		_track.pop_front()

# Let go of a moving map: it glides on
func _release_drag() -> void:
	_vel = Vector3.ZERO
	if _track.size() < 2 or Time.get_ticks_msec() - int(_track[-1][0]) > 70:
		_track.clear()
		return
	var dt := maxf(float(int(_track[-1][0]) - int(_track[0][0])) / 1000.0, 0.016)
	_vel = ((_track[-1][1] as Vector3) - (_track[0][1] as Vector3)) / dt
	_vel.y = 0.0
	_vel = _vel.limit_length(_cur_dist * 3.0)
	if _vel.length() < _cur_dist * 0.08:
		_vel = Vector3.ZERO
	_track.clear()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		cancel_drags()

func _reset_pinch() -> void:
	_pinch_prev.clear()
	_pinch_start.clear()
	_twist_sum = 0.0
	_gesture = ""
	if _touches.size() >= 2:
		var ks := _touches.keys()
		_pinch_prev = [_touches[ks[0]], _touches[ks[1]]]
		_pinch_start = _pinch_prev.duplicate()
		_grab = Vector3.INF

func _input(event: InputEvent) -> void:
	# Always release lifted/canceled touches and mouse buttons even if a HUD control consumed the event,
	# otherwise an orphan touch leaves is_multi_touching stuck true or drags stay permanently latched.
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if not st.pressed or st.canceled:
			_tap_zoom = -1
			_touches.erase(st.index)
			_reset_pinch()
			if _touches.size() < 2 and is_multi_touching:
				left_drag_moved_px = 999.0
			if _touches.is_empty():
				if is_multi_touching:
					_release_drag()
				is_multi_touching = false
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if not mb.pressed:
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				_dragging_orbit = false
			elif mb.button_index == MOUSE_BUTTON_LEFT:
				if _dragging_pan:
					_release_drag()
				_dragging_pan = false
			elif mb.button_index == MOUSE_BUTTON_MIDDLE:
				if _dragging_pan:
					_release_drag()
				_dragging_pan = false
				_dragging_orbit = false

func _over_ui(p: Vector2) -> bool:
	return ui_block_check.is_valid() and bool(ui_block_check.call(p))

func _unhandled_input(event: InputEvent) -> void:
	if frozen:
		return
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed and not st.canceled:
			_vel = Vector3.ZERO
			if _over_ui(st.position):
				return
			_touches[st.index] = st.position
			if _touches.size() >= 2:
				_tap_zoom = -1
				_begin_multi()
				_reset_pinch()
			elif st.double_tap and allow_left_pan:
				_tap_zoom = st.index
				_tap_zoom_y = st.position.y
				_tap_zoom_d = distance
		return
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		if _touches.has(sd.index):
			_touches[sd.index] = sd.position
		elif _touches.is_empty() and not _over_ui(sd.position):
			_touches[sd.index] = sd.position
		if _touches.size() >= 2:
			_begin_multi()
			var ks := _touches.keys()
			_two_fingers(_touches[ks[0]], _touches[ks[1]])
		elif sd.index == _tap_zoom:
			var dy := sd.position.y - _tap_zoom_y
			if absf(dy) > 10.0 or left_drag_moved_px > 100.0:
				_stop_flight()
				left_drag_moved_px = 999.0
				distance = clampf(_tap_zoom_d * exp(-dy / maxf(get_viewport().get_visible_rect().size.y, 300.0) * 3.2), MIN_DIST, MAX_DIST)
				user_moved.emit()
		return
	elif event is InputEventMagnifyGesture:
		if not _over_ui(event.position):
			_zoom_at(event.position, clampf(1.0 / maxf(event.factor, 0.1), 0.7, 1.4))
		return
	elif event is InputEventPanGesture:
		if not _over_ui(event.position):
			_drag_ground(Vector3.INF, event.position, -(event as InputEventPanGesture).delta * 22.0)
			user_panned.emit()
		return

	if is_multi_touching:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.pressed:
			_vel = Vector3.ZERO
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging_orbit = mb.pressed and allow_right_orbit
			if mb.pressed:
				orbit_drag_px = 0.0
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			if mb.shift_pressed:
				_begin_pan(mb.pressed, mb.position)
			else:
				_dragging_orbit = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT and allow_left_pan:
			_begin_pan(mb.pressed, mb.position)
			if mb.pressed:
				left_drag_moved_px = 0.0
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed and not mb.ctrl_pressed:
			_zoom_at(mb.position, pow(0.86, clampf(mb.factor if mb.factor > 0.0 else 1.0, 0.1, 3.0)))
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed and not mb.ctrl_pressed:
			_zoom_at(mb.position, pow(1.0 / 0.86, clampf(mb.factor if mb.factor > 0.0 else 1.0, 0.1, 3.0)))
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _dragging_orbit:
			orbit_drag_px += mm.relative.length()
			_orbit(-mm.relative.x * 0.26, mm.relative.y * 0.22)
		elif _dragging_pan:
			left_drag_moved_px += mm.relative.length()
			if left_drag_moved_px > 5.0:   # a click with a shaky hand does not nudge the map
				_stop_flight()
				_drag_ground(_grab, mm.position, mm.relative)
				_track_drag()
			if left_drag_moved_px > 8.0:
				user_panned.emit()
				user_moved.emit()

func _begin_pan(on: bool, at: Vector2) -> void:
	_dragging_pan = on and _tap_zoom < 0
	_track.clear()
	if on:
		_grab = ground_at(at)

func tap_zooming() -> bool:
	return _tap_zoom >= 0

func _begin_multi() -> void:
	if not is_multi_touching:
		_stop_flight()
		target = _cur_target
		distance = _cur_dist
		_track.clear()
	is_multi_touching = true
	_dragging_pan = false
	left_drag_moved_px = 999.0

func _orbit(dyaw: float, dpitch: float) -> void:
	_stop_flight()
	yaw_deg += dyaw
	# start from what is on screen, so the drag answers at once at the lowest angle
	pitch_deg = clampf(maxf(pitch_deg, min_pitch_for(distance)) + dpitch, min_pitch_for(distance), MAX_PITCH)
	user_moved.emit()

# Two fingers, as in a map app: the ground stays under both of them (move, pinch, twist); sliding both up or down
# side by side tilts the view.
func _two_fingers(p0: Vector2, p1: Vector2) -> void:
	if _pinch_prev.size() < 2:
		_reset_pinch()
		return
	var q0: Vector2 = _pinch_prev[0]
	var q1: Vector2 = _pinch_prev[1]
	var s0: Vector2 = _pinch_start[0]
	var s1: Vector2 = _pinch_start[1]
	var unit := maxf(get_viewport().get_visible_rect().size.y, 300.0)
	if _gesture == "":
		var m0 := p0 - s0
		var m1 := p1 - s1
		var spread := absf(p0.distance_to(p1) - s0.distance_to(s1))
		var level := absf((s1 - s0).normalized().x) > 0.55
		if level and absf(m0.y) > unit * 0.022 and absf(m1.y) > unit * 0.022 and signf(m0.y) == signf(m1.y) \
				and absf(m0.x) < absf(m0.y) * 0.6 and absf(m1.x) < absf(m1.y) * 0.6 and spread < unit * 0.03:
			_gesture = "tilt"
		elif spread > unit * 0.03 or absf(wrapf((p1 - p0).angle() - (s1 - s0).angle(), -PI, PI)) > 0.12 or (m0 + m1).length() > unit * 0.09:
			_gesture = "move"
	_pinch_prev = [p0, p1]
	if _gesture == "tilt":
		_orbit(0.0, ((p0.y + p1.y) - (q0.y + q1.y)) * 0.5 / unit * 110.0)
		_cur_pitch = pitch_deg
		_apply_transform()
		return
	if _gesture == "":
		return
	var mid := (p0 + p1) * 0.5
	if _grab == Vector3.INF:
		_grab = ground_at((q0 + q1) * 0.5)
	# pinch
	var d0 := q0.distance_to(q1)
	var d1 := p0.distance_to(p1)
	if d0 > 12.0 and d1 > 12.0:
		distance = clampf(distance * clampf(d0 / d1, 0.6, 1.7), MIN_DIST, MAX_DIST)
		_cur_dist = distance
	# twist (after a small dead zone, so that a plain pinch keeps north where it is)
	var tw := wrapf((p1 - p0).angle() - (q1 - q0).angle(), -PI, PI)
	_twist_sum += tw
	if absf(_twist_sum) > 0.14:
		yaw_deg += rad_to_deg(tw)
		_cur_yaw = yaw_deg
	_cur_pitch = maxf(pitch_deg, min_pitch_for(distance))
	_apply_transform()
	_drag_ground(_grab, mid, mid - (q0 + q1) * 0.5)
	_track_drag()
	user_panned.emit()
	user_moved.emit()

func cancel_drags() -> void:
	_dragging_orbit = false
	_dragging_pan = false
	_vel = Vector3.ZERO
	_tap_zoom = -1
	_track.clear()
	_touches.clear()
	_reset_pinch()
	is_multi_touching = false

# Move over the ground relative to the view: x right, y ahead (keyboard, screen edge, stick)
func push(dir: Vector2, delta: float, fast: bool = false) -> void:
	if dir.length() < 0.01:
		return
	_stop_flight()
	_vel = Vector3.ZERO
	var rad := deg_to_rad(yaw_deg)
	var spd := maxf(70.0, distance * 1.2) * delta * speed * (2.5 if fast else 1.0)
	target = _clamp_pos(target + (Vector3(cos(rad), 0.0, -sin(rad)) * dir.x + Vector3(-sin(rad), 0.0, -cos(rad)) * dir.y).limit_length(1.0) * spd)
	user_panned.emit()
	user_moved.emit()

func _keys(delta: float) -> void:
	var fo := get_viewport().gui_get_focus_owner()
	if fo is LineEdit or fo is TextEdit or Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META) or Input.is_key_pressed(KEY_ALT):
		return
	var d := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): d.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): d.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): d.y += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): d.y -= 1.0
	push(d, delta, Input.is_key_pressed(KEY_SHIFT))
	if Input.is_key_pressed(KEY_Q): _orbit(80.0 * delta, 0.0)
	if Input.is_key_pressed(KEY_E): _orbit(-80.0 * delta, 0.0)
	if Input.is_key_pressed(KEY_Z): zoom_by(exp(-1.6 * delta))
	if Input.is_key_pressed(KEY_X): zoom_by(exp(1.6 * delta))
	if allow_page_pitch:
		if Input.is_key_pressed(KEY_PAGEUP): _orbit(0.0, 45.0 * delta)
		if Input.is_key_pressed(KEY_PAGEDOWN): _orbit(0.0, -45.0 * delta)

# Left stick: move, right stick: turn and tilt, triggers: zoom
func _pad(delta: float) -> void:
	for id in Input.get_connected_joypads():
		var mv := Vector2(Input.get_joy_axis(id, JOY_AXIS_LEFT_X), -Input.get_joy_axis(id, JOY_AXIS_LEFT_Y))
		var tn := Vector2(Input.get_joy_axis(id, JOY_AXIS_RIGHT_X), Input.get_joy_axis(id, JOY_AXIS_RIGHT_Y))
		var zm := Input.get_joy_axis(id, JOY_AXIS_TRIGGER_LEFT) - Input.get_joy_axis(id, JOY_AXIS_TRIGGER_RIGHT)
		if mv.length() > 0.18:
			push(mv, delta, Input.is_joy_button_pressed(id, JOY_BUTTON_LEFT_STICK))
		if tn.length() > 0.18:
			_orbit(-tn.x * 95.0 * delta, tn.y * 60.0 * delta)
		if absf(zm) > 0.12:
			zoom_by(exp(zm * 1.7 * delta))

func zoom_by(factor: float) -> void:
	_stop_flight()
	distance = clampf(distance * factor, MIN_DIST, MAX_DIST)
	user_moved.emit()

func _edges(delta: float) -> void:
	if not get_window().has_focus() or _dragging_pan or _dragging_orbit:
		return
	var r := get_viewport().get_visible_rect().size
	var m := get_viewport().get_mouse_position()
	if m.x < 0.0 or m.y < 0.0 or m.x > r.x or m.y > r.y:
		return
	var d := Vector2(float(m.x > r.x - 4.0) - float(m.x < 4.0), float(m.y < 4.0) - float(m.y > r.y - 4.0))
	push(d, delta * 0.8)

func _process(delta: float) -> void:
	if not frozen:
		_keys(delta)
		_pad(delta)
		if edge_scroll:
			_edges(delta)
	if _vel != Vector3.ZERO:
		target = _clamp_pos(target + _vel * delta)
		_vel *= exp(-4.2 * delta)
		if _vel.length() < _cur_dist * 0.02:
			_vel = Vector3.ZERO
	target.x = clampf(target.x, 180.0, TerrainField.WORLD_SIZE - 180.0)
	target.z = clampf(target.z, 180.0, TerrainField.WORLD_SIZE - 180.0)
	target.y = maxf(TerrainField.WATER_LEVEL, TerrainField.sample_height(target.x, target.z))

	var eff_pitch := maxf(pitch_deg, min_pitch_for(distance))
	if _fly_t < 1.0:
		_fly_t = minf(1.0, _fly_t + delta / _fly_len)
		var e := _fly_t * _fly_t * _fly_t * (_fly_t * (_fly_t * 6.0 - 15.0) + 10.0)
		_cur_target = (_fly_from[0] as Vector3).lerp(target, e)
		_cur_dist = lerpf(_fly_from[1], distance, e) + _fly_hump * sin(PI * e)
		_cur_yaw = lerpf(_fly_from[2], yaw_deg, e)
		_cur_pitch = lerpf(_fly_from[3], eff_pitch, e)
	else:
		var k := 1.0 - exp(-11.0 * delta)
		if _vel != Vector3.ZERO:
			var ky := _cur_target.y
			_cur_target = target            # gliding is already smooth
			_cur_target.y = lerpf(ky, target.y, k)
		else:
			_cur_target = _cur_target.lerp(target, k)
		_cur_yaw = lerpf(_cur_yaw, yaw_deg, k)
		_cur_pitch = lerpf(_cur_pitch, eff_pitch, k)
		_cur_dist = lerpf(_cur_dist, distance, k)
	# Keep depth precision usable over a 16 km region (matters most for 24-bit depth on GL Compatibility)
	near = clampf(_cur_dist * 0.012, 0.8, 60.0)
	_apply_transform()
	if shake > 0.01:
		var t := Time.get_ticks_msec() * 0.001
		h_offset = sin(t * 47.0) * shake - shift * _cur_dist
		v_offset = sin(t * 61.0 + 1.3) * shake
		shake *= exp(-3.2 * delta)
	elif h_offset != 0.0 or v_offset != 0.0 or shift != 0.0:
		h_offset = -shift * _cur_dist
		v_offset = 0.0

func _apply_transform() -> void:
	var ry := deg_to_rad(_cur_yaw)
	var rp := deg_to_rad(_cur_pitch)
	var offset := Vector3(
		sin(ry) * cos(rp) * _cur_dist,
		sin(rp) * _cur_dist,
		cos(ry) * cos(rp) * _cur_dist
	)
	var pos := _cur_target + offset
	# Never clip into terrain
	var gh := TerrainField.sample_height(pos.x, pos.z) + 6.0
	if pos.y < gh:
		pos.y = gh
	global_position = pos
	look_at(_cur_target, Vector3.UP)
	if roll != 0.0:
		rotate_object_local(Vector3.BACK, deg_to_rad(roll))

func current_distance() -> float:
	return _cur_dist
