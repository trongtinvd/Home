extends Node
## Glyph data: every node type a card can use, its parameters, its inputs, and the label helpers.
## Port of js/glyphs.js. Registered as the autoload "Glyphs", so any script can write Glyphs.make(...).
##
## Every node is a function: it reads the nodes right below it as its inputs (in order) and gives back one result.
## Abilities give back 1 (success) or 0 (fail). Targets give back a target. Values give back a number or text.
##
## A node on a card is a plain Dictionary: { "id": "value", "p": { "mode": "num", "num": 3 } }
## That is the same shape as the web version, so saved and exported cards stay compatible.
##
## Since phase 9 every text a player reads (names, descriptions, field labels, dropdown
## options, chip labels) is a translation key in locale/strings.csv. This file only holds
## the keys; tr() turns them into text. Ids and option VALUES ("enemy", "num"...) are data,
## they are saved on cards, so they never change with the language.


## Categories, in palette order: [id, title key].  (JS: CATS)
## "logic" (2026-12-03): the nodes that combine abilities and values (Then, If, And, All,
## Any, Choose, Capsule). They run like abilities; only the palette groups them apart.
## "passive" (phase 4, 2026-12-04): modifier nodes, only legal in a unit's passive abilities.
const CATS := [["effect", "CAT_EFFECT"], ["logic", "CAT_LOGIC"], ["passive", "CAT_PASSIVE"], ["target", "CAT_TARGET"], ["value", "CAT_VALUE"]]

## Category colors (from base.css), for chips and the palette.
const CAT_COLORS := {
	"effect": Color("#e5534b"),
	"logic": Color("#e5534b"),
	"passive": Color("#3fb950"),
	"target": Color("#4c9aff"),
	"value": Color("#f778ba"),
}

## Every node type: id -> { c = category }. Dictionaries keep insertion order, so this is
## also the palette order.  (JS: G, filled by def())
## Name and description are the keys GLYPH_<ID> and GLYPH_<ID>_DESC: see name_of() / description().
const DEFS := {
	"summon": {"c": "effect"},
	"summonunit": {"c": "effect"},
	"magicdmg": {"c": "effect"},
	"removedmg": {"c": "effect"},
	"gainlife": {"c": "effect"},
	"then": {"c": "logic"},
	"if": {"c": "logic"},
	"and": {"c": "logic"},
	"all": {"c": "logic"},
	"any": {"c": "logic"},
	"choose": {"c": "logic"},
	"capsule": {"c": "logic"},
	# Passives (phase 4, 2026-12-04): Stat mod changes a stat while its passive holds.
	"statmod": {"c": "passive"},
	"manual": {"c": "target"},
	"auto": {"c": "target"},
	"tme": {"c": "target"},
	"topp": {"c": "target"},
	"copyt": {"c": "target"},
	"thisunit": {"c": "target"},
	"subject": {"c": "target"},
	"allunits": {"c": "target"},
	"objtype": {"c": "target"},
	"value": {"c": "value"},
	"string": {"c": "value"},
	"math2": {"c": "value"},
	"groupstat": {"c": "value"},
	"math1": {"c": "value"},
	"istype": {"c": "value"},
}

## The four stats, as dropdown options (value, text key). Value and Group stat share them.
const STAT_OPTIONS := [["hp", "STAT_NAME_HP"], ["power", "STAT_NAME_POWER"], ["maxhp", "STAT_NAME_MAXHP"], ["shield", "STAT_NAME_SHIELD"]]

## Editable parameters of each node type.  (JS: P)
## Each one: { key, label (text key), default, type ("select" | "number" | "text"),
##             options = [[value, text key], ...], show }
## "show" is optional: a lambda that gets the node's p and says whether the field is visible.
## (It has to be a var, not a const: lambdas are not constant values.)
var PARAMS := {
	# Stat mod (phase 4): which stat a passive changes.
	"statmod": [
		{"key": "stat", "label": "PARAM_STAT", "default": "power", "type": "select",
			"options": [["power", "STAT_NAME_POWER"], ["maxhp", "STAT_NAME_MAXHP"]]},
	],
	# All units (phase 4): every creature of a side, seen from the passive's unit; with or
	# without that unit itself.
	"allunits": [
		{"key": "group", "label": "PARAM_GROUP", "default": "mine", "type": "select",
			"options": [["mine", "OPT_GROUP_MINE"], ["enemy", "OPT_GROUP_ENEMY"], ["all", "OPT_GROUP_ALL"]]},
		{"key": "self", "label": "PARAM_THIS_UNIT", "default": "exclude", "type": "select",
			"options": [["exclude", "OPT_SELF_EXCLUDE"], ["include", "OPT_SELF_INCLUDE"]]},
	],
	"objtype": [
		{"key": "side", "label": "PARAM_SIDE", "default": "enemy", "type": "select",
			"options": [["any", "OPT_SIDE_ANY"], ["enemy", "OPT_SIDE_ENEMY"], ["mine", "OPT_SIDE_MINE"]]},
		{"key": "kind", "label": "PARAM_KIND", "default": "creature", "type": "select",
			"options": [["creature", "OPT_KIND_CREATURE"], ["player", "OPT_KIND_PLAYER"], ["unit", "OPT_KIND_UNIT"],
				["empty", "OPT_KIND_EMPTY"], ["zone", "OPT_KIND_ZONE"], ["spell", "OPT_KIND_SPELL"], ["any", "OPT_KIND_ANY"]]},
	],
	"value": [
		{"key": "mode", "label": "PARAM_SOURCE", "default": "num", "type": "select",
			"options": [["num", "OPT_VALUE_NUM"], ["stat", "OPT_VALUE_STAT"], ["hand", "OPT_VALUE_HAND"],
				["gy", "OPT_VALUE_GY"], ["mine", "OPT_VALUE_MINE"], ["enemy", "OPT_VALUE_ENEMY"]]},
		{"key": "stat", "label": "PARAM_STAT", "default": "hp", "type": "select",
			"options": STAT_OPTIONS,
			"show": func(p): return p.mode == "stat"},
		{"key": "num", "label": "PARAM_NUMBER", "default": 3, "type": "number",
			"show": func(p): return p.mode == "num"},
	],
	"string": [
		{"key": "mode", "label": "PARAM_SOURCE", "default": "text", "type": "select",
			"options": [["text", "OPT_STRING_TEXT"], ["name", "OPT_STRING_NAME"]]},
		{"key": "text", "label": "PARAM_TEXT", "default": "Creature", "type": "text",
			"show": func(p): return p.mode == "text"},
	],
	"groupstat": [
		{"key": "group", "label": "PARAM_GROUP", "default": "enemy", "type": "select",
			"options": [["enemy", "OPT_GROUP_ENEMY"], ["mine", "OPT_GROUP_MINE"], ["all", "OPT_GROUP_ALL"]]},
		{"key": "agg", "label": "PARAM_COMBINE", "default": "max", "type": "select",
			"options": [["max", "OPT_AGG_MAX"], ["min", "OPT_AGG_MIN"], ["sum", "OPT_AGG_SUM"],
				["avg", "OPT_AGG_AVG"], ["count", "OPT_AGG_COUNT"]]},
		{"key": "stat", "label": "PARAM_STAT", "default": "power", "type": "select",
			"options": [STAT_OPTIONS[1], STAT_OPTIONS[0], STAT_OPTIONS[2], STAT_OPTIONS[3]],
			"show": func(p): return p.agg != "count"},
	],
	"math1": [
		{"key": "op", "label": "PARAM_OPERATION", "default": "not", "type": "select",
			"options": [["not", "OPT_OP1_NOT"], ["oneminus", "OPT_OP1_ONEMINUS"], ["up", "OPT_ROUND_UP"],
				["down", "OPT_ROUND_DOWN"], ["near", "OPT_ROUND_NEAR"]]},
	],
	# All / Any: how many inputs. A dropdown (not a number field) so changing it redraws the card.
	"all": [{"key": "count", "label": "PARAM_COUNT", "default": 2, "type": "select", "options": COUNT_OPTIONS}],
	"any": [{"key": "count", "label": "PARAM_COUNT", "default": 2, "type": "select", "options": COUNT_OPTIONS}],
	"math2": [
		{"key": "op", "label": "PARAM_OPERATION", "default": "add", "type": "select",
			"options": [["add", "OPT_OP_ADD"], ["sub", "OPT_OP_SUB"], ["mul", "OPT_OP_MUL"], ["div", "OPT_OP_DIV"],
				["mod", "OPT_OP_MOD"], ["pow", "OPT_OP_POW"], ["log", "OPT_OP_LOG"], ["min", "OPT_OP_MIN"], ["max", "OPT_OP_MAX"],
				["gt", "OPT_OP_GT"], ["lt", "OPT_OP_LT"], ["eq", "OPT_OP_EQ"], ["step", "OPT_OP_STEP"]]},
	],
}

## All / Any input counts.
const COUNT_MIN := 2
const COUNT_MAX := 8
const COUNT_OPTIONS := [[2, "2"], [3, "3"], [4, "4"], [5, "5"], [6, "6"], [7, "7"], [8, "8"]]

## Inputs of each node, in order: [kind, label key].  (JS: ARGS)
## Kinds: "any" (an ability OR a value: every node returns a number, see rules.gd eval_any),
## "eff" (ability only; no node uses it since 2026-12-03), "tgt" (target), "type" (Object type),
## "num" (number), "str" (text). All and Any are not here: their inputs depend on Count (args_of).
const ARGS := {
	"summon": [["tgt", "ARG_ZONE"], ["str", "ARG_NAME"], ["num", "ARG_POWER"], ["num", "ARG_HP"]],
	# Summon unit (2026-12-04): the zone first (like Summon), then the unit card's name.
	"summonunit": [["tgt", "ARG_ZONE"], ["str", "ARG_UNIT_CARD"]],
	"magicdmg": [["tgt", "ARG_TARGET"], ["num", "ARG_DAMAGE"]],
	"removedmg": [["tgt", "ARG_TARGET"], ["num", "ARG_AMOUNT"]],
	"gainlife": [["tgt", "ARG_PLAYER"], ["num", "ARG_AMOUNT"]],
	"istype": [["tgt", "ARG_OF"], ["str", "ARG_SPECIES"]],
	"then": [["any", "ARG_FIRST"], ["any", "ARG_THEN"]],
	"if": [["any", "ARG_CONDITION"], ["any", "ARG_IF_TRUE"], ["any", "ARG_IF_FALSE"]],
	"and": [["any", "ARG_A"], ["any", "ARG_B"]],
	"choose": [["any", "ARG_A"], ["any", "ARG_B"]],
	"capsule": [["str", "ARG_CARD"]],
	"statmod": [["tgt", "ARG_TARGET"], ["num", "ARG_AMOUNT"]],
	"manual": [["type", "ARG_ALLOWED"]],
	"auto": [["type", "ARG_ALLOWED"]],
	"math2": [["num", "ARG_A"], ["num", "ARG_B"]],
	"math1": [["num", "ARG_VALUE"]],
}

## Input kinds that may be missing: the ability just fails when it runs.  (JS: OPTIONAL)
const OPTIONAL := ["type", "tgt"]
## Node ids that give a target.  (JS: TGT)
## This unit / Event subject (phase 2): bound in a spell cast by a unit's trigger.
## All units (phase 4) gives a GROUP of units: only Stat mod takes it (CardCheck).
const TARGETS := ["manual", "auto", "tme", "topp", "copyt", "thisunit", "subject", "allunits"]
## Node ids that give a value (number or text).  (JS: VAL)
const VALUES := ["value", "string", "math2", "groupstat", "math1", "istype"]
## Everything that is not an ability.  (JS: EXPR)
const EXPRESSIONS := ["value", "string", "math2", "groupstat", "math1", "istype", "manual", "auto", "tme", "topp", "copyt", "thisunit", "subject", "allunits", "objtype"]


## The inputs of one node on a card. Value and String only take a target in their "stat" / "name" modes.  (JS: argsOf)
func args_of(g: Dictionary) -> Array:
	if g.id == "value":
		return [["tgt", "ARG_OF"]] if g.p.get("mode") == "stat" else []
	if g.id == "string":
		return [["tgt", "ARG_OF"]] if g.p.get("mode") == "name" else []
	if g.id == "all" or g.id == "any":
		var out := []
		for k in input_count(g):
			out.append(["any", "ARG_ITEM"])
		return out
	return ARGS.get(g.id, [])


## All / Any: their Count, kept between COUNT_MIN and COUNT_MAX (a file may say anything).
func input_count(g: Dictionary) -> int:
	var n: Variant = g.p.get("count", COUNT_MIN)
	return clampi(int(n) if (n is int or n is float) else COUNT_MIN, COUNT_MIN, COUNT_MAX)


## Does node `id` fit an input slot of kind `want`?  (JS: fits)
## A String in a number slot "fits", so the designer can report it as an error instead of skipping it.
## "any" takes abilities, logic nodes and values; Capsule fits "num" too (it returns the
## called card's number).
func fits(want: String, id: String) -> bool:
	if not DEFS.has(id):
		return false
	match want:
		"eff": return DEFS[id].c in ["effect", "logic", "passive"]
		"any": return DEFS[id].c in ["effect", "logic", "passive"] or id in VALUES
		"tgt": return id in TARGETS
		"type": return id == "objtype"
		"num": return id in VALUES or id == "capsule"
		_: return id in VALUES


## Is this node run like an ability (execute) rather than read like a value (eval_expr)?
func runs(id: String) -> bool:
	return category(id) in ["effect", "passive"] or (category(id) == "logic" and id != "capsule")


## Category of a node id ("effect", "target" or "value"), or "" if the id is unknown.
func category(id: String) -> String:
	return DEFS[id].c if DEFS.has(id) else ""


## Translated name of a node type: "Summon", "Magic damage"...  (JS: G[id].n)
func name_of(id: String) -> String:
	return tr("GLYPH_" + id.to_upper()) if DEFS.has(id) else tr("GLYPH_UNKNOWN")


## Translated description of a node type (palette and chip tooltips).  (JS: G[id].d)
func description(id: String) -> String:
	return tr("GLYPH_" + id.to_upper() + "_DESC") if DEFS.has(id) else ""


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
# Value -> text key tables. Unknown values (a card saved with a source that no longer
# exists) fall back to "?" or REMOVED_SOURCE.

const SIDE_KEYS := {"any": "TYPE_SIDE_ANY", "enemy": "TYPE_SIDE_ENEMY", "mine": "TYPE_SIDE_MINE"}
const KIND_KEYS := {"creature": "KIND_CREATURE", "player": "KIND_PLAYER", "unit": "KIND_UNIT",
	"empty": "KIND_EMPTY", "zone": "KIND_ZONE", "spell": "KIND_SPELL", "any": "KIND_ANY"}
const VALUE_SOURCE_KEYS := {"hand": "VALUE_SRC_HAND", "gy": "VALUE_SRC_GY", "mine": "VALUE_SRC_MINE", "enemy": "VALUE_SRC_ENEMY"}
const STAT_KEYS := {"hp": "STAT_NAME_HP", "power": "STAT_NAME_POWER", "maxhp": "STAT_NAME_MAXHP", "shield": "STAT_NAME_SHIELD"}
const ROUND_KEYS := {"up": "ROUND_UP", "down": "ROUND_DOWN", "near": "ROUND_NEAR"}
const GROUP_KEYS := {"enemy": "GROUP_ENEMY", "mine": "GROUP_MINE", "all": "GROUP_ALL"}
const AGG_KEYS := {"max": "AGG_MAX", "min": "AGG_MIN", "sum": "AGG_SUM", "avg": "AGG_AVG"}
## Math symbols are the same in every language, so they stay here.
const OPS := {"add": "+", "sub": "−", "mul": "×", "div": "÷", "mod": "mod", "pow": "^", "log": "log", "min": "min", "max": "max",
	"gt": ">", "lt": "<", "eq": "=", "step": "step"}
## Math1 (one input). Not / 1 − x are symbols; the rounding modes are words (ROUND_KEYS).
const OPS1 := {"not": "not", "oneminus": "1 − x"}


## A number as text the way JS prints it: 3.0 -> "3", 2.5 -> "2.5".
## Needed because JSON loading gives floats, and str(3.0) is "3.0" in GDScript.
func num_text(x) -> String:
	if x is float and is_finite(x) and x == floorf(x):
		return str(int(x))
	return str(x)


## Look a value up in a table of text keys and translate it ("?" if unknown).
func _text(keys: Dictionary, value) -> String:
	return tr(keys[value]) if keys.has(value) else "?"


## Translated stat name: "HP", "Power"...
func stat_name(stat) -> String:
	return _text(STAT_KEYS, stat)


## Translated rounding mode for logs: "up", "down", "to nearest".
func round_text(mode) -> String:
	return _text(ROUND_KEYS, mode)


## Math1's operation for chips and logs: "not", "1 − x", "round up"...
func op1_text(op) -> String:
	if OPS1.has(op):
		return OPS1[op]
	return tr("MATH1_ROUND").format({"mode": round_text(op)}) if ROUND_KEYS.has(op) else "?"


## "enemy creature", "my empty zone", ...  (JS: tlbl)
func type_label(p: Dictionary) -> String:
	return tr(SIDE_KEYS.get(p.get("side"), "TYPE_SIDE_ANY")).format({"kind": _text(KIND_KEYS, p.get("kind"))})


## "3", "HP of", "hand size", ...  (JS: vlbl)
func value_label(p: Dictionary) -> String:
	match p.get("mode"):
		"num": return num_text(p.get("num", 0))
		"stat": return tr("VALUE_STAT_OF").format({"stat": stat_name(p.get("stat"))})
	return tr(VALUE_SOURCE_KEYS.get(p.get("mode"), "REMOVED_SOURCE"))


## "greatest Power of enemy creatures", "count of my creatures", ...  (JS: glbl)
func group_label(p: Dictionary) -> String:
	var group := _text(GROUP_KEYS, p.get("group"))
	if p.get("agg") == "count":
		return tr("GROUP_COUNT_OF").format({"group": group})
	return tr("GROUP_AGG_OF").format({"agg": _text(AGG_KEYS, p.get("agg")), "stat": stat_name(p.get("stat")), "group": group})


## "\"Wolf\"", "name of", ...  (JS: slbl)
func string_label(p: Dictionary) -> String:
	match p.get("mode"):
		"text": return tr("STRING_QUOTED").format({"text": str(p.get("text", ""))})
		"name": return tr("STRING_NAME_OF")
	return tr("REMOVED_SOURCE")


## Short text for a node, as shown on chips: "Value 4", "Math +", "Type: enemy creature", "Summon".  (JS: lbl)
func label(g: Dictionary) -> String:
	match g.id:
		"objtype": return tr("LBL_TYPE").format({"v": type_label(g.p)})
		"value": return tr("LBL_VALUE").format({"v": value_label(g.p)})
		"string": return tr("LBL_STRING").format({"v": string_label(g.p)})
		"math2": return tr("LBL_MATH").format({"v": OPS.get(g.p.get("op"), "?")})
		"groupstat": return tr("LBL_GROUPSTAT").format({"v": group_label(g.p)})
		"math1": return tr("LBL_MATH").format({"v": op1_text(g.p.get("op"))})
		"statmod": return tr("LBL_STATMOD").format({"stat": stat_name(g.p.get("stat"))})
		"allunits": return tr("LBL_ALLUNITS").format({"group": _text(GROUP_KEYS, g.p.get("group")),
				"self": tr("ALLUNITS_WITH_SELF" if g.p.get("self") == "include" else "ALLUNITS_OTHER")})
		"all", "any": return tr("LBL_COUNTED").format({"node": name_of(g.id), "n": input_count(g)})
	return name_of(g.id)
