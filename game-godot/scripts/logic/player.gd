class_name Player
extends RefCounted
## A player: "me" or "opp". Same stat API as Unit (get_stat, kind), so the rules can read
## and hit "something with stats" without caring which one it is.  (JS: S.hp / S.max / S.sh)

var who: String
var hp := 0.0
var max_hp := 0.0
var shield := 0.0


func _init(player_who: String, start_hp: float) -> void:
	who = player_who
	hp = start_hp
	max_hp = start_hp


func kind() -> StringName:
	return &"player"


func get_stat(stat: String) -> float:
	match stat:
		"hp": return hp
		"maxhp": return max_hp
		"shield": return shield
	return 0.0  # players have no power


## A plain copy for the UI (see Game.snapshot).
func snapshot() -> Dictionary:
	return {"who": who, "hp": hp, "max_hp": max_hp, "shield": shield}
