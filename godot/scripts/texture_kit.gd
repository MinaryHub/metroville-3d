class_name TextureKit
extends RefCounted

# Engine-generated textures (FastNoiseLite -> NoiseTexture2D, GradientTexture2D): seamless, mipmapped
# normal/height maps without shipping image assets. Generated on a worker thread by the engine.

static var _cache: Dictionary = {}

static func _noise(freq: float, octaves: int, seed_v: int, ntype: int = FastNoiseLite.TYPE_SIMPLEX_SMOOTH) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.noise_type = ntype
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	n.seed = seed_v
	return n

static func normal_map(key: String, freq: float, octaves: int, bump: float, size: int = 512, seed_v: int = 1, ntype: int = FastNoiseLite.TYPE_SIMPLEX_SMOOTH) -> NoiseTexture2D:
	if _cache.has(key):
		return _cache[key]
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.seamless_blend_skirt = 0.15
	t.as_normal_map = true
	t.bump_strength = bump
	t.generate_mipmaps = true
	t.noise = _noise(freq, octaves, seed_v, ntype)
	_cache[key] = t
	return t

static func height_map(key: String, freq: float, octaves: int, size: int = 512, seed_v: int = 1, ntype: int = FastNoiseLite.TYPE_SIMPLEX_SMOOTH) -> NoiseTexture2D:
	if _cache.has(key):
		return _cache[key]
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.generate_mipmaps = true
	t.noise = _noise(freq, octaves, seed_v, ntype)
	_cache[key] = t
	return t

# Water: small ripples & larger swell
static func water_ripples() -> NoiseTexture2D:
	return normal_map("water_ripple", 0.012, 4, 6.0, 512, 11)

static func water_swell() -> NoiseTexture2D:
	return normal_map("water_swell", 0.006, 3, 4.0, 512, 23)

# Terrain: grass tufts & rock strata
static func grass_normal() -> NoiseTexture2D:
	return normal_map("grass_n", 0.035, 5, 10.0, 512, 5, FastNoiseLite.TYPE_CELLULAR)

static func rock_normal() -> NoiseTexture2D:
	return normal_map("rock_n", 0.02, 6, 16.0, 512, 9, FastNoiseLite.TYPE_PERLIN)

static func ground_detail() -> NoiseTexture2D:
	return height_map("ground_h", 0.018, 5, 512, 3)

# Asphalt aggregate
static func asphalt_normal() -> NoiseTexture2D:
	return normal_map("asphalt_n", 0.09, 3, 5.0, 512, 31, FastNoiseLite.TYPE_VALUE_CUBIC)

# Soft radial puff for smoke / steam particles
static func soft_puff() -> GradientTexture2D:
	if _cache.has("puff"):
		return _cache["puff"]
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.55))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	_cache["puff"] = t
	return t

# Weathering for plain surfaces: pale mottled grain (multiplies the material colour)
static func surface_stains() -> NoiseTexture2D:
	if _cache.has("stains"):
		return _cache["stains"]
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.generate_mipmaps = true
	t.noise = _noise(0.009, 7, 47)
	var g := Gradient.new()
	g.set_color(0, Color(0.76, 0.755, 0.74))
	g.set_color(1, Color(1.0, 1.0, 1.0))
	t.color_ramp = g
	_cache["stains"] = t
	return t

# Leaf cluster / conifer branch cards (greyscale shade in RGB, coverage in A), painted once at start-up
static func leaf_card(needles: bool) -> ImageTexture:
	var key := "needles" if needles else "leaves"
	if _cache.has(key):
		return _cache[key]
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.72, 0.72, 0.72, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	if needles:
		# a drooping bough: v = 0 at the trunk, twigs fan out to both sides and thin out toward the tip
		for k in range(46):
			var v0 := rng.randf_range(0.02, 0.92)
			var side := -1.0 if k % 2 == 0 else 1.0
			var ln := (1.0 - v0 * 0.82) * rng.randf_range(0.34, 0.50)
			var sh := rng.randf_range(0.52, 1.0)
			for s in range(48):
				var u := float(s) / 47.0
				var px := (0.5 + side * ln * u) * n
				var py := (v0 + 0.16 * u + 0.03 * sin(u * 9.0 + k)) * n
				var half := 2 + int(3.4 * (1.0 - u))
				for dy in range(-half, half + 1):
					var x := int(px)
					var y := int(py) + dy
					if x >= 0 and x < n and y >= 0 and y < n and (s + dy) % 3 != 0:
						var c := sh * (0.82 + 0.18 * (1.0 - absf(dy) / float(half + 1)))
						img.set_pixel(x, y, Color(c, c, c, 1.0))
	else:
		for k in range(120):
			var a := rng.randf() * TAU
			var rr := sqrt(rng.randf()) * 0.40 * n
			var cx := n * 0.5 + cos(a) * rr
			var cy := n * 0.5 + sin(a) * rr
			var la := rng.randf() * TAU
			var l := rng.randf_range(5.0, 9.0)
			var w := l * rng.randf_range(0.42, 0.62)
			var sh := rng.randf_range(0.48, 1.0)
			for y in range(int(cy - l) - 1, int(cy + l) + 2):
				for x in range(int(cx - l) - 1, int(cx + l) + 2):
					if x < 0 or y < 0 or x >= n or y >= n:
						continue
					var dx := float(x) - cx
					var dy := float(y) - cy
					var u := dx * cos(la) + dy * sin(la)
					var v := -dx * sin(la) + dy * cos(la)
					if (u * u) / (l * l) + (v * v) / (w * w) < 1.0:
						var c := sh * (0.86 if absf(v) < 0.7 else 1.0)
						img.set_pixel(x, y, Color(c, c, c, 1.0))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t
