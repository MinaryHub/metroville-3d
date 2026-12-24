class_name GrandExtras
extends RefCounted

# 국책 사업 증축: what the two extensions of each national project add to its model (GrandModels draws the rest).
# Every piece stays on the plot of the project or high above it, so nothing around has to make room.

static func build(k: GrandModels.Kit, btype: String, lv: int, w: float, d: float) -> void:
	if lv < 1:
		return
	match btype:
		"gp_wheel": _wheel(k, w, d, lv)
		"gp_dome": _dome(k, lv)
		"gp_palace": _palace(k, lv)
		"gp_arena": _arena(k, lv)
		"gp_tower": _tower(k, lv)
		"gp_fusion": _fusion(k, lv)
		"gp_space": _space(k, lv)

# The cranes of an extension that is going up: [where, height]
const CRANES := {
	"gp_wheel": [[Vector3(-37, 0.3, 14), 46.0]], "gp_dome": [[Vector3(-44, 0.3, -34), 40.0], [Vector3(40, 0.3, 30), 44.0]],
	"gp_palace": [[Vector3(66, 0.3, 66), 34.0]], "gp_arena": [[Vector3(-50, 0.3, 50), 52.0], [Vector3(50, 0.3, -50), 60.0]],
	"gp_tower": [[Vector3(30, 0.3, -30), 60.0], [Vector3(0, 384.0, 0), 34.0]], "gp_fusion": [[Vector3(20, 0.3, 40), 74.0], [Vector3(-56, 0.3, -38), 66.0]],
	"gp_space": [[Vector3(4, 0.3, 48), 50.0], [Vector3(66, 0.3, 10), 86.0]],
}

static func site(k: GrandModels.Kit, btype: String) -> void:
	for e in CRANES.get(btype, []):
		GrandModels.crane(k, e[0], e[1], atan2(-(e[0] as Vector3).x, -(e[0] as Vector3).z))

# A shaft of light that is only there after dark
static func _beam_up(k: GrandModels.Kit, at: Vector3, h: float, lean: Vector3 = Vector3.ZERO, r: float = 3.0) -> void:
	if k.lite:      # large see-through surfaces are dear on a phone
		return
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = 0.35
	c.height = h
	c.radial_segments = 10
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	k.add(c, at + Vector3(0, h * 0.5, 0) + Vector3(-lean.z, 0, lean.x) * h * 0.5, GrandModels.mat("beam"), lean)

static func _jet(k: GrandModels.Kit, at: Vector3, h: float) -> void:
	k.cyl(at, 0.05, 0.34, h, GrandModels.mat("jet"), 7)
	k.cyl(at + Vector3(0, h * 0.80, 0), 0.9, 0.12, h * 0.16, GrandModels.mat("jet"), 7)

static func _stall(k: GrandModels.Kit, at: Vector3, m: Material) -> void:
	k.box(at + Vector3(0, 1.2, 0), Vector3(3.4, 2.2, 2.4), GrandModels.mat("white"))
	k.box(at + Vector3(0, 1.5, 1.24), Vector3(2.6, 0.9, 0.1), GrandModels.mat("warm"))
	k.box(at + Vector3(0, 2.7, 0.5), Vector3(4.0, 0.3, 3.8), m)

# ---------------------------------------------------------------------------
# 대관람차: a dancing fountain in front, then rings of light turning with the wheel and searchlights
static func _wheel(k: GrandModels.Kit, w: float, d: float, lv: int) -> void:
	var z := d * 0.5 - 3.2
	k.box(Vector3(0, 0.55, z), Vector3(w * 0.64, 0.5, 5.0), GrandModels.mat("granite"))
	k.box(Vector3(0, 0.84, z), Vector3(w * 0.62, 0.08, 4.4), GrandModels.mat("water"))
	k.box(Vector3(0, 0.90, z + 2.3), Vector3(w * 0.62, 0.14, 0.2), GrandModels.mat("led_wheel"))
	for i in range(13 if not k.lite else 7):
		var t := (float(i) / float(12 if not k.lite else 6)) * 2.0 - 1.0
		_jet(k, Vector3(t * w * 0.29, 0.86, z), 5.0 + 7.0 * cos(t * 3.4) * cos(t * 3.4))
	for sx in [-1.0, 1.0]:
		_stall(k, Vector3(sx * w * 0.42, 0.35, z - 6.0), GrandModels.mat("orange") if sx < 0.0 else GrandModels.mat("teal"))
	if lv >= 2:
		for e in [[-38.0, -14.0], [38.0, -14.0], [-38.0, 9.0], [38.0, 9.0]]:
			k.cyl(Vector3(e[0], 0.35, e[1]), 0.8, 1.1, 1.6, GrandModels.mat("dark"), 10)
			_beam_up(k, Vector3(e[0], 1.8, e[1]), 150.0, Vector3(0.12 * signf(e[1]), 0, -0.16 * signf(e[0])), 4.5)

# The part that turns with the wheel
static func wheel_rotor(q: GrandModels.Kit, r: float, lv: int) -> void:
	if lv < 2:
		return
	for sz in [-3.4, 3.4]:
		q.ring(Vector3(0, 0, sz), r * 0.60, 1.3, GrandModels.mat("led_wheel"), Vector3(PI * 0.5, 0, 0), 48)
		q.ring(Vector3(0, 0, sz), r * 0.34, 1.0, GrandModels.mat("led_wheel"), Vector3(PI * 0.5, 0, 0), 36)
		for i in range(16):
			var a := TAU * (float(i) + 0.5) / 16.0
			var e := Vector3(cos(a), sin(a), 0)
			q.beam(e * r * 0.36 + Vector3(0, 0, sz), e * r * 0.96 + Vector3(0, 0, sz), 0.55, GrandModels.mat("led_wheel"))

# ---------------------------------------------------------------------------
# 온실: a butterfly dome, then a walk in the air round the great dome
static func _dome(k: GrandModels.Kit, lv: int) -> void:
	var c := Vector3(-41.0, 0.3, -23.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	GrandModels.glass_dome(k, c, 9.5, rng)
	for i in range(18 if not k.lite else 8):
		var a := rng.randf() * TAU
		var q := c + Vector3(cos(a) * rng.randf_range(1.0, 6.4), rng.randf_range(3.0, 7.4), sin(a) * rng.randf_range(1.0, 6.4))
		k.box(q, Vector3(0.55, 0.08, 0.34), GrandModels.mat(["bloom", "orange", "gold"][i % 3]), a)
	k.box(Vector3(-30.0, 0.42, -29.0), Vector3(13, 0.10, 3.0), k.B.mat_paving, 0.3)
	if lv < 2:
		return
	var o := Vector3(0, 23.0, -5.0)
	var r := 33.0
	k.ring(o, r, 3.4, GrandModels.mat("white"), Vector3.ZERO, 64)
	k.ring(o + Vector3(0, 0.2, 0), r + 1.7, 0.5, GrandModels.mat("led_tower"), Vector3.ZERO, 64)
	k.ring(o + Vector3(0, 1.7, 0), r + 1.5, 0.22, GrandModels.mat("steel"), Vector3.ZERO, 56)
	k.ring(o + Vector3(0, 1.7, 0), r - 1.5, 0.22, GrandModels.mat("steel"), Vector3.ZERO, 56)
	for deg in [35.0, 145.0, 90.0, 215.0, 270.0, 325.0]:
		var a: float = deg_to_rad(deg)
		var at := Vector3(cos(a) * r, 0.3, o.z + sin(a) * r)
		k.beam(at + Vector3(cos(a) * 1.5, 0, sin(a) * 1.5), Vector3(at.x, o.y - 0.6, at.z), 0.9, GrandModels.mat("white"))
		k.beam(at - Vector3(sin(a), 0, -cos(a)) * 3.0, Vector3(at.x, o.y - 0.6, at.z), 0.5, GrandModels.mat("white"))
	# the lift and the bridge from the entrance hall
	k.box(Vector3(0, 12.0, 27.4), Vector3(3.6, 23.4, 3.6), GrandModels.mat("glass"))
	k.box(Vector3(0, 23.9, 27.4), Vector3(4.6, 0.6, 4.6), GrandModels.mat("white"))

# ---------------------------------------------------------------------------
# 궁궐: lanterns for the night opening, then banners, drums and the guard on parade
static func _palace(k: GrandModels.Kit, lv: int) -> void:
	if k.done < 8.0:
		return
	var warm := GrandModels.mat("warm")
	var dark := PalaceModel.mat("dark")
	var n := 7 if not k.lite else 4
	# 청사초롱: strings of red and blue lanterns over both sides of the courts
	for run in [[Vector3(12.6, 0.4, 16.0), Vector3(12.6, 0.4, -8.0)], [Vector3(24.0, 0.4, 16.0), Vector3(24.0, 0.4, -40.0)], [Vector3(9.0, 0.4, 66.0), Vector3(9.0, 0.4, 56.0)], [Vector3(26.0, 0.4, 44.0), Vector3(12.0, 0.4, 44.0)]]:
		for s in [-1.0, 1.0]:
			var a := Vector3((run[0] as Vector3).x * s, 0.4, (run[0] as Vector3).z)
			var b := Vector3((run[1] as Vector3).x * s, 0.4, (run[1] as Vector3).z)
			for e in [a, b]:
				k.box(e + Vector3(0, 2.1, 0), Vector3(0.16, 4.2, 0.16), dark)
			k.beam(a + Vector3(0, 4.1, 0), b + Vector3(0, 4.1, 0), 0.07, dark)
			for i in range(n):
				var q := a.lerp(b, (float(i) + 0.5) / float(n)) + Vector3(0, 3.45, 0)
				k.box(q, Vector3(0.62, 0.40, 0.62), warm)
				k.box(q + Vector3(0, 0.36, 0), Vector3(0.66, 0.34, 0.66), PalaceModel.mat("red"))
				k.box(q - Vector3(0, 0.36, 0), Vector3(0.66, 0.34, 0.66), k.B.mat_blue_accent)
	# lights floating on the pond of the banquet pavilion
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for i in range(26 if not k.lite else 10):
		var a := rng.randf() * TAU
		var at := Vector3(-54.0 + cos(a) * rng.randf_range(15.5, 18.5), 0.75, -26.0 + sin(a) * rng.randf_range(19.0, 23.0))
		k.box(at, Vector3(0.8, 0.45, 0.8), warm, a)
	for s in [-1.0, 1.0]:
		_beam_up(k, Vector3(s * 16.0, 1.0, -34.0), 70.0, Vector3(0, 0, -s * 0.10), 2.6)
	if lv < 2:
		return
	k.add(_parade(k.lite), Vector3.ZERO, PalaceModel.mat("folk"), Vector3.ZERO, Vector3.ONE, 0.0)

# (on phones the guards are plain figures)
static func _guard(q: PalaceModel.Shape, at: Vector3, robe: Color, hat: Color, lite: bool) -> void:
	if not lite:
		PalaceModel.person(q, at, robe, hat, 1)
		return
	q.st.set_color(robe)
	q.tube(at, 0.46, 0.20, 1.5, 5)
	q.st.set_color(hat)
	q.tube(at + Vector3(0, 1.62, 0), 0.40, 0.14, 0.36, 5)

static func _parade(lite: bool) -> ArrayMesh:
	var q := PalaceModel.Shape.new()
	var cols := [Color(0.72, 0.13, 0.11), Color(0.16, 0.34, 0.64), Color(0.93, 0.74, 0.22), Color(0.90, 0.89, 0.85), Color(0.14, 0.44, 0.34)]
	var g := 0.45
	# two files along the king's road, a banner every few steps, the drums in front
	for i in range(11):
		var z := 15.0 - 2.1 * float(i)
		for s in [-1.0, 1.0]:
			var at := Vector3(s * 4.6, g + 0.1, z)
			_guard(q, at, Color(0.62, 0.12, 0.10) if i % 2 == 0 else Color(0.14, 0.26, 0.52), Color(0.16, 0.20, 0.34), lite)
			if i % 2 == 0:
				var c: Color = cols[(i / 2) % cols.size()]
				q.st.set_color(Color(0.20, 0.13, 0.10))
				q.tube(at + Vector3(s * 0.7, 0, 0), 0.07, 0.05, 6.4, 5)
				q.st.set_color(c)
				q.box(at + Vector3(s * 1.5, 5.0, 0), Vector3(1.5, 2.3, 0.06))
				q.st.set_color(cols[(i / 2 + 2) % cols.size()])
				q.box(at + Vector3(s * 2.33, 5.0, 0), Vector3(0.18, 2.3, 0.08))
	for s in [-1.0, 1.0]:      # 용고
		for j in range(2):
			var at := Vector3(s * (2.0 + 2.0 * float(j)), g, 18.4)
			q.st.set_color(Color(0.64, 0.12, 0.10))
			q.tube(at + Vector3(0, 0.7, 0), 0.75, 0.75, 1.0, 10, true)
			q.st.set_color(Color(0.92, 0.86, 0.72))
			q.tube(at + Vector3(0, 1.7, 0), 0.70, 0.70, 0.06, 10, true)
			_guard(q, at + Vector3(0, 0, 1.3), Color(0.92, 0.80, 0.34), Color(0.70, 0.18, 0.14), lite)
	# tall banners along the corridors of the great court
	for i in range(7):
		for s in [-1.0, 1.0]:
			var at := Vector3(s * 28.6, g, 14.0 - 9.0 * float(i))
			q.st.set_color(Color(0.20, 0.13, 0.10))
			q.tube(at, 0.10, 0.07, 9.4, 5)
			q.st.set_color(cols[(i + (2 if s > 0.0 else 0)) % cols.size()])
			q.box(at + Vector3(-s * 0.95, 6.9, 0), Vector3(1.7, 4.2, 0.06))
	return q.done()

# ---------------------------------------------------------------------------
# 아레나: a stage and screens outside, then a crown of light on the roof
static func _arena(k: GrandModels.Kit, lv: int) -> void:
	var led := GrandModels.mat("led_arena")
	var at := Vector3(-45.5, 0.35, 45.5)
	k.box(at + Vector3(0, 0.9, 0), Vector3(15, 1.6, 9), GrandModels.mat("dark"), PI * 0.25)
	k.box(at + Vector3(2.6, 6.8, -2.6), Vector3(14, 8.4, 0.7), led, PI * 0.25)
	for s in [-1.0, 1.0]:
		var q := at + Vector3(s * 5.6, 0, s * -5.6 * -1.0)
		k.box(q + Vector3(0, 6.0, 0), Vector3(1.0, 11.6, 1.0), GrandModels.mat("steel"), PI * 0.25)
		_beam_up(k, q + Vector3(0, 12.0, 0), 80.0, Vector3(0.10 * s, 0, 0.14), 3.4)
	k.beam(at + Vector3(-5.6, 11.6, -5.6), at + Vector3(5.6, 11.6, 5.6), 0.9, GrandModels.mat("steel"))
	var b := Vector3(45.5, 0.35, 45.5)
	k.cyl(b, 3.4, 4.2, 1.6, GrandModels.mat("granite"), 20)
	k.ball(b + Vector3(0, 6.6, 0), 4.6, led)
	k.ring(b + Vector3(0, 6.6, 0), 6.4, 0.5, GrandModels.mat("steel"), Vector3(0.4, 0, 0.3), 32)
	if lv < 2:
		return
	var n := 28 if not k.lite else 14
	for i in range(n):
		var a := TAU * float(i) / float(n)
		var e := Vector3(sin(a), 0, cos(a))
		var h := 15.0 if i % 2 == 0 else 10.0
		k.beam(e * 49.6 + Vector3(0, 19.4, 0), e * (55.0 if i % 2 == 0 else 53.0) + Vector3(0, 19.4 + h, 0), 1.0, led)
	k.ring(Vector3(0, 29.6, 0), 53.2, 1.1, led, Vector3.ZERO, 72)
	for i in range(6):
		var a := TAU * (float(i) + 0.5) / 6.0
		_beam_up(k, Vector3(sin(a) * 9.0, 40.0, cos(a) * 9.0), 150.0, Vector3(cos(a), 0, -sin(a)) * 0.20, 5.0)

# ---------------------------------------------------------------------------
# 타워: two gardens in the sky, then the lookout above the clouds
static func _tower(k: GrandModels.Kit, lv: int) -> void:
	for e in [[128.0, 27.0], [212.0, 24.0]]:
		var y: float = e[0]
		var r: float = e[1]
		k.cyl(Vector3(0, y - 4.0, 0), r, r * 0.55, 4.0, GrandModels.mat("white"), 40)
		k.cyl(Vector3(0, y, 0), r - 0.8, r - 0.8, 0.5, GrandModels.mat("palm"), 40)
		k.ring(Vector3(0, y + 0.4, 0), r, 0.9, GrandModels.mat("led_tower"), Vector3.ZERO, 48)
		var n := 11 if not k.lite else 6
		for i in range(n):
			var a := TAU * float(i) / float(n)
			GrandModels.tree(k, Vector3(cos(a) * (r - 3.6), y + 0.4, sin(a) * (r - 3.6)), 1.25 if i % 2 == 0 else 0.95, i % 3 == 0)
	if lv < 2:
		return
	var y := 300.0
	k.cyl(Vector3(0, y - 5.0, 0), 25.0, 11.0, 5.0, GrandModels.mat("white"), 48)
	GrandModels.panorama(k, y, 25.0, 27.0, 6.0, 44)
	k.cyl(Vector3(0, y + 6.0, 0), 11.0, 27.0, 3.4, GrandModels.mat("white"), 48)
	k.ring(Vector3(0, y + 6.2, 0), 27.2, 1.5, GrandModels.mat("led_tower"), Vector3.ZERO, 64)
	k.ring(Vector3(0, y - 0.2, 0), 25.6, 0.9, GrandModels.mat("led_tower"), Vector3.ZERO, 64)
	for i in range(4):
		var a := TAU * (float(i) + 0.5) / 4.0
		_beam_up(k, Vector3(cos(a) * 8.0, 372.0, sin(a) * 8.0), 170.0, Vector3(sin(a), 0, -cos(a)) * 0.16, 6.0)

# ---------------------------------------------------------------------------
# 핵융합: a second core above the first, then the spire
static func _fusion(k: GrandModels.Kit, lv: int) -> void:
	var c := Vector3(-18.0, 0.0, -6.0)
	k.cyl(c + Vector3(0, 40.0, 0), 18.0, 15.0, 2.0, GrandModels.mat("white"), 40)
	k.ring(c + Vector3(0, 49.5, 0), 11.5, 5.4, GrandModels.mat("plasma"), Vector3.ZERO, 40)
	k.cyl(c + Vector3(0, 42.0, 0), 17.0, 17.0, 15.0, GrandModels.mat("glass"), 40)
	for i in range(10):
		var a := TAU * float(i) / 10.0
		k.beam(c + Vector3(cos(a) * 17.2, 42.0, sin(a) * 17.2), c + Vector3(cos(a) * 17.2, 57.2, sin(a) * 17.2), 0.9, GrandModels.mat("white"))
		k.ring(c + Vector3(cos(a) * 11.5, 49.5, sin(a) * 11.5), 4.4, 1.0, GrandModels.mat("steel"), Vector3(PI * 0.5, -a, 0), 14)
	k.ring(c + Vector3(0, 57.4, 0), 17.2, 1.8, GrandModels.mat("white"), Vector3.ZERO, 44)
	k.cyl(c + Vector3(0, 57.2, 0), 5.0, 17.0, 6.0, GrandModels.mat("white"), 40)
	k.cyl(c + Vector3(0, 63.2, 0), 1.6 if lv < 2 else 4.0, 5.0, 3.0, GrandModels.mat("steel"), 20)
	if lv < 2:
		return
	k.cyl(c + Vector3(0, 66.0, 0), 0.5, 3.4, 62.0, GrandModels.mat("led_tower"), 14)
	for e in [[76.0, 11.0], [88.0, 9.0], [99.0, 7.0], [109.0, 5.0]]:
		k.ring(c + Vector3(0, e[0], 0), e[1], 1.1, GrandModels.mat("plasma"), Vector3.ZERO, 36)
		for i in range(3):
			var a := TAU * float(i) / 3.0
			k.beam(c + Vector3(0, float(e[0]) - 2.0, 0), c + Vector3(cos(a) * float(e[1]), e[0], sin(a) * float(e[1])), 0.4, GrandModels.mat("steel"))
	_beam_up(k, c + Vector3(0, 127.0, 0), 260.0, Vector3.ZERO, 5.0)

# ---------------------------------------------------------------------------
# 우주센터: an open-air exhibition; the larger rocket is drawn by GrandModels
static func _space(k: GrandModels.Kit, lv: int) -> void:
	k.box(Vector3(13.0, 0.44, 38.0), Vector3(22, 0.12, 26), k.B.mat_paving)
	# a retired rocket, standing
	var at := Vector3(10.0, 0.5, 42.0)
	k.cyl(at, 3.2, 3.6, 1.0, GrandModels.mat("granite"), 20)
	k.cyl(at + Vector3(0, 1.0, 0), 1.5, 1.5, 19.0, GrandModels.mat("white"), 16)
	k.cyl(at + Vector3(0, 20.0, 0), 0.1, 1.5, 5.0, GrandModels.mat("dark"), 16)
	k.cyl(at + Vector3(0, 8.0, 0), 1.54, 1.54, 1.4, k.B.mat_blue_accent, 16)
	for i in range(4):
		var a := TAU * float(i) / 4.0
		k.beam(at + Vector3(cos(a) * 3.0, 0.6, sin(a) * 3.0), at + Vector3(cos(a) * 1.5, 6.0, sin(a) * 1.5), 0.5, GrandModels.mat("orange"))
	# the capsule and a probe with its panels
	k.cyl(Vector3(19.0, 1.0, 32.0), 0.9, 2.6, 3.2, GrandModels.mat("steel"), 16)
	k.cyl(Vector3(19.0, 0.45, 32.0), 2.6, 2.0, 0.6, GrandModels.mat("dark"), 16)
	k.cyl(Vector3(18.0, 0.45, 46.0), 0.3, 0.4, 4.0, GrandModels.mat("steel"), 8)
	k.box(Vector3(18.0, 5.2, 46.0), Vector3(1.8, 1.8, 1.8), GrandModels.mat("gold"))
	for s in [-1.0, 1.0]:
		k.box(Vector3(18.0 + s * 3.8, 5.2, 46.0), Vector3(5.0, 0.12, 1.8), k.B.mat_glass_blue)
	if lv < 2:
		return
	for e in [[-23.0, 16.0], [23.0, 16.0], [23.0, -30.0]]:
		_beam_up(k, GrandModels.PAD + Vector3(e[0], 1.0, e[1]), 120.0, Vector3(-0.0045 * float(e[1]), 0, 0.0065 * float(e[0])), 4.0)

# Two extra boosters and a longer nose for the larger rocket (feet at the origin)
static func rocket(q: GrandModels.Kit) -> void:
	for s in [-1.0, 1.0]:
		q.cyl(Vector3(s * 6.0, 1.0, 0), 2.1, 2.1, 30.0, GrandModels.mat("white"), 16)
		q.cyl(Vector3(s * 6.0, 31.0, 0), 0.1, 2.1, 6.0, GrandModels.mat("orange"), 16)
		q.cyl(Vector3(s * 6.0, 9.0, 0), 2.14, 2.14, 1.6, q.B.mat_blue_accent, 16)
		q.cyl(Vector3(s * 6.0, 0.0, 0), 1.2, 1.8, 1.4, GrandModels.mat("dark"), 14)
