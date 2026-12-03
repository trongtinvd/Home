class_name Targets
extends RefCounted
## Everything about targets: what can be picked, how a target is written in the log, and
## how the UI refers to one.  (JS: matchType, candidates, tname, nameOf, readStat)
##
## A target is one of:
##   Zone         a tile (Summon wants one)
##   BoardObject  something on a zone, also an object attached to another (a sword on a unit)
##   Player       "me" or "opp"
##   a spell      a card waiting on the spell zone (a Dictionary, see Game.queue; 2026-12-03):
##                it has HP, so Magic damage can hit it (the counter mechanic)
##   null         no target
##
## The UI never holds these live objects. It talks about targets with KEYS (strings):
## "zone:2:3", "obj:17", "player:me", "spell:12" (a card_id). key() and from_key() convert.

var game: Node  # the Game autoload (passed in, so tests could use another Game)
## Whose point of view "mine" / "enemy" (Object type, Value, Group stat) and You / Opponent
## are read from: the caster of the spell that is resolving (phase 2, 2026-12-04: the
## opponent's units cast spells too). Rules sets it; "me" outside a play.
var perspective := "me"


func _init(g: Node) -> void:
	game = g


# ---------- filters (the Object type glyph: side + kind) ----------

## "me" or "opp".
func side_of(t: Variant) -> String:
	if t is Player:
		return t.who
	if t is Zone:
		return "me" if t.is_mine() else "opp"
	if t is BoardObject:
		return t.side()
	if is_spell(t):
		return t.get("caster_side", "me")
	return ""


## Is t a spell waiting on the spell zone?
static func is_spell(t: Variant) -> bool:
	return t is Dictionary and t.has("card_id")


## Does target t fit filter f = {side, kind}?  (JS: matchType)
##   creature  a Unit (attached ones too, e.g. a pilot)
##   player    a Player
##   unit      a Unit or a Player
##   empty     a Zone without units (other objects, like fire, may lie there)
##   zone      any Zone
##   spell     a spell on the spell zone
##   any       anything: zone, object, player or spell
func matches(t: Variant, f: Dictionary) -> bool:
	if t == null:
		return false
	var side: String = f.get("side", "any")
	if side != "any" and (side == "mine") != (side_of(t) == perspective):
		return false
	match f.get("kind", "any"):
		"creature": return t is Unit
		"player": return t is Player
		"unit": return t is Unit or t is Player
		"empty": return t is Zone and not t.has_unit()
		"zone": return t is Zone
		"spell": return is_spell(t)
		"any": return true
	return false


## Every target on the field that fits f: zones, objects (attachments included), players and
## the spells waiting on the spell zone (top one first).  (JS: candidates)
func candidates(f: Dictionary) -> Array:
	var all: Array = []
	all.append_array(game.board.zones())
	all.append_array(game.board.all_objects())
	all.append(game.players.opp)
	all.append(game.players.me)
	for i in range(game.queue.size() - 1, -1, -1):
		all.append(game.queue[i])
	return all.filter(func(t): return matches(t, f))


# ---------- keys: how the UI names a target ----------

func key(t: Variant) -> String:
	if t is Zone:
		return "zone:%d:%d" % [t.row, t.col]
	if t is BoardObject:
		return "obj:%d" % t.object_id
	if t is Player:
		return "player:" + t.who
	if is_spell(t):
		return "spell:%d" % t.card_id
	return ""


## The live target for a key, or null if it doesn't exist (any more).
func from_key(k: String) -> Variant:
	var parts := k.split(":")
	match parts[0]:
		"zone":
			return game.board.zone(int(parts[1]), int(parts[2]))
		"obj":
			for o in game.board.all_objects():
				if o.object_id == int(parts[1]):
					return o
		"player":
			return game.players.get(parts[1])
		"spell":
			for c in game.queue:
				if c.card_id == int(parts[1]):
					return c
	return null


# ---------- reading a target ----------

## How a target is written in the log: "Goblin", "you", "zone my back row #1".  (JS: tname)
func describe(t: Variant) -> String:
	if t == null:
		return tr("TARGET_NOTHING")
	if t is Player:
		return tr("TARGET_YOU" if t.who == "me" else "TARGET_OPPONENT")
	if t is Zone:
		return tr("TARGET_ZONE").format({"row": tr(game.NAMES[t.row]).to_lower(), "n": t.col + 1})
	if is_spell(t):
		return tr("TARGET_SPELL").format({"name": t.name})
	return t.name


## The name a String node reads.  (JS: nameOf) A zone gives the name of its first unit.
func name_of(t: Variant) -> String:
	if t is Player:
		return tr("FACE_YOU" if t.who == "me" else "FACE_OPPONENT")
	if t is Zone:
		var u: Unit = t.first_unit()
		return u.name if u else ""
	if t is BoardObject or is_spell(t):
		return t.name
	return ""


## A stat a Value node reads.  (JS: readStat) A zone gives the stat of its first unit.
func read_stat(t: Variant, stat: String) -> float:
	if t is Zone:
		var u: Unit = t.first_unit()
		return u.get_stat(stat) if u else 0.0
	if t is Player or t is BoardObject:
		return t.get_stat(stat)
	if is_spell(t):
		return spell_stat(t, stat)
	return 0.0


## HP / max HP of a spell on the spell zone (it has no power or shield).
static func spell_stat(c: Dictionary, stat: String) -> float:
	match stat:
		"hp": return float(c.get("max_hp", 0)) - Ledger.total(c.get("damage", []))
		"maxhp": return float(c.get("max_hp", 0))
	return 0.0


## Every Unit on the board on a side: "enemy", "mine" or "all" (seen from `perspective`).
## Attached units count too.
func creatures(group: String) -> Array:
	return game.board.all_objects().filter(func(o):
		return o is Unit and (group == "all" or (o.side() == perspective) == (group == "mine")))


## The other player's side.
static func other(side: String) -> String:
	return "opp" if side == "me" else "me"

