class_name CardCheck
extends RefCounted
## Static check of a card, without playing it.  (JS: analyze / cardErrors in designer.js)
## Rules.play_all uses errors() to fizzle illegal cards; the designer (phase 9) shows
## analyze() per node (indent, role, warnings, errors).
##
## Only static functions: CardCheck.errors(glyphs), no instance needed.
## A card is a list of abilities; each node's inputs are the nodes right below it, in order
## (like function arguments).


## One entry per node: {depth, role, warn: [texts], err: [texts]}.
##   warn = allowed but suspicious, err = illegal (the card can't be built or played).
static func analyze(list: Array) -> Array:
	var out := []
	for g in list:
		out.append({"depth": 0, "role": "", "warn": [], "err": []})
	if list.any(func(g): return not Glyphs.DEFS.has(g.id)):
		return out
	var i := 0
	while i < list.size():
		var g: Dictionary = list[i]
		if Glyphs.category(g.id) != "effect":
			out[i].err.append(_t("CHECK_OBJTYPE_PLACE" if g.id == "objtype" else "CHECK_NOT_AN_INPUT"))
		i = _take_args(list, out, i, 1)
	# Copy target needs a target picked before it on the card
	for k in list.size():
		if list[k].id == "copyt" and not list.slice(0, k).any(
				func(x): return x.id in Glyphs.TARGETS and x.id != "copyt"):
			out[k].warn.append(_t("CHECK_COPY_NOTHING"))
	return out


## All blocking problems of a card, as text. Empty = legal.  (JS: cardErrors)
static func errors(list: Array) -> Array[String]:
	var e: Array[String] = []
	if list.is_empty():
		e.append(_t("CHECK_EMPTY_CARD"))
		return e
	if list.any(func(g): return not Glyphs.DEFS.has(g.id)):
		e.append(_t("CHECK_UNKNOWN_NODE"))
		return e
	var an := analyze(list)
	for i in list.size():
		for text in an[i].err:
			e.append(_t("CHECK_ERROR_LINE", {"node": Glyphs.name_of(list[i].id), "n": i + 1, "text": text}))
	if not list.any(func(g): return Glyphs.category(g.id) == "effect"):
		e.append(_t("CHECK_NO_ABILITY"))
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
		if g.id == "summon" and n == 0 and j > at:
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
	if want == "num" and list[i].id == "string":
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


# Static functions have no `self`, so no tr(): ask the TranslationServer directly.
static func _t(key: String, args: Dictionary = {}) -> String:
	var text := String(TranslationServer.translate(key))
	return text.format(args) if args else text
