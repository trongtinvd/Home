class_name SavedCards
extends RefCounted
## Saved cards and the card file format (phase 10; JS: saved.js).
##
## Saved cards live in one file, `path` (user://saved_cards.json). "user://" is Godot's
## per-user data folder, named after the project (Project Settings > Application > Config > Name):
##   Windows  %APPDATA%\Godot\app_userdata\Glyphcast\   (the editor and exported builds share it)
##   Web      the browser's IndexedDB, per site
## (JS: localStorage key 'glyphcast.savedCards')
##
## The file uses the same format as Export, so a saved_cards.json can be imported elsewhere:
##   {"format": "glyphcast-cards", "version": 2, "cards": [{"name": ..., "glyphs": [{"id", "p"}, ...]}]}
## Version 2 (2026-12-03): one top node per card, logic nodes, capsules. Version 1 files still
## load; their cards with several top-level abilities just show as ILLEGAL until rebuilt.
## Version 3 (2026-12-03, card frames, see CardFrames):
##   spell  {"frame": "spell", "name", "hp": [nodes], "glyphs": [nodes]}
##   unit   {"frame": "unit", "name", "power": [nodes], "hp": [nodes], "types": [...],
##           "triggers": [...], "activate": [...], "passive": [...]}
## Version 1 / 2 cards load as spells without HP: ILLEGAL ("needs HP") until edited.
##
## Pool rules (2026-12-03, see CardPools): a card can't be saved or imported under a premade
## card's name, nor when it would capsule itself (a loop). Export adds the player cards a
## card capsules, so the file works on its own.
##
## Only static functions and one static var: no instance is ever made, you call
## SavedCards.load_all() etc. It changes no game state; the UI (SavedPanel) decides what
## to do with the cards.

const FORMAT := "glyphcast-cards"
const VERSION := 3

## Where the saved cards are kept. A static var (not a const) so the tests can point it
## at a scratch file and leave your real saved cards alone.
static var path := "user://saved_cards.json"

## The saved list as last read or written, so capsule lookups (CardPools.find runs on every
## designer redraw and every capsule call) don't read the file each time. Dropped whenever
## the file is written, `path` changes, or forget_cache() is called.
## (Not named reload(): every script already has a reload() method, which would reload
## this script and reset its static vars, `path` included.)
static var _cache: Variant = null
static var _cache_path := ""


# ---------- the saved list ----------

## Every saved card: [{name, glyphs}]. A missing or broken file gives []. Cards with nodes
## that no longer exist are kept (the list shows them as ILLEGAL), unlike an import, which
## skips them.  (JS: loadSaved)
static func load_all() -> Array:
	return cached().duplicate(true)


## The saved list, shared (not a copy): only read it.
static func cached() -> Array:
	if _cache == null or _cache_path != path:
		_cache = _read()
		_cache_path = path
	return _cache


## Forget the cached list (the file was changed by someone else, e.g. a test).
static func forget_cache() -> void:
	_cache = null


static func _read() -> Array:
	if not FileAccess.file_exists(path):
		return []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var list: Variant = _card_list(data)
	if list == null:
		return []
	var out := []
	for c in list:
		if c is Dictionary and c.get("name") is String and (c.get("glyphs") is Array or c.get("frame") == CardFrames.UNIT):
			out.append(_clean_card(c, c.name))
	return out


## Write the whole list. false = the file couldn't be written.  (JS: storeSaved)
static func store(cards: Array) -> bool:
	_cache = null
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(cards_to_json(cards))
	return true


## Save a card under its name; a saved card with the same name is replaced (and the new
## one goes to the end, like the web version).  (JS: #saveCard)
## frame = its frame fields (CardFrames.fields: frame, hp, power, types, abilities); none =
## a spell without HP (illegal until it gets one). Refused (false) when check_save() finds a problem.
static func save(card_name: String, glyphs: Array, frame: Dictionary = {}) -> bool:
	var c := {"name": card_name, "glyphs": Glyphs.clone(glyphs)}
	c.merge(CardFrames.fields(frame))
	if check_save(card_name, c) != "":
		return false
	var cards := load_all().filter(func(x): return x.name != card_name)
	cards.append(c)
	return store(cards)


## Why a card can't be saved under this name (a translation key), or "" if it can:
## SAVE_ERR_PREMADE_NAME (a premade card has that name), SAVE_ERR_LOOP (it would capsule itself).
## what = the card (Dictionary, every graph counts) or just its node list.
static func check_save(card_name: String, what: Variant, player_cards: Variant = null) -> String:
	if CardPools.is_premade_name(card_name):
		return "SAVE_ERR_PREMADE_NAME"
	var others: Array = (player_cards if player_cards != null else cached()).filter(func(c): return c.name != card_name)
	if CardPools.reaches_self(card_name, what, others):
		return "SAVE_ERR_LOOP"
	return ""


## Delete the saved card at index i (as shown in the list).
static func remove_at(i: int) -> bool:
	var cards := load_all()
	if i < 0 or i >= cards.size():
		return false
	cards.remove_at(i)
	return store(cards)


## Import a card file's text: its cards are saved, replacing saved cards with the same name.
## Returns {added, skipped, error, refused} (error = a translation key, "" if none).
## refused = [{name, reason}]: cards skipped by the pool rules (reason = check_save's key):
## a premade card's name, or a loop (checked with the file's cards already in place, so cards
## of the same file may capsule each other). Nothing is saved when there is an error or no
## card is left.  (JS: importCards)
static func import_text(text: String) -> Dictionary:
	var r := parse(text)
	var result := {"added": 0, "skipped": r.skipped, "error": r.error, "refused": []}
	if r.error or r.cards.is_empty():
		return result
	var incoming := []
	for c in r.cards:
		if CardPools.is_premade_name(c.name):
			result.refused.append({"name": c.name, "reason": "SAVE_ERR_PREMADE_NAME"})
		else:
			incoming.append(c)
	var names := {}
	for c in incoming:
		names[c.name] = true
	var cards := load_all().filter(func(c): return not names.has(c.name))
	var merged := cards + incoming
	# A card that loops is dropped. Dropping it can't create a loop elsewhere.
	var looping := {}
	for c in incoming:
		if CardPools.reaches_self(c.name, c, merged):
			looping[c.name] = true
			result.refused.append({"name": c.name, "reason": "SAVE_ERR_LOOP"})
	incoming = incoming.filter(func(c): return not looping.has(c.name))
	result.skipped += result.refused.size()
	if incoming.is_empty():
		return result
	cards.append_array(incoming)
	if not store(cards):
		result.error = "IMPORT_ERR_WRITE"
		return result
	result.added = incoming.size()
	return result


## The cards plus every player card they capsule (recursively), for Export.
static func with_dependencies(cards: Array) -> Array:
	return cards + CardPools.dependencies(cards)


# ---------- the file format ----------

## Cards -> the text of a card file (pretty-printed with tabs).  (JS: cardsToJson)
static func cards_to_json(cards: Array) -> String:
	var out := []
	for c in cards:
		out.append(card_json(c))
	return JSON.stringify({"format": FORMAT, "version": VERSION, "cards": out}, "\t", false)  # false: keep this key order


## One card as it is written in a file (version 3, see the top of this file).
static func card_json(c: Dictionary) -> Dictionary:
	var plain := func(list: Array): return list.map(func(g): return {"id": g.id, "p": g.p})
	if CardFrames.is_unit(c):
		var abilities := {}
		for kind in ["triggers", "activate", "passive"]:
			abilities[kind] = c.get(kind, []).map(func(a: Dictionary):
				var d := a.duplicate()
				for k in ["hp", "condition", "effect"]:
					if d.has(k):
						d[k] = plain.call(d[k])
				return d)
		return {"frame": CardFrames.UNIT, "name": c.name, "power": plain.call(c.get("power", [])),
			"hp": plain.call(c.get("hp", [])), "types": c.get("types", []).duplicate(),
			"triggers": abilities.triggers, "activate": abilities.activate, "passive": abilities.passive}
	var out := {"frame": CardFrames.SPELL, "name": c.name}
	if c.has("hp"):
		out.hp = plain.call(c.hp)
	out.glyphs = plain.call(c.get("glyphs", []))
	return out


## Read a card file. Accepts a full export file, a bare array of cards, or a single card.
## Returns {cards, skipped, error}: invalid cards (no name, no nodes, an unknown node) are
## skipped; missing params get their defaults.  (JS: parseCards)
static func parse(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK:
		return {"cards": [], "skipped": 0, "error": "IMPORT_ERR_JSON"}
	var list: Variant = _card_list(json.data)
	if list == null:
		return {"cards": [], "skipped": 0, "error": "IMPORT_ERR_NO_CARDS"}
	var cards := []
	var skipped := 0
	for c in list:
		if not valid_card(c):
			skipped += 1
			continue
		cards.append(_clean_card(c, c.name.strip_edges()))
	return {"cards": cards, "skipped": skipped, "error": ""}


## A card that can be imported: a name, at least one node (a spell's effect; a unit card
## needs none), every node of every graph known.  (JS: validCard)
static func valid_card(c: Variant) -> bool:
	if not (c is Dictionary and c.get("name") is String) or c.name.strip_edges() == "":
		return false
	var unit: bool = c.get("frame") == CardFrames.UNIT
	if not unit and not (c.get("glyphs") is Array and not c.glyphs.is_empty()):
		return false
	for list in CardFrames.glyph_lists(c):
		if not list is Array or not list.all(func(g): return g is Dictionary and g.get("id") is String and Glyphs.DEFS.has(g.id)):
			return false
	return true


## A name that is safe as a file name: "Fire Bolt!" -> "Fire_Bolt".  (JS: fileSafe)
static func file_safe(card_name: String) -> String:
	var s := RegEx.create_from_string("[^\\w\\-]+").sub(card_name, "_", true)
	while s.begins_with("_"):
		s = s.substr(1)
	while s.ends_with("_"):
		s = s.left(-1)
	return s if s != "" else "card"


## The list of cards inside parsed JSON, or null.
static func _card_list(data: Variant) -> Variant:
	if data is Array:
		return data
	if data is Dictionary:
		if data.get("cards") is Array:
			return data.cards
		if data.has("glyphs"):
			return [data]
	return null


## A card read from a file, with its name and every graph cleaned (_clean_glyphs). Fields of
## the wrong type are dropped (CardFrames reports what is missing).
static func _clean_card(c: Dictionary, card_name: String) -> Dictionary:
	var out := {"name": card_name, "glyphs": _clean_glyphs(c.glyphs) if c.get("glyphs") is Array else []}
	if c.get("frame") == CardFrames.UNIT:
		out.frame = CardFrames.UNIT
		for k in ["power", "hp"]:
			out[k] = _clean_glyphs(c[k]) if c.get(k) is Array else []
		out.types = c.types.filter(func(t): return t is String) if c.get("types") is Array else []
		for kind in ["triggers", "activate", "passive"]:
			out[kind] = []
			if not c.get(kind) is Array:
				continue
			for a in c[kind]:
				if not a is Dictionary:
					continue
				var d := {}
				match kind:
					"triggers":
						d.when = str(a.get("when", "summoned"))
						d.scope = str(a.get("scope", "self"))
					"activate":
						d.name = str(a.get("name", ""))
				for k in (["condition", "effect"] if kind == "passive" else ["hp", "condition", "effect"]):
					d[k] = _clean_glyphs(a[k]) if a.get(k) is Array else []
				out[kind].append(d)
	else:
		out.frame = CardFrames.SPELL
		if c.get("hp") is Array:
			out.hp = _clean_glyphs(c.hp)
	return out


## Plain {id, p} nodes with every param present: defaults first, the file's values on top.
## Unknown ids are kept as they are (CardCheck reports them).
static func _clean_glyphs(glyphs: Array) -> Array:
	var out := []
	for g in glyphs:
		if not (g is Dictionary and g.get("id") is String):
			out.append({"id": "?", "p": {}})
			continue
		var p: Dictionary = g.p if g.get("p") is Dictionary else {}
		out.append(Glyphs.make(g.id, p.duplicate(true)) if Glyphs.DEFS.has(g.id) else {"id": g.id, "p": p.duplicate(true)})
	return out


# ---------- readable text ----------
# A plain-text dump of cards. Not used by the UI yet (same as the web version, where only
# the tests use it); handy for pasting a card into a chat.  (JS: cardText / exportText)

static func export_text(cards: Array) -> String:
	var used: Array[String] = []
	for c in cards:
		for g in c.glyphs:
			if not used.has(g.id):
				used.append(g.id)
	var lines := [_t("EXPORT_HEADER", {"n": cards.size()}), _t("EXPORT_HELP"), ""]
	lines.append("\n\n".join(PackedStringArray(cards.map(card_text))))
	lines.append("")
	lines.append(_t("EXPORT_NODES_USED"))
	for id in used:
		lines.append(_t("EXPORT_NODE_LINE", {"node": Glyphs.name_of(id), "cat": Glyphs.category(id), "desc": Glyphs.description(id)}))
	return "\n".join(PackedStringArray(lines))


static func card_text(c: Dictionary) -> String:
	var glyphs: Array = c.glyphs
	var analysis := CardCheck.analyze(glyphs)
	var errors := CardCheck.errors(glyphs)
	var card_name: String = c.name if c.name != "" else _t("CARD_UNNAMED")
	var out := [_t("EXPORT_CARD", {"name": card_name}) + (_t("EXPORT_ILLEGAL") if errors else "")]
	for i in glyphs.size():
		var g: Dictionary = glyphs[i]
		var a: Dictionary = analysis[i]
		var node := Glyphs.name_of(g.id)
		if a.role != "":
			node = _t("EXPORT_INPUT", {"role": a.role, "node": node})
		var params := param_text(g)
		if params != "":
			node = _t("NODE_DETAIL", {"node": node, "detail": params})
		out.append("  ".repeat(a.depth + 1) + "%d. %s" % [i + 1, node])
		for w in a.warn:
			out.append("  ".repeat(a.depth + 2) + "⚠ " + w)
	for e in errors:
		out.append("  ✖ " + e)
	out.append("  JSON: " + JSON.stringify({"name": c.name, "glyphs": glyphs.map(func(g): return {"id": g.id, "p": g.p})}))
	return "\n".join(PackedStringArray(out))


## "Group: Enemy creatures, Combine: Greatest, Stat: Power".  (JS: paramText)
static func param_text(g: Dictionary) -> String:
	if not Glyphs.DEFS.has(g.id):
		return ""
	var parts := []
	for spec in Glyphs.visible_params(g):
		var v: Variant = g.p.get(spec.key)
		var text := str(v)
		if spec.type == "select":
			for o in spec.options:
				if o[0] == v:
					text = _t(o[1])
		elif spec.type == "text":
			text = _t("STRING_QUOTED", {"text": v})
		else:
			text = Glyphs.num_text(v)
		parts.append(_t("EXPORT_PARAM", {"label": _t(spec.label), "value": text}))
	return ", ".join(PackedStringArray(parts))


## Static functions have no tr() (that's a method of Object instances), so translate here.
static func _t(key: String, args: Dictionary = {}) -> String:
	var text := String(TranslationServer.translate(key))
	return text.format(args) if args else text
