class_name GameAudio
extends Node

# 소리 (배경음악 · 효과음 · 환경음). Every sound is synthesized at start-up into small 16-bit PCM buffers — no audio files
# in the repository and nothing to license. Effects play on the "SFX" bus through a small player pool; four
# looping ambience beds (도시 소음 · 바람 · 새소리 · 풀벌레) on the "Ambience" bus are mixed every frame from the
# camera height, the time of day and how busy the streets are. Two calm music loops (낮 · 밤) on the "Music" bus
# cross-fade with the time of day. Volumes and mute live in user://settings.cfg.

const RATE := 22050
const AMB_RATE := 16000
const AMB_SECONDS := 4.0
const POOL := 8
const CFG_PATH := "user://settings.cfg"
const SFX_NAMES := ["click", "build", "bulldoze", "zone", "error", "milestone", "coin", "undo", "award", "shutter"]
const SHOW_NAMES := ["firework", "launch"]    # long ones, synthesized off the main thread like the ambience
const AMB_NAMES := ["traffic", "wind", "birds", "crickets"]
const MUS_NAMES := ["day", "night"]
const MUS_RATE := 8000
const MUS_BAR := 4.0               # seconds per chord
# chord progressions (MIDI notes: bass first) and the notes of the sparse melody
const MUS_CHORDS := {
	"day": [[41, 60, 64, 69], [43, 59, 62, 67], [40, 59, 62, 67], [45, 60, 64, 67], [41, 60, 65, 69], [43, 60, 62, 67], [36, 59, 64, 67], [36, 60, 64, 67]],
	"night": [[45, 57, 60, 64], [41, 57, 60, 65], [36, 55, 60, 64], [43, 55, 59, 62], [45, 57, 60, 64], [38, 57, 60, 65], [40, 55, 59, 64], [40, 56, 59, 62]]
}
const MUS_SCALE := {"day": [72, 74, 76, 79, 81, 84], "night": [69, 72, 74, 76, 79]}
# minimum seconds between two plays of the same effect (drag tools fire every frame)
const MIN_GAP := {"click": 0.04, "zone": 0.11, "bulldoze": 0.16, "build": 0.08, "error": 0.35, "coin": 0.2, "firework": 0.12}

var vol := {"master": 0.8, "sfx": 0.8, "ambience": 0.6, "music": 0.35}
var muted := false
var enabled := true
var cfg_path := CFG_PATH

var _sfx: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_i := 0
var _amb: Dictionary = {}          # name -> AudioStreamPlayer
var _amb_level: Dictionary = {}    # name -> current linear level
var _amb_target: Dictionary = {}
var _last: Dictionary = {}
var _amb_task := -1
var _amb_streams: Dictionary = {}
var _mus: Dictionary = {}          # name -> AudioStreamPlayer
var _mus_level: Dictionary = {}
var _night := 0.0
var _mus_task := -1
static var _mus_cache: Dictionary = {}    # kept when a map switch reloads the scene
static var _abort := false                # the game is closing: stop synthesizing

func _ready() -> void:
	# Headless runs (CI, screenshots) have no audio device: skip synthesis entirely
	enabled = DisplayServer.get_name() != "headless"
	load_settings()
	if not enabled:
		return
	_setup_buses()
	for n in SFX_NAMES:
		_sfx[n] = make_sfx(n)
	for i in range(POOL):
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	# the 4-second ambience loops take a moment to synthesize: build them off the main thread
	_abort = false
	_amb_task = WorkerThreadPool.add_task(_build_ambience_streams, false, "ambience synth")
	_mus_task = WorkerThreadPool.add_task(_build_music, false, "music synth")
	apply_volumes()

func _exit_tree() -> void:
	_abort = true
	if _mus_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_mus_task)
		_mus_task = -1
	if _amb_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_amb_task)
		_amb_task = -1

func _build_music() -> void:
	for n in MUS_NAMES:
		if not _mus_cache.has(n):
			var w := make_music(n)
			if _abort:
				return
			_mus_cache[n] = w

func _build_ambience_streams() -> void:
	var out := {}
	for n in AMB_NAMES:
		out[n] = make_ambience(n)
	for n in SHOW_NAMES:
		out[n] = make_sfx(n)
	_amb_streams = out

func _process(delta: float) -> void:
	if not enabled:
		return
	if _amb_task >= 0 and WorkerThreadPool.is_task_completed(_amb_task):
		WorkerThreadPool.wait_for_task_completion(_amb_task)
		_amb_task = -1
		for n in AMB_NAMES:
			var p := AudioStreamPlayer.new()
			p.bus = "Ambience"
			p.stream = _amb_streams[n]
			p.volume_db = -80.0
			add_child(p)
			p.play(randf() * AMB_SECONDS * 0.9)
			_amb[n] = p
			_amb_level[n] = 0.0
		for n in SHOW_NAMES:
			_sfx[n] = _amb_streams[n]
	if _mus_task >= 0 and WorkerThreadPool.is_task_completed(_mus_task):
		WorkerThreadPool.wait_for_task_completion(_mus_task)
		_mus_task = -1
		for n in MUS_NAMES:
			var p := AudioStreamPlayer.new()
			p.bus = "Music"
			p.stream = _mus_cache[n]
			p.volume_db = -80.0
			add_child(p)
			p.play()
			_mus[n] = p
			_mus_level[n] = 0.0
	for n in _mus.keys():
		var tgt := _night if n == "night" else 1.0 - _night
		_mus_level[n] = move_toward(float(_mus_level[n]), tgt, delta * 0.12)
		(_mus[n] as AudioStreamPlayer).volume_db = linear_to_db(maxf(float(_mus_level[n]), 0.0001))
	var k := clampf(delta * 1.5, 0.0, 1.0)
	for n in _amb.keys():
		var lv: float = lerpf(float(_amb_level[n]), float(_amb_target.get(n, 0.0)), k)
		_amb_level[n] = lv
		(_amb[n] as AudioStreamPlayer).volume_db = linear_to_db(maxf(lv, 0.0001))

# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------
# loud: 0..1, quieter when it happens far away
func play_at(name: String, loud: float) -> void:
	if loud > 0.02:
		play(name, 0.14, loud)

func play(name: String, pitch_jitter: float = 0.04, loud: float = 1.0) -> void:
	if not enabled or muted or float(vol.get("master", 0.0)) <= 0.001 or float(vol.get("sfx", 0.0)) <= 0.001 or not _sfx.has(name):
		return
	var now := Time.get_ticks_msec() * 0.001
	if now - float(_last.get(name, -10.0)) < float(MIN_GAP.get(name, 0.05)):
		return
	_last[name] = now
	var p: AudioStreamPlayer = null
	for cand in _pool:
		if not cand.playing:
			p = cand
			break
	if p == null:
		p = _pool[_pool_i]
		_pool_i = (_pool_i + 1) % _pool.size()
	p.stream = _sfx[name]
	p.volume_db = linear_to_db(clampf(loud, 0.001, 1.0))
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()

# Called every frame by the game: camera distance (m), hour 0..24, street activity 0..1, paused
func update_ambience(cam_dist: float, hours: float, activity: float, paused: bool) -> void:
	_amb_target = ambience_mix(cam_dist, hours, activity, paused)
	# hysteresis: at high speed a day lasts seconds, so the track follows the evening and the morning only once each
	if hours >= 20.0 or hours < 4.0:
		_night = 1.0
	elif hours >= 6.0 and hours < 18.0:
		_night = 0.0

# Pure mix rule (also used by the CI checks)
static func ambience_mix(cam_dist: float, hours: float, activity: float, paused: bool) -> Dictionary:
	var near := clampf(1.0 - (cam_dist - 90.0) / 1600.0, 0.0, 1.0)
	var day := clampf(minf(hours - 5.0, 20.0 - hours) / 1.5, 0.0, 1.0)
	var act := clampf(activity, 0.0, 1.0)
	var m := {
		"traffic": near * (0.25 + 0.75 * act) * (0.45 + 0.55 * day),
		"wind": 0.18 + 0.72 * (1.0 - near),
		"birds": near * day * 0.55 * (1.0 - 0.6 * act),
		"crickets": near * (1.0 - day) * 0.45,
	}
	if paused:
		for key in m.keys():
			m[key] = float(m[key]) * 0.45
	return m

func set_volume(kind: String, v: float) -> void:
	if not vol.has(kind):
		return
	vol[kind] = clampf(v, 0.0, 1.0)
	apply_volumes()
	save_settings()

func set_muted(on: bool) -> void:
	muted = on
	apply_volumes()
	save_settings()

func apply_volumes() -> void:
	if not enabled:
		return
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(float(vol["master"]), 0.0001)))
	AudioServer.set_bus_mute(0, muted or float(vol["master"]) <= 0.001)
	for pair in [["SFX", "sfx"], ["Ambience", "ambience"], ["Music", "music"]]:
		var idx := AudioServer.get_bus_index(pair[0])
		if idx >= 0:
			AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(float(vol[pair[1]]), 0.0001)))
			AudioServer.set_bus_mute(idx, float(vol[pair[1]]) <= 0.001)

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(cfg_path) != OK:
		return
	for k in vol.keys():
		vol[k] = clampf(float(cfg.get_value("audio", k, vol[k])), 0.0, 1.0)
	muted = bool(cfg.get_value("audio", "muted", false))

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(cfg_path)
	for k in vol.keys():
		cfg.set_value("audio", k, vol[k])
	cfg.set_value("audio", "muted", muted)
	cfg.save(cfg_path)

func _setup_buses() -> void:
	for nm in ["SFX", "Ambience", "Music"]:
		if AudioServer.get_bus_index(nm) < 0:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, nm)
			AudioServer.set_bus_send(idx, "Master")

# ---------------------------------------------------------------------------
# Synthesis
# ---------------------------------------------------------------------------
static func to_wav(s: PackedFloat32Array, rate: int, loop: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in range(s.size()):
		data.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = s.size()
	return w

static func _env(t: float, attack: float, decay: float) -> float:
	if t < attack:
		return t / attack
	return exp(-(t - attack) / decay)

static func make_sfx(name: String) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name)
	var dur: float = {"click": 0.06, "build": 0.42, "bulldoze": 0.55, "zone": 0.14, "error": 0.30, "milestone": 0.85, "coin": 0.28, "undo": 0.22, "award": 1.1, "shutter": 0.16, "firework": 1.6, "launch": 9.0}.get(name, 0.2)
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var ph := 0.0
	var ph2 := 0.0
	for i in range(n):
		var t := float(i) / RATE
		var v := 0.0
		match name:
			"click":
				v = sin(TAU * 1750.0 * t) * _env(t, 0.002, 0.012) * 0.45 + rng.randf_range(-1, 1) * _env(t, 0.0005, 0.004) * 0.15
			"build":
				# soft thump (falling pitch) followed by a two-note chime
				var f := 140.0 * exp(-t * 18.0) + 55.0
				ph += TAU * f / RATE
				v = sin(ph) * _env(t, 0.004, 0.07) * 0.7
				if t > 0.07:
					var u := t - 0.07
					v += (sin(TAU * 988.0 * u) * 0.6 + sin(TAU * 1480.0 * u) * 0.4) * _env(u, 0.003, 0.12) * 0.32
			"bulldoze":
				lp += (rng.randf_range(-1, 1) - lp) * 0.08
				ph += TAU * (70.0 - 30.0 * t) / RATE
				v = (lp * 2.2 + sin(ph) * 0.45) * _env(t, 0.01, 0.16)
				if t > 0.12:
					v += rng.randf_range(-1, 1) * _env(t - 0.12, 0.002, 0.05) * 0.25
			"zone":
				var a := 0.02 + 0.25 * t / dur
				lp += (rng.randf_range(-1, 1) - lp) * a
				v = lp * sin(PI * t / dur) * 0.9
			"error":
				var fe := 330.0 if t < 0.14 else 247.0
				var te := t if t < 0.14 else t - 0.14
				ph += TAU * fe / RATE
				v = (sin(ph) + 0.3 * sin(3.0 * ph)) * _env(te, 0.005, 0.07) * 0.42
			"milestone":
				var notes := [523.25, 659.25, 783.99, 1046.5]
				for k in range(4):
					var tk := t - 0.13 * k
					if tk >= 0.0:
						v += (sin(TAU * notes[k] * tk) + 0.25 * sin(TAU * notes[k] * 2.0 * tk)) * _env(tk, 0.004, 0.22 if k == 3 else 0.12) * 0.32
			"coin":
				var fc := 1318.5 if t < 0.07 else 1760.0
				var tc := t if t < 0.07 else t - 0.07
				v = sin(TAU * fc * tc) * _env(tc, 0.002, 0.06 if t < 0.07 else 0.1) * 0.4
			"undo":
				var fu := 900.0 * pow(400.0 / 900.0, t / dur)
				ph2 += TAU * fu / RATE
				v = sin(ph2) * sin(PI * t / dur) * 0.4
			"award":
				# a rising bell arpeggio that rings on
				var bells := [783.99, 987.77, 1174.66, 1567.98, 1975.53]
				for k in range(5):
					var tb := t - 0.075 * k
					if tb >= 0.0:
						v += (sin(TAU * bells[k] * tb) + 0.35 * sin(TAU * bells[k] * 2.76 * tb) * exp(-tb * 9.0)) * _env(tb, 0.003, 0.30 if k == 4 else 0.16) * 0.24
			"shutter":
				v = rng.randf_range(-1, 1) * (_env(t, 0.0005, 0.006) + 0.7 * _env(t - 0.075, 0.0005, 0.008) if t > 0.075 else _env(t, 0.0005, 0.006)) * 0.6
			"firework":
				# the thump of the burst, a rolling echo and a crackle dying away
				lp += (rng.randf_range(-1, 1) - lp) * (0.05 + 0.30 * exp(-t * 14.0))
				ph += TAU * (46.0 + 70.0 * exp(-t * 16.0)) / RATE
				v = lp * 1.7 * _env(t, 0.002, 0.26) + sin(ph) * _env(t, 0.002, 0.16) * 0.55
				if t > 0.22 and rng.randf() < 0.010 * (1.0 - t / dur):
					ph2 = 1.0
				ph2 *= 0.90
				v += rng.randf_range(-1, 1) * ph2 * 0.22
			"launch":
				# ignition, a long rumble that moves away
				lp += (rng.randf_range(-1, 1) - lp) * lerpf(0.10, 0.02, t / dur)
				ph += (lp - ph) * 0.25
				var body := minf(t / 1.4, 1.0) * pow(1.0 - t / dur, 1.3)
				v = (ph * 3.4 + rng.randf_range(-1, 1) * (0.10 if rng.randf() < 0.3 else 0.02)) * body * (0.85 + 0.15 * sin(TAU * 7.0 * t))
		s[i] = v
	return to_wav(s, RATE)

# Seamless 4-second loop: synthesize a little extra and cross-fade the tail into the head
static func make_ambience(name: String) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name) + 11
	var n := int(AMB_SECONDS * AMB_RATE)
	var fade := int(0.5 * AMB_RATE)
	var total := n + fade
	var s := PackedFloat32Array()
	s.resize(total)
	var b1 := 0.0
	var b2 := 0.0
	# bird chirps / cricket pulses: precomputed event times
	var events: Array = []
	if name == "birds":
		for k in range(7):
			events.append([rng.randf_range(0.0, AMB_SECONDS), rng.randf_range(2600.0, 4200.0), rng.randf_range(0.06, 0.14), rng.randi_range(1, 3)])
	for i in range(total):
		var t := float(i) / AMB_RATE
		var v := 0.0
		match name:
			"traffic":
				# low rumble: twice-integrated noise, gentle swells from passing cars
				b1 += (rng.randf_range(-1, 1) - b1) * 0.05
				b2 += (b1 - b2) * 0.08
				var sw := 0.75 + 0.25 * sin(TAU * t / 2.0) * sin(TAU * t / 4.0 + 1.0)
				v = b2 * 3.2 * sw + b1 * 0.25
			"wind":
				b1 += (rng.randf_range(-1, 1) - b1) * 0.02
				b2 += (rng.randf_range(-1, 1) - b2) * 0.12
				var gust := 0.55 + 0.45 * sin(TAU * t / 4.0) * sin(TAU * t / 1.333 + 0.5)
				v = (b1 * 3.0 + b2 * 0.12 * gust) * gust
			"birds":
				pass   # chirps are written below, event by event
			"crickets":
				var pulse := fmod(t * 14.0, 1.0)
				var group := 1.0 if fmod(t, 0.8) < 0.45 else 0.0
				v = sin(TAU * 4400.0 * t) * (0.5 - 0.5 * cos(TAU * pulse)) * group * 0.12
				v += sin(TAU * 4700.0 * t + 1.3) * (0.5 - 0.5 * cos(TAU * fmod(t * 11.0 + 0.3, 1.0))) * (1.0 if fmod(t + 0.37, 1.1) < 0.5 else 0.0) * 0.07
		s[i] = v
	# bird chirps: short rising-falling whistles, wrapped around the loop end (written into the head
	# and, shifted by one loop length, into the cross-fade tail so the seam stays clean)
	for e in events:
		var dur: float = e[2]
		for r in range(int(e[3])):
			var start: float = float(e[0]) + r * (dur + 0.05)
			var i0 := int(start * AMB_RATE)
			var cnt := int(dur * AMB_RATE)
			var ph := 0.0
			for j in range(cnt):
				var tr := float(j) / AMB_RATE
				var f: float = float(e[1]) * (1.0 + 0.35 * sin(PI * tr / dur))
				ph += TAU * f / AMB_RATE
				var v := sin(ph) * sin(PI * tr / dur) * 0.22
				for idx in [(i0 + j) % n, (i0 + j) % n + n]:
					if idx < total:
						s[idx] += v
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		out[i] = s[i]
	for i in range(fade):
		var w := float(i) / float(fade)
		out[i] = s[i] * w + s[n + i] * (1.0 - w)
	return to_wav(out, AMB_RATE, true)

# 32-second loop: soft pads under a sparse bell melody. Notes that ring past the end wrap into the beginning,
# so the loop has no seam.
static func make_music(name: String) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name) + 5
	var chords: Array = MUS_CHORDS[name]
	var scale: Array = MUS_SCALE[name]
	var n := int(MUS_BAR * chords.size() * MUS_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var waves := {}   # rendered pad notes: chords share many of them
	for c in range(chords.size()):
		var t0 := MUS_BAR * float(c)
		for k in range((chords[c] as Array).size()):
			_add_note(s, t0, MUS_BAR + 1.4, int(chords[c][k]), 0.12 if k == 0 else 0.055, true, waves)
		# two to four melody notes per chord, on the half-second grid
		var step := rng.randi_range(0, 2)
		while step < 8:
			_add_note(s, t0 + 0.5 * float(step), 2.2, int(scale[rng.randi_range(0, scale.size() - 1)]), rng.randf_range(0.05, 0.09), false, waves)
			step += rng.randi_range(2, 4)
		if _abort:
			break
	return to_wav(s, MUS_RATE, true)

static func _add_note(s: PackedFloat32Array, start: float, dur: float, midi: int, amp: float, pad: bool, waves: Dictionary) -> void:
	var key := midi if pad else -midi
	if not waves.has(key):
		waves[key] = _note_wave(dur, midi, pad)
	var w: PackedFloat32Array = waves[key]
	var n := s.size()
	var j := int(start * MUS_RATE) % n
	for v in w:
		s[j] += v * amp
		j += 1
		if j == n:
			j = 0

static func _note_wave(dur: float, midi: int, pad: bool) -> PackedFloat32Array:
	var f := 440.0 * pow(2.0, (float(midi) - 69.0) / 12.0)
	var cnt := int(dur * MUS_RATE)
	var out := PackedFloat32Array()
	out.resize(cnt)
	var w1 := TAU * f / MUS_RATE
	var w2 := w1 * (1.003 if pad else 2.0)   # pads: slightly detuned second voice; bells: soft octave
	var rel := 1.4 * MUS_RATE
	for i in range(cnt):
		var e: float
		if pad:
			e = minf(1.0, float(i) / (0.9 * MUS_RATE)) * minf(1.0, float(cnt - i) / rel)
		else:
			e = minf(1.0, float(i) / (0.012 * MUS_RATE)) * exp(-3.2 * float(i) / float(cnt)) * minf(1.0, float(cnt - i) / 800.0)
		out[i] = (sin(w1 * i) + (0.6 if pad else 0.25) * sin(w2 * i)) * e
	return out
