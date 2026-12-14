extends Node
## 24h day/night cycle, sun/moon, sky colours, fog, stars and weather (clear / fog / rain).

enum Weather { CLEAR, FOGGY, RAIN }

@export var day_length: float = 720.0

var time_of_day: float = 9.0
var day_count: int = 1
var weather: int = Weather.CLEAR
var fog_amount: float = 0.0
var rain_amount: float = 0.0

var _weather_timer: float = 45.0
var _env: Environment
var _sky_mat: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _moon: DirectionalLight3D
var _player: Node3D
var _rain: GPUParticles3D
var _stars: MeshInstance3D
var _star_mat: StandardMaterial3D
var _ready_ok: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func setup(world_env: WorldEnvironment, sun: DirectionalLight3D, moon: DirectionalLight3D, player: Node3D) -> void:
	_sun = sun
	_moon = moon
	_player = player
	_rng.randomize()
	_env = world_env.environment
	if _env == null:
		_env = Environment.new()
		world_env.environment = _env
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sky_curve = 0.15
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 1.0
	_env.tonemap_white = 6.0
	_env.fog_enabled = true
	_env.fog_sun_scatter = 0.1
	_env.fog_aerial_perspective = 0.3
	_sun.shadow_enabled = true
	_sun.shadow_blur = 1.5
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_max_distance = 60.0
	_moon.shadow_enabled = false
	_moon.light_color = Color(0.55, 0.65, 1.0)
	_build_rain()
	_build_stars()
	_ready_ok = true
	_update_lighting()
	_follow_player()


func _process(delta: float) -> void:
	if not _ready_ok:
		return
	time_of_day += delta * 24.0 / day_length
	if time_of_day >= 24.0:
		time_of_day -= 24.0
		day_count += 1
	_update_weather(delta)
	_update_lighting()
	_follow_player()


func get_status_text() -> String:
	var h: int = int(time_of_day)
	var m: int = int((time_of_day - float(h)) * 60.0)
	var wname: String = "Clear"
	if rain_amount > 0.5:
		wname = "Rain"
	elif fog_amount > 0.5:
		wname = "Fog"
	return "Day %d   %02d:%02d   %s" % [day_count, h, m, wname]


func _update_weather(delta: float) -> void:
	_weather_timer -= delta
	if _weather_timer <= 0.0:
		_weather_timer = _rng.randf_range(60.0, 140.0)
		var roll: float = _rng.randf()
		if roll < 0.5:
			weather = Weather.CLEAR
		elif roll < 0.75:
			weather = Weather.FOGGY
		else:
			weather = Weather.RAIN
	var t_fog: float = 1.0 if weather == Weather.FOGGY else 0.0
	var t_rain: float = 1.0 if weather == Weather.RAIN else 0.0
	fog_amount = move_toward(fog_amount, t_fog, delta / 15.0)
	rain_amount = move_toward(rain_amount, t_rain, delta / 10.0)
	_rain.emitting = rain_amount > 0.02
	_rain.amount_ratio = clampf(rain_amount, 0.05, 1.0)


func _update_lighting() -> void:
	var hour_angle: float = (time_of_day - 6.0) * 15.0
	var elev: float = sin(deg_to_rad(hour_angle))
	_sun.rotation_degrees = Vector3(-hour_angle, 35.0, 0.0)
	_moon.rotation_degrees = Vector3(180.0 - hour_angle, 35.0, 0.0)

	var overcast: float = clampf(maxf(rain_amount, fog_amount * 0.6), 0.0, 1.0)
	var day: float = smoothstep(-0.12, 0.25, elev)
	var twilight: float = clampf(1.0 - absf(elev) / 0.28, 0.0, 1.0)

	# Colour temperature: orange at the horizon, warm white at noon.
	_sun.light_color = Color(1.0, 0.5, 0.24).lerp(Color(1.0, 0.96, 0.88), smoothstep(0.0, 0.5, elev))
	_sun.light_energy = smoothstep(-0.02, 0.3, elev) * 1.3 * (1.0 - 0.6 * overcast)
	_sun.visible = _sun.light_energy > 0.02
	_moon.light_energy = (1.0 - day) * 0.25 * (1.0 - 0.5 * overcast)
	_moon.visible = _moon.light_energy > 0.02

	var top: Color = Color(0.01, 0.014, 0.04).lerp(Color(0.22, 0.42, 0.78), day)
	top = top.lerp(Color(0.3, 0.27, 0.5), twilight * 0.5)
	var hor: Color = Color(0.02, 0.03, 0.06).lerp(Color(0.64, 0.76, 0.9), day)
	hor = hor.lerp(Color(0.98, 0.5, 0.22), twilight * 0.8)
	var grey: float = lerpf(0.05, 0.62, day)
	top = top.lerp(Color(grey * 0.6, grey * 0.63, grey * 0.68), overcast * 0.85)
	hor = hor.lerp(Color(grey * 0.8, grey * 0.82, grey * 0.85), overcast * 0.9)
	_sky_mat.sky_top_color = top
	_sky_mat.sky_horizon_color = hor
	_sky_mat.ground_horizon_color = hor
	_sky_mat.ground_bottom_color = top.darkened(0.5)

	_env.fog_light_color = hor
	_env.fog_density = lerpf(0.007, 0.05, fog_amount) + 0.012 * rain_amount

	var amb: Color = Color(0.05, 0.07, 0.13).lerp(Color(0.5, 0.55, 0.65), day)
	amb = amb.lerp(Color(0.5, 0.35, 0.3), twilight * 0.3)
	_env.ambient_light_color = amb
	_env.ambient_light_energy = lerpf(1.0, 0.8, overcast)

	var night: float = 1.0 - smoothstep(-0.2, 0.05, elev)
	var star_alpha: float = night * (1.0 - overcast)
	_star_mat.albedo_color = Color(1.0, 1.0, 1.0, star_alpha)
	_stars.visible = star_alpha > 0.02
	_stars.rotation_degrees = Vector3(0.0, 0.0, time_of_day * 15.0)


func _follow_player() -> void:
	if _player == null:
		return
	_rain.global_position = _player.global_position + Vector3(0.0, 11.0, 0.0)
	_stars.global_position = _player.global_position


func _build_rain() -> void:
	_rain = GPUParticles3D.new()
	_rain.name = "Rain"
	_rain.amount = 900
	_rain.lifetime = 0.6
	_rain.preprocess = 0.6
	_rain.visibility_aabb = AABB(Vector3(-16.0, -16.0, -16.0), Vector3(32.0, 32.0, 32.0))
	_rain.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(13.0, 0.5, 13.0)
	pm.direction = Vector3(0.0, -1.0, 0.0)
	pm.spread = 2.0
	pm.initial_velocity_min = 20.0
	pm.initial_velocity_max = 24.0
	pm.gravity = Vector3.ZERO
	_rain.process_material = pm
	var bm := BoxMesh.new()
	bm.size = Vector3(0.012, 0.5, 0.012)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.75, 0.82, 0.95, 0.45)
	bm.material = mat
	_rain.draw_pass_1 = bm
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain)


func _build_stars() -> void:
	var pts := PackedVector3Array()
	for i in range(700):
		var v: Vector3 = Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.1, 1.0), _rng.randf_range(-1.0, 1.0))
		if v.length() < 0.1:
			continue
		pts.append(v.normalized() * 220.0)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, arrays)
	_star_mat = StandardMaterial3D.new()
	_star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_star_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_star_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	_star_mat.use_point_size = true
	_star_mat.point_size = 2.5
	_star_mat.disable_fog = true
	mesh.surface_set_material(0, _star_mat)
	_stars = MeshInstance3D.new()
	_stars.name = "Stars"
	_stars.mesh = mesh
	_stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stars.extra_cull_margin = 16384.0
	add_child(_stars)
