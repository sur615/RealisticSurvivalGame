extends Node3D
## Wires the world, player, crafting, time controller and HUD together.

@onready var world = $World
@onready var time_ctl = $TimeController
@onready var player = $Player
@onready var crafting = $Crafting
@onready var hud = $HUD
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var sun: DirectionalLight3D = $Sun
@onready var moon: DirectionalLight3D = $Moon


func _ready() -> void:
	Engine.max_fps = 60
	world.generate()
	player.global_position = world.get_spawn_position()
	player.water_level = world.water_level
	time_ctl.setup(world_env, sun, moon, player)
	crafting.setup(player, self)
	player.hit_target.connect(crafting.on_hit)
	player.interact_target.connect(crafting.on_interact)
	player.notice.connect(crafting.notify)
	player.stats.died.connect(_on_player_died)
	hud.setup(player, crafting, time_ctl)
	hud.show_message("Gather wood and stone, then open CRAFT.")


func _on_player_died() -> void:
	hud.show_message("You died. Respawning...")
	await get_tree().create_timer(3.0).timeout
	get_tree().reload_current_scene()
