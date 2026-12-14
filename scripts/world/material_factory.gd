extends RefCounted
## Procedural PBR materials. No external texture files are required.

static var _cache: Dictionary = {}


static func get_material(key: String) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	var m: StandardMaterial3D = _build(key)
	_cache[key] = m
	return m


static func _color_tex(seed_val: int, freq: float, offsets: PackedFloat32Array, colors: PackedColorArray, size: int = 256, octaves: int = 4) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = seed_val
	n.frequency = freq
	n.fractal_octaves = octaves
	var g := Gradient.new()
	g.offsets = offsets
	g.colors = colors
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.noise = n
	t.color_ramp = g
	return t


static func _normal_tex(seed_val: int, freq: float, bump: float, size: int = 256, octaves: int = 3) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = seed_val
	n.frequency = freq
	n.fractal_octaves = octaves
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.noise = n
	t.as_normal_map = true
	t.bump_strength = bump
	return t


static func _two(c1: Color, c2: Color) -> Array:
	return [PackedFloat32Array([0.0, 1.0]), PackedColorArray([c1, c2])]


static func _build(key: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	match key:
		"terrain":
			var r: Array = _two(Color(0.6, 0.6, 0.58), Color(1.0, 1.0, 1.0))
			m.albedo_texture = _color_tex(11, 0.035, r[0], r[1])
			m.vertex_color_use_as_albedo = true
			m.normal_enabled = true
			m.normal_texture = _normal_tex(12, 0.06, 6.0)
			m.roughness = 0.96
		"bark":
			var r: Array = _two(Color(0.15, 0.09, 0.05), Color(0.36, 0.24, 0.13))
			m.albedo_texture = _color_tex(21, 0.05, r[0], r[1])
			m.normal_enabled = true
			m.normal_texture = _normal_tex(22, 0.05, 9.0)
			m.roughness = 0.92
			m.uv1_scale = Vector3(5.0, 1.2, 1.0)
		"leaf_pine":
			var r: Array = _two(Color(0.04, 0.15, 0.06), Color(0.12, 0.3, 0.12))
			m.albedo_texture = _color_tex(31, 0.07, r[0], r[1])
			m.normal_enabled = true
			m.normal_texture = _normal_tex(32, 0.1, 4.0)
			m.roughness = 0.85
			m.uv1_scale = Vector3(2.0, 2.0, 1.0)
		"leaf_oak":
			var r: Array = _two(Color(0.12, 0.24, 0.05), Color(0.32, 0.47, 0.12))
			m.albedo_texture = _color_tex(41, 0.07, r[0], r[1])
			m.normal_enabled = true
			m.normal_texture = _normal_tex(42, 0.1, 4.0)
			m.roughness = 0.8
			m.uv1_scale = Vector3(2.0, 2.0, 1.0)
		"rock":
			var offs: PackedFloat32Array = PackedFloat32Array([0.0, 0.5, 0.62, 1.0])
			var cols: PackedColorArray = PackedColorArray([Color(0.27, 0.27, 0.26), Color(0.46, 0.46, 0.44), Color(0.22, 0.34, 0.15), Color(0.33, 0.46, 0.2)])
			m.albedo_texture = _color_tex(51, 0.04, offs, cols)
			m.normal_enabled = true
			m.normal_texture = _normal_tex(52, 0.05, 10.0)
			m.roughness = 0.93
			m.uv1_scale = Vector3(2.0, 2.0, 1.0)
		"wood":
			var r: Array = _two(Color(0.36, 0.22, 0.11), Color(0.56, 0.39, 0.21))
			m.albedo_texture = _color_tex(61, 0.06, r[0], r[1])
			m.normal_enabled = true
			m.normal_texture = _normal_tex(62, 0.08, 5.0)
			m.roughness = 0.85
			m.uv1_scale = Vector3(5.0, 1.0, 1.0)
		"grass":
			var r: Array = _two(Color(0.14, 0.34, 0.07), Color(0.42, 0.62, 0.16))
			m.albedo_texture = _color_tex(71, 0.08, r[0], r[1], 128)
			m.roughness = 0.9
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"bush":
			var r: Array = _two(Color(0.08, 0.24, 0.07), Color(0.22, 0.42, 0.1))
			m.albedo_texture = _color_tex(81, 0.09, r[0], r[1], 128)
			m.roughness = 0.85
		"berry":
			m.albedo_color = Color(0.72, 0.05, 0.1)
			m.roughness = 0.35
		"skin":
			m.albedo_color = Color(0.86, 0.66, 0.52)
			m.roughness = 0.6
		"water":
			m.albedo_color = Color(0.07, 0.22, 0.3, 0.74)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.05
			m.metallic = 0.15
			m.metallic_specular = 0.9
			m.normal_enabled = true
			m.normal_texture = _normal_tex(91, 0.03, 6.0)
			m.normal_scale = 0.6
			m.uv1_scale = Vector3(14.0, 14.0, 1.0)
		_:
			m.albedo_color = Color(0.6, 0.6, 0.6)
	return m


static func soft_circle() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 64
	t.height = 64
	return t


static func particle_material(additive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = soft_circle()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.particles_anim_h_frames = 1
	m.particles_anim_v_frames = 1
	m.particles_anim_loop = false
	return m
