class_name Unit
extends BoardObject
## A creature on the board. Created by spells (Summon) or spawned by the game stage
## (Game.reset_board). Drawn by ObjectPiece3D (token top-down, figure in the side view).
##   (JS: the {name, atk, hp, max, sh} objects in S.board)

# Each stat has a setter: assigning it (unit.hp -= 3) also emits `changed`.
var power := 0.0:
	set(value):
		power = value
		changed.emit()
var hp := 0.0:
	set(value):
		hp = value
		changed.emit()
var max_hp := 0.0:
	set(value):
		max_hp = value
		changed.emit()
var shield := 0.0:
	set(value):
		shield = value
		changed.emit()


## Unit.new("Goblin", 3, 6): power 3, 6 HP (max HP = HP).
func _init(unit_name := "", unit_power := 0.0, unit_hp := 0.0) -> void:
	super(unit_name)  # run BoardObject._init first (id, name)
	power = unit_power
	hp = unit_hp
	max_hp = unit_hp


func kind() -> StringName:
	return &"unit"


func get_stat(stat: String) -> float:
	match stat:
		"hp": return hp
		"maxhp": return max_hp
		"shield": return shield
		"power": return power
	return 0.0


func snapshot() -> Dictionary:
	var d := super()  # BoardObject's fields, then the stats on top
	d.merge({"power": power, "hp": hp, "max_hp": max_hp, "shield": shield})
	return d
