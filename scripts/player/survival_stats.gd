extends Node
## Health, hunger, thirst and stamina.

signal died

const MAX_VALUE: float = 100.0
const HUNGER_RATE: float = 0.14
const THIRST_RATE: float = 0.2

var health: float = 100.0
var hunger: float = 100.0
var thirst: float = 100.0
var stamina: float = 100.0
var sprinting: bool = false
var exhausted: bool = false
var dead: bool = false

var _stamina_delay: float = 0.0


func _process(delta: float) -> void:
	if dead:
		return
	var drain: float = 1.8 if sprinting else 1.0
	hunger = maxf(0.0, hunger - HUNGER_RATE * drain * delta)
	thirst = maxf(0.0, thirst - THIRST_RATE * drain * delta)

	if sprinting:
		stamina -= 16.0 * delta
		_stamina_delay = 1.0
	elif _stamina_delay > 0.0:
		_stamina_delay -= delta
	else:
		var regen: float = 12.0
		if hunger <= 0.0 or thirst <= 0.0:
			regen = 4.0
		stamina = minf(MAX_VALUE, stamina + regen * delta)
	if stamina <= 0.0:
		stamina = 0.0
		exhausted = true
	if exhausted and stamina >= 25.0:
		exhausted = false

	var dmg: float = 0.0
	if hunger <= 0.0:
		dmg += 1.2
	if thirst <= 0.0:
		dmg += 1.8
	if dmg > 0.0:
		health -= dmg * delta
	elif hunger > 40.0 and thirst > 40.0:
		health = minf(MAX_VALUE, health + 0.7 * delta)
	if health <= 0.0:
		health = 0.0
		dead = true
		died.emit()


func use_stamina(amount: float) -> void:
	stamina = maxf(0.0, stamina - amount)
	_stamina_delay = 1.0


func eat(amount: float) -> void:
	hunger = minf(MAX_VALUE, hunger + amount)


func drink(amount: float) -> void:
	thirst = minf(MAX_VALUE, thirst + amount)


func heal(amount: float) -> void:
	health = minf(MAX_VALUE, health + amount)
