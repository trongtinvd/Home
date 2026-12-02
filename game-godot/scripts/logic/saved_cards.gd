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
##   {"format": "glyphcast-cards", "version": 1, "cards": [{"name": ..., "glyphs": [{"id", "p"}, ...]}]}
##
## Only static functions and one static var: no instance is ever made, you call
## SavedCards.load_all() etc. It changes no game state; the UI (SavedPanel) decides what
## to do with the cards.

const FORMAT := "glyphcast-cards"
const VERSION := 1

## Where the saved cards are kept. A static var (not a const) so the tests can point it
## at a scratch file and leave your real saved cards alone.
static var path := "user://saved_cards.json"


# ---------- the saved list ----------

## Every saved card: [{name, glyphs}]. A missing or broken file gives []. Cards with nodes
## that no longer exist are kept (the list shows them as ILLEGAL), unlike an import, which
## skips them.  (JS: loadSaved)
static func load_all() -> Array:
	if not FileAccess.file_exists(path):
		return []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var list: Variant = _card_list(data)
	if list == null:
		return []
	var out := []
	for c in list:
		if c is Dictionary and c.get("name") is String and c.get("glyphs") is Array:
			out.append({"name": c.name, "glyphs": _clean_glyphs(c.glyphs)})
	return out


## Write the whole list. false = the file couldn't be written.  (JS: storeSaved)
static func store(cards: Array) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(cards_to_json(cards))
	return true


## Save a card under its name; a saved card with the same name is replaced (and the new
## one goes to the end, like the web version).  (JS: #saveCard)
static func save(card_name: String, glyphs: Array) -> bool:
	var cards := load_all().filter(func(c): return c.name != card_name)
	cards.append({"name": card_name, "glyphs": Glyphs.clone(glyphs)})
	return store(cards)


## Delete the saved card at index i (as shown in the list).
static func remove_at(i: int) -> bool:
	var cards := load_all()
	if i < 0 or i >= cards.size():
		return false
	cards.remove_at(i)
	return store(cards)


## Import a card file's text: its cards are saved, replacing saved cards with the same name.
## Returns {added, skipped, error} (error = a translation key, "" if none). Nothing is
## saved when there is an error or no valid card.  (JS: importCards)
static func import_text(text: String) -> Dictionary:
	var r := parse(text)
	var result := {"added": 0, "skipped": r.skipped, "error": r.error}
	if r.error or r.cards.is_empty():
		return result
	var names := {}
	for c in r.cards:
		names[c.name] = true
	var cards := load_all().filter(func(c): return not names.has(c.name))
	cards.append_array(r.cards)
	if not store(cards):
		result.error = "IMPORT_ERR_WRITE"
		return result
	result.added = r.cards.size()
	return result


# ---------- the file format ----------

## Cards -> the text of a card file (pretty-printed with tabs).  (JS: cardsToJson)
static func cards_to_json(cards: Array) -> String:
	var out := []
	for c in cards:
		out.append({"name": c.name, "glyphs": c.glyphs.map(func(g): return {"id": g.id, "p": g.p})})
	return JSON.stringify({"format": FORMAT, "version": VERSION, "cards": out}, "\t", false)  # false: keep this key order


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
		cards.append({"name": c.name.strip_edges(), "glyphs": _clean_glyphs(c.glyphs)})
	return {"cards": cards, "skipped": skipped, "error": ""}


## A card that can be imported: a name, at least one node, every node known.  (JS: validCard)
static func valid_card(c: Variant) -> bool:
	if not (c is Dictionary and c.get("name") is String and c.get("glyphs") is Array):
		return false
	if c.name.strip_edges() == "" or c.glyphs.is_empty():
		return false
	return c.glyphs.all(func(g): return g is Dictionary and g.get("id") is String and Glyphs.DEFS.has(g.id))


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
