extends CharacterBody3D
## First-person survival controller: walk, sprint, jump, crouch, head-bob,
## camera tilt/sway, procedural hand + tool swing animation.

const MF = preload("res://scripts/world/material_factory.gd")

signal hit_target(collider, point)
signal interact_target(collider)
signal notice(text)

const WALK_SPEED: float = 4.2
const SPRINT_SPEED: float = 7.2
const CROUCH_SPEED: float = 2.2
const JUMP_VELOCITY: float = 6.2
const GRAVITY: float = 20.0
const GROUND_ACCEL: float = 38.0
const AIR_ACCEL: float = 10.0
const STAND_HEIGHT: float = 1.8
const CROUCH_HEIGHT: float = 1.15
const EYE_STAND: float = 1.62
const EYE_CROUCH: float = 1.0
const SWING_TIME: float = 0.42
const HAND_BASE: Vector3 = Vector3(0.32, -0.3, -0.5)

var move_input: Vector2 = Vector2.ZERO
var look_delta: Vector2 = Vector2.ZERO
var wants_sprint: bool = false
var wants_jump: bool = false
var look_sensitivity: float = 0.0042
var water_level: float = -1.2
var equipped_tool: String = "fists"
var crouching: bool = false
var sprinting: bool = false
var target_name: String = ""

var _swing_t: float = -1.0
var _swing_hit_done: bool = false
var _bob_time: float = 0.0
var _sway: Vector2 = Vector2.ZERO
var _last_input: Vector2 = Vector2.ZERO
var _capsule: CapsuleShape3D

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var ray: RayCast3D = $Head/Camera3D/RayCast3D
@onready var hand: Node3D = $Head/Camera3D/Hand
@onready var tool_holder: Node3D = $Head/Camera3D/Hand/ToolHolder
@onready var shape_node: CollisionShape3D = $CollisionShape3D
@onready var stats = $Stats


func _ready() -> void:
	_capsule = shape_node.shape as CapsuleShape3D
	_build_arm()
	set_tool("fists")


func _build_arm() -> void:
	var skin: Material = MF.get_material("skin")
	var arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.11, 0.11, 0.6)
	arm.mesh = am
	arm.material_override = skin
	arm.position = Vector3(0.0, -0.1, 0.3)
	arm.rotation = Vector3(deg_to_rad(-18.0), 0.0, 0.0)
	arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hand.add_child(arm)
	var fist := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.075
	fm.height = 0.15
	fm.radial_segments = 10
	fm.rings = 6
	fist.mesh = fm
	fist.material_override = skin
	fist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hand.add_child(fist)


func set_tool(tool_name: String) -> void:
	equipped_tool = tool_name
	for c in tool_holder.get_children():
		c.queue_free()
	if tool_name == "fists":
		return
	var handle := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.022
	hm.bottom_radius = 0.028
	hm.height = 0.7
	hm.radial_segments = 8
	handle.mesh = hm
	handle.material_override = MF.get_material("wood")
	handle.position = Vector3(0.0, 0.3, 0.0)
	handle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tool_holder.add_child(handle)
	var blade := MeshInstance3D.new()
	var bm := BoxMesh.new()
	if tool_name == "stone_axe":
		bm.size = Vector3(0.04, 0.15, 0.22)
		blade.position = Vector3(0.0, 0.6, -0.09)
	else:
		bm.size = Vector3(0.04, 0.05, 0.5)
		blade.position = Vector3(0.0, 0.62, 0.0)
	blade.mesh = bm
	blade.material_override = MF.get_material("rock")
	blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tool_holder.add_child(blade)
	tool_holder.rotation_degrees = Vector3(-12.0, 0.0, 0.0)


# ------------------------------------------------------------ actions

func toggle_crouch() -> void:
	if crouching:
		if not test_move(global_transform, Vector3(0.0, 0.8, 0.0)):
			crouching = false
	else:
		crouching = true


func request_attack() -> void:
	if _swing_t >= 0.0 or stats.dead:
		return
	if stats.stamina < 3.0:
		notice.emit("Too tired to swing!")
		return
	stats.use_stamina(3.0)
	_swing_t = 0.0
	_swing_hit_done = false


func request_interact() -> void:
	if stats.dead:
		return
	var col: Object = null
	if ray.is_colliding():
		col = ray.get_collider()
	interact_target.emit(col)


func _do_hit() -> void:
	if ray.is_colliding():
		hit_target.emit(ray.get_collider(), ray.get_collision_point())


func _unhandled_key_input(event: InputEvent) -> void:
	var k: InputEventKey = event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_SPACE:
			wants_jump = true
		KEY_C:
			toggle_crouch()
		KEY_E:
			request_interact()
		KEY_F:
			request_attack()


func _get_move_vector() -> Vector2:
	var v: Vector2 = move_input
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		v.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		v.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		v.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		v.x += 1.0
	return v.limit_length(1.0)


# ------------------------------------------------------------ physics

func _physics_process(delta: float) -> void:
	var is_dead: bool = stats.dead
	var input_vec: Vector2 = Vector2.ZERO
	if not is_dead:
		input_vec = _get_move_vector()
	_last_input = input_vec
	var moving: bool = input_vec.length() > 0.25
	var sprint_wanted: bool = wants_sprint or Input.is_key_pressed(KEY_SHIFT)
	var can_sprint: bool = moving and not crouching and not is_dead and not stats.exhausted and stats.stamina > 1.0
	sprinting = sprint_wanted and can_sprint
	stats.sprinting = sprinting

	var speed: float = WALK_SPEED
	if crouching:
		speed = CROUCH_SPEED
	elif sprinting:
		speed = SPRINT_SPEED
	if global_position.y < water_level - 0.4:
		speed *= 0.6

	var dir: Vector3 = global_transform.basis * Vector3(input_vec.x, 0.0, input_vec.y)
	var accel: float = GROUND_ACCEL if is_on_floor() else AIR_ACCEL
	velocity.x = move_toward(velocity.x, dir.x * speed, accel * delta)
	velocity.z = move_toward(velocity.z, dir.z * speed, accel * delta)
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if wants_jump:
		wants_jump = false
		if is_on_floor() and not is_dead and not crouching and stats.stamina >= 8.0:
			velocity.y = JUMP_VELOCITY
			stats.use_stamina(8.0)

	move_and_slide()

	global_position.x = clampf(global_position.x, -60.0, 60.0)
	global_position.z = clampf(global_position.z, -60.0, 60.0)
	if global_position.y < -25.0:
		global_position = Vector3(0.0, 3.0, 0.0)
		velocity = Vector3.ZERO

	if ray.is_colliding():
		var c: Object = ray.get_collider()
		if c != null:
			target_name = str(c.get_meta("label", ""))
		else:
			target_name = ""
	else:
		target_name = ""


# ------------------------------------------------------------ visuals

func _swing_angle(t: float) -> float:
	if t < 0.3:
		return lerpf(0.0, 0.7, t / 0.3)
	elif t < 0.5:
		return lerpf(0.7, -0.9, (t - 0.3) / 0.2)
	return lerpf(-0.9, 0.0, (t - 0.5) / 0.5)


func _process(delta: float) -> void:
	# Look
	rotate_y(-look_delta.x * look_sensitivity)
	head.rotation.x = clampf(head.rotation.x - look_delta.y * look_sensitivity, -1.45, 1.45)
	var look_vel: Vector2 = look_delta
	look_delta = Vector2.ZERO
	var sway_target: Vector2 = Vector2(clampf(look_vel.x * 0.012, -0.1, 0.1), clampf(look_vel.y * 0.012, -0.1, 0.1))
	_sway = _sway.lerp(sway_target, minf(1.0, delta * 8.0))

	# Crouch height and eye level
	var target_h: float = CROUCH_HEIGHT if crouching else STAND_HEIGHT
	_capsule.height = lerpf(_capsule.height, target_h, minf(1.0, delta * 10.0))
	shape_node.position.y = _capsule.height * 0.5
	var eye: float = EYE_CROUCH if crouching else EYE_STAND
	head.position.y = lerpf(head.position.y, eye, minf(1.0, delta * 10.0))

	# Head bob, strafe tilt, sprint FOV
	var horiz: float = Vector2(velocity.x, velocity.z).length()
	var bob_target: Vector3 = Vector3.ZERO
	if is_on_floor() and horiz > 0.5:
		_bob_time += delta * horiz * 1.9
		var amp: float = 0.02 + horiz * 0.004
		bob_target = Vector3(cos(_bob_time * 0.5) * amp * 0.6, sin(_bob_time) * amp, 0.0)
	camera.position = camera.position.lerp(bob_target, minf(1.0, delta * 10.0))
	camera.rotation.z = lerpf(camera.rotation.z, -_last_input.x * 0.035, minf(1.0, delta * 6.0))
	var fov_target: float = 82.0 if sprinting else 75.0
	camera.fov = lerpf(camera.fov, fov_target, minf(1.0, delta * 6.0))

	# Hand / tool swing
	var swing_angle: float = 0.0
	if _swing_t >= 0.0:
		_swing_t += delta / SWING_TIME
		if not _swing_hit_done and _swing_t >= 0.42:
			_swing_hit_done = true
			_do_hit()
		if _swing_t >= 1.0:
			_swing_t = -1.0
		else:
			swing_angle = _swing_angle(_swing_t)
	var reach: float = absf(swing_angle)
	hand.position = HAND_BASE + Vector3(bob_target.x * 0.6, bob_target.y * 0.6 - reach * 0.05, -reach * 0.08)
	hand.rotation = Vector3(swing_angle + _sway.y, -_sway.x, 0.0)
