class_name CardPools
extends RefCounted
## The two card pools (2026-12-03): where a Capsule looks a card up by name.
##
##   premade  cards made in advance for the player (Game.samples() for now; later a data
##            file in res://). The sample deck is built from it, and the Premade tab lists it.
##   player   the player's saved cards (SavedCards, user://saved_cards.json).
##
## Names are unique across both pools: the player can't save or import a card under a
## premade card's name, so a lookup by name always finds at most one card. Premade cards may
## only capsule premade cards (premade_only); player cards may capsule either pool.
##
## A found card is {name, glyphs, pool: "premade" | "player"} plus its frame fields (see
## CardFrames: frame, hp, power, types, abilities). It is the pool's own copy: only read it.
## Static only. `player_cards` arguments let SavedCards check a list that isn't stored yet
## (an import) instead of the saved file.

static var _premade: Array = []


## Every premade card: [{name, glyphs, frame fields}]. Built once (the samples never change
## while playing). Game.samples() gives [name, glyphs, frame fields].
static func premade() -> Array:
	if _premade.is_empty():
		for s in Game.samples():
			var c := {"name": s[0], "glyphs": s[1]}
			if s.size() > 2:
				c.merge(s[2])
			_premade.append(c)
	return _premade


static func player() -> Array:
	return SavedCards.cached()


static func is_premade_name(card_name: String) -> bool:
	return premade().any(func(c): return c.name == card_name)


## The card called `card_name`, or {} if no pool has it. Premade first: a name clash can only
## come from an old save file, and the premade card wins then.
static func find(card_name: String, premade_only := false, player_cards: Variant = null) -> Dictionary:
	for c in premade():
		if c.name == card_name:
			return _found(c, "premade")
	if premade_only:
		return {}
	for c in (player_cards if player_cards != null else player()):
		if c.name == card_name:
			return _found(c, "player")
	return {}


static func _found(c: Dictionary, pool: String) -> Dictionary:
	var out := {"name": c.name, "glyphs": c.get("glyphs", []), "pool": pool}
	for k in CardFrames.FIELDS:
		if c.has(k):
			out[k] = c[k]
	return out


## The card names a node list capsules by a fixed name: the String (text) or Value (number)
## given as each Capsule's name. Names read from the board (String "name of") are not fixed:
## skipped. id = "summonunit" gives the unit cards it summons by name instead (their name is
## Summon unit's second input, after the zone). For a whole card (every graph) see
## CardFrames.capsule_names.
static func capsule_names(glyphs: Array, id := "capsule") -> Array[String]:
	var out: Array[String] = []
	for i in glyphs.size():
		if glyphs[i].get("id") == id:
			var nm := fixed_name(glyphs, i)
			if nm != "" and not out.has(nm):
				out.append(nm)
	return out


## Which input of node `id` holds the card name: Capsule(Card), Summon unit(Zone, Card).
static func name_input(id: String) -> int:
	return 1 if id == "summonunit" else 0


## The fixed name capsule (or Summon unit) i calls, or "" when the name comes from the board or is missing.
static func fixed_name(glyphs: Array, i: int) -> String:
	var at := input_at(glyphs, i, name_input(glyphs[i].get("id", "")))
	if at < 0:
		return ""
	var a: Dictionary = glyphs[at]
	var p: Dictionary = a.get("p", {})
	if a.get("id") == "string" and p.get("mode") == "text":
		return str(p.get("text", "")).strip_edges()
	if a.get("id") == "value" and p.get("mode") == "num":
		return Glyphs.num_text(p.get("num", 0))
	return ""


## Index of the node that fills input n of node i (inputs are the subtrees right below it,
## in order), or -1 when that input is missing.
static func input_at(glyphs: Array, i: int, n: int) -> int:
	var args: Array = Glyphs.args_of(glyphs[i])
	var j := i + 1
	for k in args.size():
		var here := j < glyphs.size() and Glyphs.fits(args[k][0], glyphs[j].get("id", ""))
		if k == n:
			return j if here else -1
		if here:
			j = subtree_end(glyphs, j)
	return -1


## Index right after node i and all its inputs.
static func subtree_end(glyphs: Array, i: int) -> int:
	var j := i + 1
	for a in Glyphs.args_of(glyphs[i]):
		if j < glyphs.size() and Glyphs.fits(a[0], glyphs[j].get("id", "")):
			j = subtree_end(glyphs, j)
	return j


## Does the card (card_name, what) end up capsuling itself through fixed names? Every loop
## that a new card makes passes through that card, so checking the card being saved catches
## them all. what = the card (every graph is looked at) or just a node list.
static func reaches_self(card_name: String, what: Variant, player_cards: Variant = null) -> bool:
	if card_name == "":
		return false
	var todo: Array[String] = CardFrames.capsule_names(what) if what is Dictionary else capsule_names(what)
	var seen := {}
	while not todo.is_empty():
		var nm: String = todo.pop_back()
		if nm == card_name:
			return true
		if seen.has(nm):
			continue
		seen[nm] = true
		var c := find(nm, false, player_cards)
		if not c.is_empty():
			todo.append_array(CardFrames.capsule_names(c))
	return false


## The player cards that `cards` capsule or summon (by fixed name), recursively, that are
## not in `cards` already. Premade cards are left out: every game has them. Export adds these so a
## file works on its own.
static func dependencies(cards: Array, player_cards: Variant = null) -> Array:
	var have := {}
	for c in cards:
		have[c.name] = true
	var out := []
	var todo: Array[String] = []
	for c in cards:
		todo.append_array(CardFrames.card_refs(c))
	while not todo.is_empty():
		var nm: String = todo.pop_front()
		if have.has(nm):
			continue
		have[nm] = true
		var c := find(nm, false, player_cards)
		if c.is_empty() or c.pool != "player":
			continue
		var dep := {"name": c.name, "glyphs": c.glyphs}
		dep.merge(CardFrames.fields(c))
		out.append(dep)
		todo.append_array(CardFrames.card_refs(c))
	return out


## "Card N" with the smallest N whose name is free in both pools and not in `taken`.
static func default_name(taken: Dictionary = {}) -> String:
	var n := 1
	while true:
		var nm := String(TranslationServer.translate("CARD_DEFAULT_NAME")).format({"n": n})
		if not taken.has(nm) and find(nm).is_empty():
			return nm
		n += 1
	return ""
