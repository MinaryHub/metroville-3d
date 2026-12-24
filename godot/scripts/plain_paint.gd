class_name PlainPaint extends RefCounted

# Every material costs a draw call of its own, and a town is full of plain coloured ones: concrete, aluminium, kerbs, railings,
# awnings. On phones the merged models carry those colours on their vertices instead and are drawn in one go with one material.
# COLOR = albedo (sRGB); its alpha holds how metallic (3 bits) and how rough (5 bits) the surface is.

static var on := false                    # set by the renderer for the phones' OpenGL build
static var _mat: ShaderMaterial
static var _tones: Dictionary = {}        # material (instance id) -> Color; a < 0: keeps a draw of its own

static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/plain_paint.gdshader")
	return _mat

# The vertex colour that stands in for this material, a < 0 if none can (textures, glow, glass, two-sided sheets)
static func tone(m: Material) -> Color:
	if not on or not (m is StandardMaterial3D):
		return Color(0, 0, 0, -1)
	var id := m.get_instance_id()
	if not _tones.has(id):
		var s: StandardMaterial3D = m
		var c := Color(0, 0, 0, -1)
		if s.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not s.emission_enabled and s.albedo_texture == null \
				and s.cull_mode == BaseMaterial3D.CULL_BACK and not s.vertex_color_use_as_albedo and not s.normal_enabled \
				and s.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL and s.next_pass == null and s.render_priority == 0:
			c = s.albedo_color
			c.a = float(roundi(s.metallic * 7.0) * 32 + roundi(s.roughness * 31.0)) / 255.0
		_tones[id] = c
	return _tones[id]

# Paints the merged arrays: runs = [[vertices, tone], ...] in the order the pieces were appended
static func apply(arr: Array, runs: Array) -> void:
	var col := PackedColorArray()
	for r in runs:
		var c := PackedColorArray()
		c.resize(r[0])
		c.fill(r[1])
		col.append_array(c)
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_TEX_UV] = null         # (plain colours need no place on the surface)
	arr[Mesh.ARRAY_TEX_UV2] = null
