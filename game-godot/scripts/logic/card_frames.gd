class_name CardFrames
extends RefCounted
## Card frames (2026-12-03): what kind of card this is and which node graphs it carries.
## The frame holds WHEN / WHERE / WHAT KIND; the node graphs stay pure "what happens / how
## much". The engine never scans graphs to find abilities: it reads the frame's fields.
##
## A card is a Dictionary. Every card has a name, a card_id once it is in play, and:
##   spell  {frame: "spell", name, hp: [nodes], glyphs: [nodes]}
##            hp      its HP while it waits on the spell zone (the counter mechanic); required
##            glyphs  what it does when it resolves (as before)
##   unit   {frame: "unit", name, power: [nodes], hp: [nodes], types: ["Canis lupus", ...],
##           triggers: [Trigger], activate: [Activated], passive: [Passive], glyphs: []}
##            Played, a unit card is a spell that summons this unit on a free zone of my
##            front row. Its spell HP = its hp graph (user, 2026-12-03); damage the spell
##            takes does not carry over to the unit.
##            Trigger   = {when, scope, hp, condition, effect}
##            Activated = {name, hp, condition, effect}
##            Passive   = {condition, effect}   (no HP: passives don't cast spells)
##            Phase 1: abilities are stored and shown, not run yet.
## A card without "frame" is a spell (cards from before version 3). A spell without "hp"
## (a version 2 card) is illegal until it gets one.
##
## Graph kinds ("modes" for CardCheck):
##   value      hp, power, condition: must give a number; abilities (Summon, Magic damage...)
##              are not allowed in them. Evaluated without asking the player anything.
##   effect     what a spell or ability does (as before)
##
## Static only.

const SPELL := "spell"
const UNIT := "unit"
## Fields a card carries besides name, glyphs, card_id and pool.
const FIELDS := ["frame", "hp", "power", "types", "triggers", "activate", "passive"]
## Trigger events (phase 2 runs them) and scopes, as [value, text key] for the designer.
const WHEN_OPTIONS := [["summoned", "WHEN_SUMMONED"], ["damaged", "WHEN_DAMAGED"], ["died", "WHEN_DIED"],
	["spell_played", "WHEN_SPELL_PLAYED"], ["spell_resolved", "WHEN_SPELL_RESOLVED"], ["countered", "WHEN_COUNTERED"]]
const SCOPE_OPTIONS := [["self", "SCOPE_SELF"], ["ally", "SCOPE_ALLY"], ["enemy", "SCOPE_ENEMY"], ["any", "SCOPE_ANY"]]


static func frame(c: Dictionary) -> String:
	return UNIT if c.get("frame") == UNIT else SPELL


static func is_unit(c: Dictionary) -> bool:
	return frame(c) == UNIT


static func _v(n: float) -> Array:
	return [Glyphs.make("value", {"mode": "num", "num": n})]


## A new spell card.
static func spell(card_name: String, glyphs: Array, hp: Variant = 1) -> Dictionary:
	return {"frame": SPELL, "name": card_name, "hp": hp if hp is Array else _v(hp), "glyphs": glyphs}


## A new unit card. power / hp: a number or a node list.
static func unit(card_name: String, power: Variant, hp: Variant, types: Array = [],
		triggers: Array = [], activate: Array = [], passive: Array = []) -> Dictionary:
	return {"frame": UNIT, "name": card_name,
		"power": power if power is Array else _v(power), "hp": hp if hp is Array else _v(hp),
		"types": types, "triggers": triggers, "activate": activate, "passive": passive, "glyphs": []}


static func new_trigger() -> Dictionary:
	return {"when": "summoned", "scope": "self", "hp": _v(1), "condition": [], "effect": []}


static func new_activated() -> Dictionary:
	return {"name": "", "hp": _v(1), "condition": [], "effect": []}


static func new_passive() -> Dictionary:
	return {"condition": [], "effect": []}


## The frame fields of a card, deep-copied (Game.mk and saving copy them onto a new card).
static func fields(c: Dictionary) -> Dictionary:
	var out := {}
	for k in FIELDS:
		if c.has(k):
			out[k] = c[k].duplicate(true) if (c[k] is Array or c[k] is Dictionary) else c[k]
	return out


## Every node graph of a card: [{key, label (text key), args (label args), glyphs, mode, required}].
## key is a path like "hp", "glyphs", "triggers/0/effect" (the designer and tests use it).
static func graphs(c: Dictionary) -> Array:
	var out := []
	if not is_unit(c):
		out.append({"key": "hp", "label": "SECTION_SPELL_HP", "args": {}, "glyphs": c.get("hp", []), "mode": "value", "required": true})
		out.append({"key": "glyphs", "label": "SECTION_EFFECT", "args": {}, "glyphs": c.get("glyphs", []), "mode": "effect", "required": true})
		return out
	out.append({"key": "power", "label": "SECTION_POWER", "args": {}, "glyphs": c.get("power", []), "mode": "value", "required": true})
	out.append({"key": "hp", "label": "SECTION_UNIT_HP", "args": {}, "glyphs": c.get("hp", []), "mode": "value", "required": true})
	var lists := [["triggers", "SECTION_TRIGGER"], ["activate", "SECTION_ACTIVATED"], ["passive", "SECTION_PASSIVE"]]
	for l in lists:
		var items: Array = c.get(l[0], [])
		for i in items.size():
			var a: Dictionary = items[i]
			var args := {"n": i + 1}
			if l[0] != "passive":
				out.append({"key": "%s/%d/hp" % [l[0], i], "label": l[1] + "_HP", "args": args, "glyphs": a.get("hp", []), "mode": "value", "required": true})
			out.append({"key": "%s/%d/condition" % [l[0], i], "label": l[1] + "_CONDITION", "args": args, "glyphs": a.get("condition", []), "mode": "value", "required": false})
			# Passive effects will be modifier nodes (phase 4); none exist yet, so an empty one is fine.
			out.append({"key": "%s/%d/effect" % [l[0], i], "label": l[1] + "_EFFECT", "args": args, "glyphs": a.get("effect", []), "mode": "effect", "required": l[0] != "passive"})
	return out


## Every node list of a card (for capsule / summon names).
static func glyph_lists(c: Dictionary) -> Array:
	return graphs(c).map(func(gr): return gr.glyphs)


## The graph at `key` ("hp", "triggers/0/effect"...), or null.
static func graph_at(c: Dictionary, key: String) -> Variant:
	var parts := key.split("/")
	if parts.size() == 1:
		return c.get(key)
	var items: Variant = c.get(parts[0])
	if not items is Array or int(parts[1]) >= items.size():
		return null
	return items[int(parts[1])].get(parts[2])


## All blocking problems of a card, as text (empty = legal). Each graph's problems start with
## the section's name ("Spell HP: ..."). pool: see CardCheck.errors.
static func errors(c: Dictionary, pool := "") -> Array[String]:
	var e: Array[String] = []
	var card_name: String = c.get("name", "")
	if pool == "player" and CardPools.is_premade_name(card_name):
		e.append(_t("CHECK_NAME_PREMADE", {"card": card_name}))
	for gr in graphs(c):
		var list: Variant = gr.glyphs
		var section := _t(gr.label, gr.args)
		if not list is Array or list.is_empty():
			if gr.required:
				e.append(_t("CHECK_SECTION_LINE", {"section": section,
						"text": _t("CHECK_NEEDS_HP" if gr.label.ends_with("HP") else "CHECK_SECTION_EMPTY")}))
			continue
		# The name rule is checked once above, not per graph: "player" only means that rule.
		for text in CardCheck.errors(list, card_name, "" if pool == "player" else pool, gr.mode):
			e.append(_t("CHECK_SECTION_LINE", {"section": section, "text": text}))
	return e


## Things that are allowed but probably wrong: unknown species.
static func warnings(c: Dictionary) -> Array[String]:
	var w: Array[String] = []
	if is_unit(c):
		for t in c.get("types", []):
			if not Species.exists(str(t)):
				w.append(_t("CHECK_UNKNOWN_SPECIES", {"type": t}))
	return w


## Names of cards this card capsules (fixed names), in all its graphs.
static func capsule_names(c: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for list in glyph_lists(c):
		for nm in CardPools.capsule_names(list):
			if not out.has(nm):
				out.append(nm)
	return out


## Names of cards this card needs: capsules and unit cards it summons by name.
static func card_refs(c: Dictionary) -> Array[String]:
	var out := capsule_names(c)
	for list in glyph_lists(c):
		for nm in CardPools.capsule_names(list, "summonunit"):
			if not out.has(nm):
				out.append(nm)
	return out


## A short text for an ability on a unit, for the Inspector and the deck list:
## "When summoned (self) · HP 1 · if <condition> · Magic damage (...)".
static func ability_text(kind: String, a: Dictionary) -> String:
	var parts := []
	match kind:
		"trigger":
			parts.append(_t("ABILITY_TRIGGER", {"when": _option(WHEN_OPTIONS, a.get("when")), "scope": _option(SCOPE_OPTIONS, a.get("scope"))}))
		"activate":
			parts.append(_t("ABILITY_ACTIVATED", {"name": a.get("name", "")}))
		_:
			parts.append(_t("ABILITY_PASSIVE"))
	if kind != "passive":
		parts.append(_t("ABILITY_HP", {"hp": _chain(a.get("hp", []))}))
	if not a.get("condition", []).is_empty():
		parts.append(_t("ABILITY_IF", {"what": _chain(a.condition)}))
	parts.append(_chain(a.get("effect", [])) if not a.get("effect", []).is_empty() else _t("ABILITY_NOTHING"))
	return " · ".join(PackedStringArray(parts))


static func _chain(list: Array) -> String:
	return " → ".join(PackedStringArray(list.map(func(g): return Glyphs.label(g))))


static func _option(options: Array, value: Variant) -> String:
	for o in options:
		if o[0] == value:
			return _t(o[1])
	return "?"


static func _t(key: String, args: Dictionary = {}) -> String:
	var text := String(TranslationServer.translate(key))
	return text.format(args) if args else text
