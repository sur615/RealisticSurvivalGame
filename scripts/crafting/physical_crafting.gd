extends Node
## Resource gathering, inventory and crafting (axe, pickaxe, campfire, wall).

const MF = preload("res://scripts/world/material_factory.gd")
const CampfireScript = preload("res://scripts/crafting/campfire.gd")

signal message(text)
signal inventory_changed

const RECIPES: Dictionary = {
	"stone_axe": {"name": "Stone Axe", "cost": {"wood": 3, "stone": 2}, "kind": "tool"},
	"stone_pickaxe": {"name": "Stone Pickaxe", "cost": {"wood": 3, "stone": 3}, "kind": "tool"},
	"campfire": {"name": "Campfire", "cost": {"wood": 5, "stone": 3}, "kind": "place"},
	"wooden_wall": {"name": "Wooden Shelter Wall", "cost": {"wood": 6}, "kind": "place"},
}

const TOOL_DAMAGE: Dictionary = {
	"fists": {"tree": 1, "rock": 1},
	"stone_axe": {"tree": 3, "rock": 1},
	"stone_pickaxe": {"tree": 1, "rock": 3},
}

const TOOL_NAMES: Dictionary = {
	"fists": "Fists",
	"stone_axe": "Stone Axe",
	"stone_pickaxe": "Stone Pickaxe",
}

var items: Dictionary = {"wood": 0, "stone": 0}
var owned_tools: Dictionary = {"fists": true}
var equipped_tool: String = "fists"
var player = null
var stats = null
var world_root: Node = null


func setup(p, root: Node) -> void:
	player = p
	stats = p.stats
	world_root = root
	player.set_tool("fists")
	inventory_changed.emit()


func notify(text) -> void:
	message.emit(str(text))


func get_recipes() -> Dictionary:
	return RECIPES


func owns(tool_id: String) -> bool:
	return owned_tools.has(tool_id)


func can_afford(id: String) -> bool:
	var recipe: Dictionary = RECIPES[id]
	var cost: Dictionary = recipe["cost"]
	for k in cost.keys():
		if int(items.get(k, 0)) < int(cost[k]):
			return false
	return true


func cost_text(id: String) -> String:
	var recipe: Dictionary = RECIPES[id]
	var cost: Dictionary = recipe["cost"]
	var parts: Array = []
	for k in cost.keys():
		parts.append("%d %s" % [int(cost[k]), str(k).capitalize()])
	return "%s  (%s)" % [str(recipe["name"]), ", ".join(parts)]


func get_items_text() -> String:
	return "Wood: %d    Stone: %d    Tool: %s" % [int(items["wood"]), int(items["stone"]), str(TOOL_NAMES[equipped_tool])]


func equip(tool_id: String) -> void:
	if not owns(tool_id):
		return
	equipped_tool = tool_id
	player.set_tool(tool_id)
	message.emit("Equipped %s" % str(TOOL_NAMES[tool_id]))
	inventory_changed.emit()


# ------------------------------------------------------------ gathering

func on_hit(col, point: Vector3) -> void:
	if not is_instance_valid(col):
		return
	var kind: String = str(col.get_meta("kind", ""))
	if kind != "tree" and kind != "rock":
		return
	var dmg: int = int(TOOL_DAMAGE[equipped_tool][kind])
	var hp: int = int(col.get_meta("hp", 1)) - dmg
	var gain: int = 1
	if kind == "tree" and equipped_tool == "stone_axe":
		gain = 2
	if kind == "rock" and equipped_tool == "stone_pickaxe":
		gain = 2
	var res: String = "wood" if kind == "tree" else "stone"
	var chip_color: Color = Color(0.45, 0.3, 0.15) if kind == "tree" else Color(0.55, 0.55, 0.52)
	_spawn_chips(point, chip_color)
	if hp <= 0:
		gain += 2
		_remove_resource(col)
		message.emit("%s depleted!  +%d %s" % [kind.capitalize(), gain, res.capitalize()])
	else:
		col.set_meta("hp", hp)
		message.emit("+%d %s" % [gain, res.capitalize()])
	items[res] = int(items[res]) + gain
	inventory_changed.emit()


func on_interact(col) -> void:
	if col == null or not is_instance_valid(col):
		message.emit("Nothing to interact with.")
		return
	var kind: String = str(col.get_meta("kind", ""))
	match kind:
		"tree", "rock":
			player.request_attack()
		"bush":
			var uses: int = int(col.get_meta("uses", 1))
			stats.eat(18.0)
			uses -= 1
			if uses <= 0:
				_remove_resource(col)
				message.emit("Ate berries (+18 food). The bush is bare now.")
			else:
				col.set_meta("uses", uses)
				message.emit("Ate berries (+18 food)")
		"water":
			stats.drink(30.0)
			message.emit("You drank fresh water (+30 thirst)")
		"campfire":
			message.emit("The campfire keeps you warm and slowly heals you.")
		"wall":
			message.emit("A sturdy wooden wall.")
		_:
			message.emit("Nothing to interact with.")


func _remove_resource(col) -> void:
	if col.has_meta("mm"):
		var mm: MultiMesh = col.get_meta("mm")
		var idx: int = int(col.get_meta("idx"))
		mm.set_instance_transform(idx, Transform3D(Basis.from_scale(Vector3(0.001, 0.001, 0.001)), Vector3.ZERO))
	var node: Node = col as Node
	if node != null:
		node.queue_free()


func _spawn_chips(pos: Vector3, color: Color) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 10
	p.lifetime = 0.6
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5
	p.gravity = Vector3(0.0, -9.8, 0.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.06, 0.06, 0.06)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	bm.material = mat
	p.mesh = bm
	world_root.add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)


# ------------------------------------------------------------ crafting

func craft(id: String) -> void:
	if not RECIPES.has(id):
		return
	var recipe: Dictionary = RECIPES[id]
	var cost: Dictionary = recipe["cost"]
	if str(recipe["kind"]) == "tool" and owns(id):
		message.emit("You already own the %s." % str(recipe["name"]))
		return
	if not can_afford(id):
		message.emit("Not enough resources for %s." % str(recipe["name"]))
		return
	for k in cost.keys():
		items[k] = int(items[k]) - int(cost[k])
	if str(recipe["kind"]) == "tool":
		owned_tools[id] = true
		equip(id)
		message.emit("Crafted %s and equipped it." % str(recipe["name"]))
	else:
		_place(id)
		message.emit("Placed %s in front of you." % str(recipe["name"]))
	inventory_changed.emit()


func _place(id: String) -> void:
	var fwd: Vector3 = -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var base: Vector3 = player.global_position + fwd * 2.6
	var from: Vector3 = base + Vector3(0.0, 2.0, 0.0)
	var to: Vector3 = base + Vector3(0.0, -6.0, 0.0)
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, 1)
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(query)
	var pos: Vector3 = base
	if hit.has("position"):
		pos = hit["position"]
	if id == "campfire":
		var cf: Node3D = CampfireScript.new()
		world_root.add_child(cf)
		cf.global_position = pos
	else:
		var wall: StaticBody3D = _make_wall()
		world_root.add_child(wall)
		wall.global_position = pos + Vector3(0.0, 1.1, 0.0)
		wall.rotation.y = player.rotation.y


func _make_wall() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("kind", "wall")
	body.set_meta("label", "Wooden Wall")
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(3.0, 2.2, 0.25)
	mi.mesh = bm
	mi.material_override = MF.get_material("wood")
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = bm.size
	cs.shape = bs
	body.add_child(cs)
	return body
