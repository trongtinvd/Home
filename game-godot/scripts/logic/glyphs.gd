extends Node
## Glyph data: every node type a card can use, its parameters, its inputs, and the label helpers.
## Port of js/glyphs.js. Registered as the autoload "Glyphs", so any script can write Glyphs.make(...).
##
## Every node is a function: it reads the nodes right below it as its inputs (in order) and gives back one result.
## Abilities give back 1 (success) or 0 (fail). Targets give back a target. Values give back a number or text.
##
## A node on a card is a plain Dictionary: { "id": "value", "p": { "mode": "num", "num": 3 } }
## That is the same shape as the web version, so saved and exported cards stay compatible.


## Categories, in palette order: [id, title].  (JS: CATS)
const CATS := [["effect", "Effects"], ["target", "Targets"], ["value", "Values"]]

## Category colors (from base.css), for chips and the palette.
const CAT_COLORS := {
	"effect": Color("#e5534b"),
	"target": Color("#4c9aff"),
	"value": Color("#f778ba"),
}

## Every node type: id -> { n = name, c = category, d = description }.  (JS: G, filled by def())
## Dictionaries keep insertion order, so this is also the palette order.
const DEFS := {
	"summon": {"n": "Summon", "c": "effect", "d": "Summon(Zone, Name, Power, HP). Creates a creature on the Zone target. Fails if there is no target or it is not an empty zone (a player, or a zone with a creature). Power and HP are rounded down; with 0 or less HP it enters and dies at once."},
	"magicdmg": {"n": "Magic damage", "c": "effect", "d": "Magic damage(Target, Damage). Deals Damage (rounded down) to the target. Fails if there is no target or it is an empty zone. 0 damage still counts as a success."},
	"then": {"n": "Then", "c": "effect", "d": "Then(A, B). Runs ability A; only if it succeeds runs ability B. Succeeds only if both succeed. Can be nested: Then, Then, A, B, C."},
	"manual": {"n": "Target", "c": "target", "d": "Gives a target you pick. Without an Object type below it, anything can be picked (any zone, object or player)."},
	"auto": {"n": "Auto target", "c": "target", "d": "Gives a random target from anything (any zone, object or player). An Object type below it limits what it can pick."},
	"tme": {"n": "Me", "c": "target", "d": "Gives you (your player) as the target."},
	"topp": {"n": "Opponent", "c": "target", "d": "Gives the opponent (their player) as the target."},
	"copyt": {"n": "Copy target", "c": "target", "d": "Gives the most recent target already picked on this card, without picking again. Nothing picked yet: no target."},
	"objtype": {"n": "Object type", "c": "target", "d": "Optional input of Target / Auto target: what it is allowed to pick (side + kind)."},
	"value": {"n": "Value", "c": "value", "d": "A number: typed in, a stat of a target (target input below it), or a count (hand, graveyard, creatures)."},
	"string": {"n": "String", "c": "value", "d": "Text: typed in, or the name of a target (target input below it). May be empty. Never gives a number."},
	"math2": {"n": "Math", "c": "value", "d": "Math(A, B): combines two values into one. Can be nested."},
	"groupstat": {"n": "Group stat", "c": "value", "d": "Reads a stat from every creature in a group and combines them into one value: greatest, lowest, total, average or count. An empty group gives 0."},
	"round": {"n": "Round", "c": "value", "d": "Round(A): rounds a value to a whole number: up, down, or to the nearest."},
}

## Editable parameters of each node type.  (JS: P)
## Each one: { key, label, default, type ("select" | "number" | "text"), options = [[value, text], ...], show }
## "show" is optional: a lambda that gets the node's p and says whether the field is visible.
## (It has to be a var, not a const: lambdas are not constant values.)
var PARAMS := {
	"objtype": [
		{"key": "side", "label": "Side", "default": "enemy", "type": "select",
			"options": [["any", "Any side"], ["enemy", "Enemy"], ["mine", "Mine"]]},
		{"key": "kind", "label": "Kind", "default": "creature", "type": "select",
			"options": [["creature", "Creature"], ["player", "Player"], ["unit", "Creature or player"], ["empty", "Empty zone"], ["zone", "Any zone"], ["any", "Anything (zone, object or player)"]]},
	],
	"value": [
		{"key": "mode", "label": "Source", "default": "num", "type": "select",
			"options": [["num", "Number"], ["stat", "Stat of a target"], ["hand", "Cards in hand"], ["gy", "Cards in graveyard"], ["mine", "My creatures"], ["enemy", "Enemy creatures"]]},
		{"key": "stat", "label": "Stat", "default": "hp", "type": "select",
			"options": [["hp", "HP"], ["power", "Power"], ["maxhp", "Max HP"], ["shield", "Shield"]],
			"show": func(p): return p.mode == "stat"},
		{"key": "num", "label": "Number", "default": 3, "type": "number",
			"show": func(p): return p.mode == "num"},
	],
	"string": [
		{"key": "mode", "label": "Source", "default": "text", "type": "select",
			"options": [["text", "Typed text"], ["name", "Name of a target"]]},
		{"key": "text", "label": "Text", "default": "Creature", "type": "text",
			"show": func(p): return p.mode == "text"},
	],
	"groupstat": [
		{"key": "group", "label": "Group", "default": "enemy", "type": "select",
			"options": [["enemy", "Enemy creatures"], ["mine", "My creatures"], ["all", "All creatures"]]},
		{"key": "agg", "label": "Combine", "default": "max", "type": "select",
			"options": [["max", "Greatest"], ["min", "Lowest"], ["sum", "Total"], ["avg", "Average"], ["count", "Count"]]},
		{"key": "stat", "label": "Stat", "default": "power", "type": "select",
			"options": [["power", "Power"], ["hp", "HP"], ["maxhp", "Max HP"], ["shield", "Shield"]],
			"show": func(p): return p.agg != "count"},
	],
	"round": [
		{"key": "mode", "label": "Round", "default": "up", "type": "select",
			"options": [["up", "Up"], ["down", "Down"], ["near", "To nearest"]]},
	],
	"math2": [
		{"key": "op", "label": "Operation", "default": "add", "type": "select",
			"options": [["add", "A + B"], ["sub", "A − B"], ["mul", "A × B"], ["div", "A ÷ B"], ["mod", "A mod B"], ["pow", "A ^ B (power)"], ["log", "log of A, base B"], ["min", "min(A, B)"], ["max", "max(A, B)"]]},
	],
}

## Inputs of each node, in order: [kind, label].  (JS: ARGS)
## Kinds: "eff" (ability), "tgt" (target), "type" (Object type), "num" (number), "str" (text).
const ARGS := {
	"summon": [["tgt", "Zone"], ["str", "Name"], ["num", "Power"], ["num", "HP"]],
	"magicdmg": [["tgt", "Target"], ["num", "Damage"]],
	"then": [["eff", "First"], ["eff", "Then"]],
	"manual": [["type", "Allowed"]],
	"auto": [["type", "Allowed"]],
	"math2": [["num", "A"], ["num", "B"]],
	"round": [["num", "Value"]],
}

## Input kinds that may be missing: the ability just fails when it runs.  (JS: OPTIONAL)
const OPTIONAL := ["type", "tgt"]
## Node ids that give a target.  (JS: TGT)
const TARGETS := ["manual", "auto", "tme", "topp", "copyt"]
## Node ids that give a value (number or text).  (JS: VAL)
const VALUES := ["value", "string", "math2", "groupstat", "round"]
## Everything that is not an ability.  (JS: EXPR)
const EXPRESSIONS := ["value", "string", "math2", "groupstat", "round", "manual", "auto", "tme", "topp", "copyt", "objtype"]


## The inputs of one node on a card. Value and String only take a target in their "stat" / "name" modes.  (JS: argsOf)
func args_of(g: Dictionary) -> Array:
	if g.id == "value":
		return [["tgt", "Of"]] if g.p.get("mode") == "stat" else []
	if g.id == "string":
		return [["tgt", "Of"]] if g.p.get("mode") == "name" else []
	return ARGS.get(g.id, [])


## Does node `id` fit an input slot of kind `want`?  (JS: fits)
## A String in a number slot "fits", so the designer can report it as an error instead of skipping it.
func fits(want: String, id: String) -> bool:
	if not DEFS.has(id):
		return false
	match want:
		"eff": return DEFS[id].c == "effect"
		"tgt": return id in TARGETS
		"type": return id == "objtype"
		_: return id in VALUES


## Category of a node id ("effect", "target" or "value"), or "" if the id is unknown.
func category(id: String) -> String:
	return DEFS[id].c if DEFS.has(id) else ""


## Default parameter values of a node type.  (JS: defaults)
func defaults(id: String) -> Dictionary:
	var out := {}
	for spec in PARAMS.get(id, []):
		out[spec.key] = spec.default
	return out


## Make a new node for a card, with defaults filled in and `p` on top.  (JS: I)
func make(id: String, p: Dictionary = {}) -> Dictionary:
	var params := defaults(id)
	params.merge(p, true)  # true = values in p overwrite the defaults
	return {"id": id, "p": params}


## Deep copy of a node list, so editing the copy never changes the original.  (JS: cloneG)
func clone(glyphs: Array) -> Array:
	return glyphs.duplicate(true)


## The params of a node that are visible right now (their "show" lambda says yes, or they have none).
func visible_params(g: Dictionary) -> Array:
	return PARAMS.get(g.id, []).filter(func(spec): return not spec.has("show") or spec.show.call(g.p))


# ---------- labels ----------

const SIDE_TEXT := {"any": "", "enemy": "enemy ", "mine": "my "}
const KIND_TEXT := {"creature": "creature", "player": "player", "unit": "creature or player", "empty": "empty zone", "zone": "zone", "any": "anything"}
const VALUE_SOURCE := {"num": "", "stat": "", "hand": "hand size", "gy": "graveyard size", "mine": "my creatures", "enemy": "enemy creatures"}
const STAT_TEXT := {"hp": "HP", "power": "Power", "maxhp": "Max HP", "shield": "Shield"}
const ROUND_TEXT := {"up": "up", "down": "down", "near": "to nearest"}
const OPS := {"add": "+", "sub": "−", "mul": "×", "div": "÷", "mod": "mod", "pow": "^", "log": "log", "min": "min", "max": "max"}
const GROUP_TEXT := {"enemy": "enemy creatures", "mine": "my creatures", "all": "all creatures"}
const AGG_TEXT := {"max": "greatest", "min": "lowest", "sum": "total", "avg": "average"}


## A number as text the way JS prints it: 3.0 -> "3", 2.5 -> "2.5".
## Needed because JSON loading gives floats, and str(3.0) is "3.0" in GDScript.
func num_text(x) -> String:
	if x is float and is_finite(x) and x == floorf(x):
		return str(int(x))
	return str(x)


## "enemy creature", "my empty zone", ...  (JS: tlbl)
func type_label(p: Dictionary) -> String:
	return SIDE_TEXT.get(p.get("side"), "") + KIND_TEXT.get(p.get("kind"), "?")


## "3", "HP of", "hand size", ...  (JS: vlbl)
func value_label(p: Dictionary) -> String:
	match p.get("mode"):
		"num": return num_text(p.get("num", 0))
		"stat": return STAT_TEXT.get(p.get("stat"), "?") + " of"
	return VALUE_SOURCE.get(p.get("mode"), "(removed source)")


## "greatest Power of enemy creatures", "count of my creatures", ...  (JS: glbl)
func group_label(p: Dictionary) -> String:
	if p.get("agg") == "count":
		return "count of " + GROUP_TEXT.get(p.get("group"), "?")
	return AGG_TEXT.get(p.get("agg"), "?") + " " + STAT_TEXT.get(p.get("stat"), "?") + " of " + GROUP_TEXT.get(p.get("group"), "?")


## "\"Wolf\"", "name of", ...  (JS: slbl)
func string_label(p: Dictionary) -> String:
	match p.get("mode"):
		"text": return "\"" + str(p.get("text", "")) + "\""
		"name": return "name of"
	return "(removed source)"


## Short text for a node, as shown on chips: "Value 4", "Math +", "Type: enemy creature", "Summon".  (JS: lbl)
func label(g: Dictionary) -> String:
	match g.id:
		"objtype": return "Type: " + type_label(g.p)
		"value": return "Value " + value_label(g.p)
		"string": return "String " + string_label(g.p)
		"math2": return "Math " + OPS.get(g.p.get("op"), "?")
		"groupstat": return "Group stat: " + group_label(g.p)
		"round": return "Round " + ROUND_TEXT.get(g.p.get("mode"), "?")
	return DEFS[g.id].n if DEFS.has(g.id) else "(unknown node)"
