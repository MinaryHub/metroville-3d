class_name AutoTune extends RefCounted

# Keeps a phone at its frame rate: the 3D picture gets sharper while there is room and coarser when frames come late.
# Small steps change the resolution only, at once. A whole quality level means building the city anew, so a better one
# waits for the next city that is loaded anyway (`want`); a lower one comes at once, but only when the phone is far too
# slow and has nothing else left to give. Every step is judged: one that did no good is taken back, and the next try
# waits longer each time, so the picture settles instead of swinging to and fro.

const CAP := [30.0, 45.0, 60.0, 60.0]      # frames per second wanted, by quality level
const LO := [0.36, 0.46, 0.58, 0.75]       # share of the screen's resolution
const HI := [0.72, 0.82, 0.95, 1.0]
const START := [0.50, 0.62, 0.75, 1.0]
const TOP := 2                             # (the highest level is left for the player to choose)
const WINDOW := 2.0                        # seconds that are judged together

var on := false
var level := 0
var scale := 0.5
var want := -1                 # a better level for the next city, -1: none
var ceiling := TOP             # the highest level that has not failed on this phone
var refresh := 60.0            # of the screen
var held := 0.0                # frames per second that something outside the game allows (a battery saver), 0: nothing
var fps := 0.0                 # in the last window
var steps := 0

var _frames := PackedFloat32Array()
var _time := 0.0
var _rest := 5.0
var _good := 0                 # windows in a row
var _late := 0
var _trial := {}               # the step that is being judged
var _hold := 0.0               # no step up for so long
var _patience := 45.0
var _blind := 0.0              # the picture is not what takes the time: leave it alone for so long
var _blind_for := 150.0
var _misses := 0
var _spread := 9.0             # how unevenly the frames of the last window came

# Where to begin, by the name of the graphics chip and the memory (bytes)
static func tier(gpu: String, ram: int = 0) -> int:
	var g := gpu.to_lower()
	var n := 0
	for word in ["adreno", "mali", "immortalis", "xclipse"]:
		if g.contains(word):
			var digits := ""
			for ch in g.substr(g.find(word) + word.length()):
				if ch >= "0" and ch <= "9":
					digits += ch
				elif digits != "":
					break
			n = int(digits)
			break
	var t := 1
	if g.contains("adreno"):
		if g.contains("adreno x") or n in [725, 730, 732, 735, 740, 750] or n >= 820:
			t = 2
		elif n >= 630 and n != 702:
			t = 1
		else:
			t = 0
	elif g.contains("mali") or g.contains("immortalis"):
		t = 2 if n >= 710 or g.contains("immortalis") or g.contains("mali-g1-") else (1 if n in [68, 76, 77, 78] or n >= 600 else 0)
	elif g.contains("xclipse"):
		t = 2 if n >= 900 else 1
	elif g.contains("apple") or g.contains("dxt"):
		t = 2
	elif g.contains("powervr") or g.contains("llvmpipe") or g.contains("swiftshader") or g.contains("videocore"):
		t = 0
	if ram > 0 and ram < 3200000000:
		t = 0
	elif ram > 0 and ram < 5200000000:
		t = mini(t, 1)
	return t

func begin(q: int, sharp: float = 0.0) -> void:
	level = clampi(q, 0, 3)
	scale = clampf(sharp, LO[level], HI[level]) if sharp > 0.0 else START[level]
	want = -1
	_trial = {}
	_good = 0
	_late = 0
	_misses = 0
	_blind = 0.0
	held = 0.0
	rest(5.0)

# Loading, coming back from another app: the next seconds say nothing
func rest(sec: float) -> void:
	_rest = maxf(_rest, sec)
	_frames.clear()
	_time = 0.0

func goal() -> float:
	var g: float = minf(CAP[level], refresh) if refresh > 20.0 else CAP[level]
	return minf(g, held) if held > 0.0 else g

# Frames that come like clockwork at a usual rate, whatever the resolution: the phone itself holds the game back. Then a
# coarser picture is no use, and the lowest level would be a poor joke on a strong phone that saves its battery.
func _capped() -> bool:
	return _spread < 1.25 and [30.0, 40.0, 45.0, 48.0].any(func(c): return absf(fps - c) < c * 0.03)

# One frame that took `sec`. Says what to change: {}, {"scale"} or {"level", "scale"}
func frame(sec: float) -> Dictionary:
	if not on or sec <= 0.0:
		return {}
	_hold = maxf(0.0, _hold - sec)
	_blind = maxf(0.0, _blind - sec)
	if _rest > 0.0:
		_rest -= sec
		return {}
	_frames.append(sec)
	_time += sec
	if _time < WINDOW or _frames.size() < 12:
		return {}
	_frames.sort()
	var n := maxi(1, int(float(_frames.size()) * 0.94))      # (a hitch now and then does not count: autosave, a new quarter)
	var sum := 0.0
	for i in range(n):
		sum += _frames[i]
	fps = float(n) / sum
	_spread = _frames[int(float(_frames.size()) * 0.9)] / maxf(0.0001, _frames[int(float(_frames.size()) * 0.1)])
	_frames.clear()
	_time = 0.0
	if held > 0.0 and fps > held * 1.12:
		held = 0.0             # (let go again)
	return _judge(fps / goal())

func _judge(r: float) -> Dictionary:
	if not _trial.is_empty():
		var t := _trial
		_trial = {}
		if t["up"]:
			if r < 0.90:
				_hold = _patience
				_patience = minf(900.0, _patience * 2.0)
				_good = 0
				return _sharpness(t["from"])
		elif r < 0.90 and fps < float(t["fps"]) * 1.05:
			_misses += 1
			if _capped() and (_misses >= 2 or scale <= LO[level] + 0.005):
				_misses = 0
				_late = 0
				held = fps
				return _sharpness(t["first"])
			if _misses >= 2:
				_misses = 0
				_blind = _blind_for
				_blind_for = minf(3600.0, _blind_for * 2.0)
				return _sharpness(t["first"])
		else:
			_misses = 0
	if r < 0.82:
		_late += 1
		_good = 0
	else:
		_late = 0
		_good = _good + 1 if r >= 0.93 else 0
	if _late >= 2 and scale > LO[level] + 0.005 and _blind <= 0.0:
		_trial = {"up": false, "from": scale, "first": _trial_start(), "fps": fps}
		_hold = maxf(_hold, 30.0)
		_late = 1
		return _sharpness(maxf(LO[level], scale * clampf(sqrt(r), 0.78, 0.94)))
	if _late >= 5 and level > 0 and fps < minf(CAP[level - 1], goal() * 0.8):      # (a level down is at least as smooth)
		ceiling = level - 1
		begin(level - 1)
		steps += 1
		return {"level": level, "scale": scale}
	if _good >= 4 and _hold <= 0.0 and scale < HI[level] - 0.005 and held <= 0.0:
		_trial = {"up": true, "from": scale, "fps": fps}
		_good = 2
		return _sharpness(minf(HI[level], scale * 1.10))
	if _good >= 8 and scale >= HI[level] - 0.005 and level < mini(ceiling, TOP) and held <= 0.0:
		want = level + 1
	elif _late >= 3:
		want = -1
	return {}

var _first := 0.0
func _trial_start() -> float:
	if _misses == 0:
		_first = scale
	return _first

func _sharpness(s: float) -> Dictionary:
	scale = s
	steps += 1
	_rest = maxf(_rest, 0.7)
	return {"scale": s}
