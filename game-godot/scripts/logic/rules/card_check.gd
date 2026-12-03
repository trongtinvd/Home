class_name CardCheck
extends RefCounted
## Static check of a card, without playing it.  (JS: analyze / cardErrors in designer.js)
## Rules.play_all uses errors() to fizzle illegal cards; the designer (phase 9) shows
## analyze() per node (indent, role, warnings, errors).
##
## Only static functions: CardCheck.errors(glyphs), no instance needed.
## Each node's inputs are the nodes right below it, in order (like function arguments).
##
## Since 2026-12-03 a card has exactly ONE top node: an ability, a logic node (Then, If,
## And, All, Any, Choose, Capsule) or a value. Several abilities are bundled with And /
## Then / All... Nodes left over after the top node's tree are an error. A value on top is
## legal but warned about (it does nothing on its own; it is meant to be capsuled).
##
## mode (2026-12-03, card frames): "effect" = a spell's or ability's effect (as above);
## "value" = an HP / Power / condition graph (CardFrames): it must give a number, so
## abilities (Summon, Magic damage...) are errors anywhere in it, a value on top is normal,
## and a Target (manual) or a Choose is an error too (2026-12-04): these graphs never ask the
## player. (Auto target is fine: it picks at random anyway.)
##
## "passive" (phase 4, 2026-12-04) = a unit's passive effect: modifier nodes (Stat mod),
## logic nodes, targets and values. One-shot effects (Summon, Magic damage...) are errors
## there, and so are Target (manual) and Choose (passives never ask the player). Stat mod is
## an error in every other mode. All units (a group of units) only fits Stat mod's Target.
##
## card_name / pool (optional) turn on the card-pool checks: capsule targets must exist,
## premade cards may only capsule premade cards, a card may not capsule itself (a loop), and
## a player card may not use a premade card's name. pool = "premade", "player" or "" (a card
## in play or in the designer: no pool rules for its own name).


## One entry per node: {depth, role, warn: [texts], err: [texts]}.
##   warn = allowed but suspicious, err = illegal (the card can't be built or played).
static func analyze(list: Array, card_name := "", pool := "", mode := "effect") -> Array:
	var out := []
	for g in list:
		out.append({"depth": 0, "role": "", "want": "", "warn": [], "err": []})
	if list.any(func(g): return not Glyphs.DEFS.has(g.id)):
		return out
	var i := 0
	while i < list.size():
		var g: Dictionary = list[i]
		if i > 0:
			out[i].err.append(_t("CHECK_EXTRA_NODE"))
		elif g.id == "objtype":
			out[i].err.append(_t("CHECK_OBJTYPE_PLACE"))
		elif g.id == "string":
			out[i].err.append(_t("CHECK_STRING_ON_TOP"))
		elif not Glyphs.fits("any", g.id):
			out[i].err.append(_t("CHECK_NOT_AN_INPUT"))
		elif g.id in Glyphs.VALUES and mode != "value":
			out[i].warn.append(_t("CHECK_VALUE_ON_TOP"))
		i = _take_args(list, out, i, 1)
	if mode == "value":
		for k in list.size():
			if Glyphs.category(list[k].id) in ["effect", "passive"]:
				out[k].err.append(_t("CHECK_EFFECT_IN_VALUE"))
			elif list[k].id == "manual" or list[k].id == "choose":
				out[k].err.append(_t("CHECK_PICK_IN_VALUE"))
	elif mode == "passive":
		for k in list.size():
			if Glyphs.category(list[k].id) == "effect":
				out[k].err.append(_t("CHECK_EFFECT_IN_PASSIVE"))
			elif list[k].id == "manual" or list[k].id == "choose":
				out[k].err.append(_t("CHECK_PICK_IN_PASSIVE"))
			elif list[k].id == "subject":
				out[k].warn.append(_t("CHECK_SUBJECT_IN_PASSIVE"))
	else:
		for k in list.size():
			if Glyphs.category(list[k].id) == "passive":
				out[k].err.append(_t("CHECK_MODIFIER_OUTSIDE_PASSIVE"))
	# All units (a group): only as Stat mod's Target
	for k in list.size():
		if list[k].id == "allunits" and not range(k).any(
				func(j): return list[j].id == "statmod" and CardPools.input_at(list, j, 0) == k):
			out[k].err.append(_t("CHECK_GROUP_ONLY_STATMOD"))
	# Copy target needs a target picked before it on the card
	for k in list.size():
		if list[k].id == "copyt" and not list.slice(0, k).any(
				func(x): return x.id in Glyphs.TARGETS and x.id != "copyt"):
			out[k].warn.append(_t("CHECK_COPY_NOTHING"))
	for k in list.size():
		if list[k].id == "capsule":
			_capsule_check(list, out, k, card_name, pool)
		elif list[k].id == "summonunit":
			_summon_unit_check(list, out, k, pool)
	for e in out:
		e.erase("want")
	return out


## All blocking problems of a card, as text. Empty = legal.  (JS: cardErrors)
static func errors(list: Array, card_name := "", pool := "", mode := "effect") -> Array[String]:
	var e: Array[String] = []
	if list.is_empty():
		e.append(_t("CHECK_EMPTY_CARD"))
		return e
	if list.any(func(g): return not Glyphs.DEFS.has(g.id)):
		e.append(_t("CHECK_UNKNOWN_NODE"))
		return e
	if pool == "player" and CardPools.is_premade_name(card_name):
		e.append(_t("CHECK_NAME_PREMADE", {"card": card_name}))
	var an := analyze(list, card_name, pool, mode)
	for i in list.size():
		for text in an[i].err:
			e.append(_t("CHECK_ERROR_LINE", {"node": Glyphs.name_of(list[i].id), "n": i + 1, "text": text}))
	return e


# Read the inputs of node k. Returns the index after its last input.
static func _take_args(list: Array, out: Array, k: int, depth: int) -> int:
	var j := k + 1
	var g: Dictionary = list[k]
	if g.id == "value" or g.id == "string":
		var modes: Array = Glyphs.PARAMS[g.id][0].options.map(func(o): return o[0])
		if not g.p.get("mode") in modes:
			out[k].err.append(_t("CHECK_REMOVED_SOURCE"))
	var args: Array = Glyphs.args_of(g)
	for n in args.size():
		var at := j
		j = _take(list, out, j, depth, args[n][0], args[n][1], k)
		if (g.id == "summon" or g.id == "summonunit") and n == 0 and j > at:
			_summon_warn(list, out, k, at)
	return j


# Node i should fill input `label` (kind `want`) of node `owner`.
static func _take(list: Array, out: Array, i: int, depth: int, want: String, label: String, owner: int) -> int:
	if i >= list.size() or not Glyphs.fits(want, list[i].id):
		if want == "tgt":
			out[owner].warn.append(_t("CHECK_NO_TARGET", {"label": _t(label)}))
		elif want == "eff":
			out[owner].err.append(_t("CHECK_MISSING_ABILITY", {"label": _t(label)}))
		elif want != "type":
			out[owner].err.append(_t("CHECK_MISSING_INPUT", {"label": _t(label), "want": _t("CHECK_WANT_" + want.to_upper())}))
		return i
	out[i].depth = depth
	out[i].role = _t(label)  # the designer shows it as a pill; the web had "→ " in front
	out[i].want = want
	if (want == "num" or want == "any") and list[i].id == "string":
		out[i].err.append(_t("CHECK_STRING_NOT_NUMBER"))
	return _take_args(list, out, i, depth + 1)


# Summon's Zone must be able to be an empty zone.
static func _summon_warn(list: Array, out: Array, k: int, z: int) -> void:
	var t: Dictionary = list[z]
	var ty = list[z + 1] if z + 1 < list.size() else null
	if t.id == "tme" or t.id == "topp":
		out[k].warn.append(_t("CHECK_SUMMON_PLAYER_ZONE"))
	elif (t.id == "manual" or t.id == "auto") and ty and ty.id == "objtype" \
			and not ty.p.get("kind") in ["empty", "zone", "any"]:
		out[k].warn.append(_t("CHECK_SUMMON_TYPE_NEVER_EMPTY", {"type": Glyphs.type_label(ty.p)}))


# Capsule k: is the card it calls there, allowed, and not this card again?
static func _capsule_check(list: Array, out: Array, k: int, card_name: String, pool: String) -> void:
	if k + 1 >= list.size() or not Glyphs.fits("str", list[k + 1].id):
		return  # missing name: _take already reported it
	var nm := CardPools.fixed_name(list, k)
	if nm == "":
		out[k].warn.append(_t("CHECK_CAPSULE_FROM_BOARD"))
		return
	var c := CardPools.find(nm, pool == "premade")
	if c.is_empty():
		if pool == "premade" and not CardPools.find(nm).is_empty():
			out[k].err.append(_t("CHECK_CAPSULE_PREMADE_ONLY", {"card": nm}))
		else:
			out[k].err.append(_t("CHECK_CAPSULE_NOT_FOUND", {"card": nm}))
		return
	if CardFrames.is_unit(c):
		out[k].err.append(_t("CHECK_CAPSULE_UNIT", {"card": nm}))
		return
	if nm == card_name or CardPools.reaches_self(card_name, [list[k], list[k + 1]]):
		out[k].err.append(_t("CHECK_CAPSULE_LOOP", {"card": card_name}))
		return
	# Everything returns a number, but an ability's number is only 1 / 0 (success / fail).
	if out[k].want == "num" and not c.glyphs.is_empty() and Glyphs.runs(c.glyphs[0].get("id", "")):
		out[k].warn.append(_t("CHECK_CAPSULE_GIVES_SUCCESS", {"card": nm}))


# Summon unit k: its card name (when fixed) must be a unit card that exists.
static func _summon_unit_check(list: Array, out: Array, k: int, pool: String) -> void:
	if CardPools.input_at(list, k, 1) < 0:
		return  # missing name: _take already reported it
	var nm := CardPools.fixed_name(list, k)
	if nm == "":
		out[k].warn.append(_t("CHECK_CAPSULE_FROM_BOARD"))
		return
	var c := CardPools.find(nm, pool == "premade")
	if c.is_empty():
		if pool == "premade" and not CardPools.find(nm).is_empty():
			out[k].err.append(_t("CHECK_CAPSULE_PREMADE_ONLY", {"card": nm}))
		else:
			out[k].err.append(_t("CHECK_SUMMON_NOT_FOUND", {"card": nm}))
	elif not CardFrames.is_unit(c):
		out[k].err.append(_t("CHECK_SUMMON_NOT_UNIT", {"card": nm}))


# Static functions have no `self`, so no tr(): ask the TranslationServer directly.
static func _t(key: String, args: Dictionary = {}) -> String:
	var text := String(TranslationServer.translate(key))
	return text.format(args) if args else text
