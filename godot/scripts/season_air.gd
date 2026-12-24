class_name SeasonAir
extends CPUParticles3D

# What the seasons send through the air near the camera: petals in April, leaves in autumn, flakes while it snows, and on
# summer nights fireflies over the grass, well away from streets and houses.

const KINDS := {   # shape in drift.gdshader, how many, seconds, fall, slowest, fastest, metres across, colour
	"snow": [0, 700, 7.0, -0.4, 1.2, 3.0, 0.26, Color(0.95, 0.97, 1.0)],
	"petal": [1, 260, 8.0, -0.35, 1.4, 3.2, 0.30, Color(1.0, 0.78, 0.85)],
	"leaf": [2, 180, 6.0, -0.8, 1.6, 3.8, 0.50, Color(0.86, 0.36, 0.08)],
	"firefly": [3, 80, 6.0, 0.0, 0.2, 0.8, 1.1, Color(0.62, 1.0, 0.22)],
}
const REACH := 420.0            # camera distance up to which any of it can be made out

var sim: CitySimulation
var cam: SkylinesCamera
var lite := false               # phones: a third of it
var kind := ""
var _grass_for := Vector4.INF   # focus and reach the fireflies' places were looked up for

func setup(s: CitySimulation, c: SkylinesCamera, phone: bool) -> void:
	sim = s
	cam = c
	lite = phone
	local_coords = false
	emitting = false
	direction = Vector3(1, -0.3, 0.4)
	angular_velocity_min = -160.0
	angular_velocity_max = 160.0
	anim_offset_max = 1.0        # (a number of its own for every particle)

static func kind_of(s: CitySimulation, month: int, night: float) -> String:
	if float(s.state["rain"]) > 0.2:
		return ""
	if float(s.state["snow"]) > 0.3:
		return "snow"
	if month == 4:
		return "petal"
	if month == 10 or month == 11:
		return "leaf"
	return "firefly" if month >= 6 and month <= 8 and night > 0.7 else ""

func update(what: String) -> void:
	if what == "":
		emitting = false
		return
	if what != kind:
		_change(what)
	var f := cam.global_position.lerp(cam.target, 0.72)
	var half := clampf(cam.current_distance() * 0.42, 26.0, 130.0)
	var ground := TerrainField.sample_height(f.x, f.z)
	if kind == "firefly":
		var now := Vector4(f.x, f.z, half, 0.0)
		if _grass_for == Vector4.INF or now.distance_to(_grass_for) > half * 0.3:
			_grass_for = now
			emission_points = grass_near(sim, Vector3(f.x, ground, f.z), half)
			global_position = Vector3(f.x, ground, f.z)
		emitting = emission_points.size() >= 5
		return
	emission_box_extents = Vector3(half, 12.0, half)
	global_position = Vector3(f.x, ground + 16.0, f.z)
	emitting = true

func _change(what: String) -> void:
	kind = what
	var k: Array = KINDS[kind]
	amount = int(k[1]) / (3 if lite else 1)
	lifetime = k[2]
	gravity = Vector3(0, k[3], 0)
	initial_velocity_min = k[4]
	initial_velocity_max = k[5]
	spread = 180.0 if kind == "firefly" else 40.0
	emission_shape = EMISSION_SHAPE_POINTS if kind == "firefly" else EMISSION_SHAPE_BOX
	_grass_for = Vector4.INF
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/drift.gdshader")
	m.set_shader_parameter("kind", k[0])
	m.set_shader_parameter("tint", k[7])
	var q := QuadMesh.new()
	q.size = Vector2(k[6], k[6])
	q.material = m
	mesh = q

# Places a little above the grass around a point, relative to it: dry, and at some distance from every street and house
static func grass_near(s: CitySimulation, at: Vector3, reach: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(90):
		var r := reach * sqrt((float(i) + 0.5) / 90.0)
		var p := at + Vector3(cos(float(i) * 2.4) * r, 0.0, sin(float(i) * 2.4) * r)
		p.y = TerrainField.sample_height(p.x, p.z)
		if p.y < TerrainField.WATER_LEVEL + 0.4 or s.roads.distance_to_roads(p, 24.0) < 24.0:
			continue
		var free := true
		for b in s.buildings_near(p, 80.0):
			if Vector2(b["pos"].x - p.x, b["pos"].z - p.z).length() < Vector2(float(b["w"]), float(b["d"])).length() * 0.5 + 8.0:
				free = false
				break
		if free:
			out.append(p - at + Vector3(0, 0.7 + fposmod(float(i) * 0.618, 1.0) * 2.2, 0))
	return out
