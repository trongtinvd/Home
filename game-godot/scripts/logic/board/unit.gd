class_name Unit
extends BoardObject
## A creature on the board. Created by spells (Summon, Summon unit, unit cards) or spawned by
## the game stage (Game.reset_board). Drawn by ObjectPiece3D (token top-down, figure in the
## side view).   (JS: the {name, atk, hp, max, sh} objects in S.board)
##
## HP (2026-12-03): a unit doesn't store its HP. It has max_hp and a damage ledger, one
## entry per hit, and hp = max_hp − all the damage. So "3 from Fire Ball and 3×2 from Double
## Fire Ball" stays three separate entries (Inspector groups them by source). There is no
## healing: RemoveDamage takes entries off the ledger (newest first). See Ledger.
##   ledger entry = {amount, card_id, card_name, via: [capsule names], entry_id, play_no}
##     card_name / card_id: the spell-zone entry that was resolving (the source)
##     via: the capsules it went through (Double Fire Ball -> Fire Ball)

# Each stat has a setter: assigning it also emits `changed`.
## Passives (phase 4, 2026-12-04): power and max_hp READ as base + passive bonus, and
## ASSIGNING them sets the base. Rules.checkpoint() works the bonuses out (bonus below);
## nothing else should touch them. So every reader (log lines, 3D pieces, Value nodes) sees
## the stat with its passives, and code that sets a stat sets the printed one.
## The stats without passives (from the card, or set by the stage / tests).
var base_power := 0.0
var base_max_hp := 0.0
## What passives add right now: {"power": n, "maxhp": n}. Set by Rules.checkpoint.
var bonus := {"power": 0.0, "maxhp": 0.0}
var power := 0.0:
	get:
		return base_power + float(bonus.get("power", 0.0))
	set(value):
		base_power = value
		changed.emit()
var max_hp := 0.0:
	get:
		return base_max_hp + float(bonus.get("maxhp", 0.0))
	set(value):
		base_max_hp = value
		changed.emit()
var shield := 0.0:
	set(value):
		shield = value
		changed.emit()
## The damage ledger (see above). Change it with take_damage / remove_damage.
var damage: Array = []
## hp = max_hp (with passives) − total damage. Read-only: use take_damage / remove_damage.
var hp: float:
	get:
		return max_hp - Ledger.total(damage)

## Made from a unit card (2026-12-03): the card's name ("Cultist" for "Cultist #2"), the
## spell-zone entry that summoned it (card_id), its species and its ability instances
## {kind: "trigger" | "activate" | "passive", def: the ability from the card, source: "base", uses: 0}.
## Units from the basic Summon node or the stage have card_name "" and nothing else.
var card_name := ""
## The pool of the card it was made from ("premade" or ""): the spells its triggers cast
## follow that card's capsule rule (premade cards only capsule premade cards).
var pool := ""
var source_entry := -1
var types: Array = []
var abilities: Array = []


## Unit.new("Goblin", 3, 6): power 3, 6 HP.
func _init(unit_name := "", unit_power := 0.0, unit_hp := 0.0) -> void:
	super(unit_name)  # run BoardObject._init first (id, name)
	power = unit_power
	max_hp = unit_hp


func kind() -> StringName:
	return &"unit"


## Add a ledger entry. source = {card_id, card_name, via, entry_id, play_no} (Rules fills it).
func take_damage(amount: float, source: Dictionary = {}) -> void:
	var entry := source.duplicate()
	entry["amount"] = amount
	damage.append(entry)
	changed.emit()


## Take up to `amount` damage off the ledger, newest entries first. Returns how much went.
func remove_damage(amount: float) -> float:
	var removed := Ledger.remove(damage, amount)
	changed.emit()
	return removed


## Replace the passive bonuses (Rules.checkpoint). Emits `changed` only if they changed.
func set_bonus(b: Dictionary) -> void:
	var nb := {"power": float(b.get("power", 0.0)), "maxhp": float(b.get("maxhp", 0.0))}
	if nb != bonus:
		bonus = nb
		changed.emit()


func get_stat(stat: String) -> float:
	match stat:
		"hp": return hp
		"maxhp": return max_hp
		"shield": return shield
		"power": return power
	return 0.0


func snapshot() -> Dictionary:
	var d := super()  # BoardObject's fields, then the stats on top
	d.merge({"power": power, "hp": hp, "max_hp": max_hp, "shield": shield,
		"base_power": base_power, "base_max_hp": base_max_hp, "bonus": bonus.duplicate(),
		"damage": damage.duplicate(true), "card_name": card_name, "types": types.duplicate(),
		"abilities": abilities.duplicate(true)})
	return d
