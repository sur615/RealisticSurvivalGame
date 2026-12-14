extends Node3D
## Placeable campfire: stones, logs, GPU fire + smoke, flickering light, slow healing nearby.

const MF = preload("res://scripts/world/material_factory.gd")

var _light: OmniLight3D
var _t: float = 0.0
var _heal_timer: float = 0.0


func _ready() -> void:
	add_to_group("campfire")
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	body.set_meta("kind", "campfire")
	body.set_meta("label", "Campfire")
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.6
	cyl.height = 0.8
	cs.shape = cyl
	cs.position = Vector3(0.0, 0.4, 0.0)
	body.add_child(cs)
	add_child(body)

	for i in range(8):
		var a: float = TAU * float(i) / 8.0
		var s := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.13
		sm.height = 0.18
		sm.radial_segments = 8
		sm.rings = 4
		s.mesh = sm
		s.material_override = MF.get_material("rock")
		s.position = Vector3(cos(a) * 0.5, 0.07, sin(a) * 0.5)
		s.rotation.y = a
		add_child(s)

	for i in range(3):
		var a2: float = PI * float(i) / 3.0
		var l := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.06
		cm.bottom_radius = 0.07
		cm.height = 0.8
		cm.radial_segments = 6
		cm.rings = 1
		l.mesh = cm
		l.material_override = MF.get_material("bark")
		l.position = Vector3(0.0, 0.14, 0.0)
		l.rotation = Vector3(deg_to_rad(75.0), a2, 0.0)
		add_child(l)

	add_child(_make_fire())
	add_child(_make_smoke())

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.6, 0.25)
	_light.light_energy = 2.2
	_light.omni_range = 10.0
	_light.shadow_enabled = false
	_light.position = Vector3(0.0, 0.8, 0.0)
	add_child(_light)


func _make_fire() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Fire"
	p.amount = 36
	p.lifetime = 0.9
	p.position = Vector3(0.0, 0.25, 0.0)
	p.visibility_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 5, 4))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.18
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 12.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.3
	pm.gravity = Vector3(0.0, 0.8, 0.0)
	pm.scale_min = 0.5
	pm.scale_max = 1.0
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	ramp.colors = PackedColorArray([Color(1.0, 0.85, 0.35, 1.0), Color(1.0, 0.4, 0.1, 0.7), Color(0.3, 0.1, 0.05, 0.0)])
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	pm.color_ramp = ramp_tex
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.45, 0.45)
	q.material = MF.particle_material(true)
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _make_smoke() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Smoke"
	p.amount = 14
	p.lifetime = 2.4
	p.position = Vector3(0.0, 0.8, 0.0)
	p.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 8, 6))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.12
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 10.0
	pm.initial_velocity_min = 0.7
	pm.initial_velocity_max = 1.1
	pm.gravity = Vector3(0.0, 0.3, 0.0)
	pm.scale_min = 0.8
	pm.scale_max = 1.6
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 1.0])
	ramp.colors = PackedColorArray([Color(0.25, 0.25, 0.25, 0.35), Color(0.3, 0.3, 0.3, 0.0)])
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	pm.color_ramp = ramp_tex
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.6, 0.6)
	q.material = MF.particle_material(false)
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _process(delta: float) -> void:
	_t += delta
	_light.light_energy = 2.2 + sin(_t * 13.0) * 0.25 + sin(_t * 31.0) * 0.15
	_heal_timer += delta
	if _heal_timer >= 0.5:
		_heal_timer = 0.0
		var p = get_tree().get_first_node_in_group("player")
		if p != null and p.global_position.distance_to(global_position) < 5.0:
			p.stats.heal(0.6)
