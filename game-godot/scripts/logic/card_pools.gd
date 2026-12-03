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
## A found card is {name, glyphs, pool: "premade" | "player"}.
## Static only. `player_cards` arguments let SavedCards check a list that isn't stored yet
## (an import) instead of the saved file.

static var _premade: Array = []


## Every premade card: [{name, glyphs}]. Built once (the samples never change while playing).
static func premade() -> Array:
	if _premade.is_empty():
		for s in Game.samples():
			_premade.append({"name": s[0], "glyphs": s[1]})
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
			return {"name": c.name, "glyphs": c.glyphs, "pool": "premade"}
	if premade_only:
		return {}
	for c in (player_cards if player_cards != null else player()):
		if c.name == card_name:
			return {"name": c.name, "glyphs": c.glyphs, "pool": "player"}
	return {}


## The card names a card capsules by a fixed name: the String (text) or Value (number) right
## below each Capsule. Names read from the board (String "name of") are not fixed: skipped.
static func capsule_names(glyphs: Array) -> Array[String]:
	var out: Array[String] = []
	for i in glyphs.size():
		if glyphs[i].get("id") == "capsule":
			var nm := fixed_name(glyphs, i)
			if nm != "" and not out.has(nm):
				out.append(nm)
	return out


## The fixed name capsule i calls, or "" when the name comes from the board or is missing.
static func fixed_name(glyphs: Array, i: int) -> String:
	if i + 1 >= glyphs.size():
		return ""
	var a: Dictionary = glyphs[i + 1]
	var p: Dictionary = a.get("p", {})
	if a.get("id") == "string" and p.get("mode") == "text":
		return str(p.get("text", "")).strip_edges()
	if a.get("id") == "value" and p.get("mode") == "num":
		return Glyphs.num_text(p.get("num", 0))
	return ""


## Does the card (card_name, glyphs) end up capsuling itself through fixed names? Every loop
## that a new card makes passes through that card, so checking the card being saved catches
## them all.
static func reaches_self(card_name: String, glyphs: Array, player_cards: Variant = null) -> bool:
	if card_name == "":
		return false
	var todo: Array[String] = capsule_names(glyphs)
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
			todo.append_array(capsule_names(c.glyphs))
	return false


## The player cards that `cards` capsule (by fixed name), recursively, that are not in
## `cards` already. Premade cards are left out: every game has them. Export adds these so a
## file works on its own.
static func dependencies(cards: Array, player_cards: Variant = null) -> Array:
	var have := {}
	for c in cards:
		have[c.name] = true
	var out := []
	var todo: Array[String] = []
	for c in cards:
		todo.append_array(capsule_names(c.glyphs))
	while not todo.is_empty():
		var nm: String = todo.pop_front()
		if have.has(nm):
			continue
		have[nm] = true
		var c := find(nm, false, player_cards)
		if c.is_empty() or c.pool != "player":
			continue
		out.append({"name": c.name, "glyphs": c.glyphs})
		todo.append_array(capsule_names(c.glyphs))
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
