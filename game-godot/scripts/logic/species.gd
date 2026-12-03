class_name Species
extends RefCounted
## The tree of life for unit types (2026-12-03): data/species.json, made from the user's
## Species.js by tools/species_to_json.js. Only species for now (tribes, titles and jobs
## come later as their own trees).
##
## Every node has a canonical name and aliases ("Canis lupus" = "wolf", "gray wolf").
## Names are matched without caring about case or extra spaces, like the JS speciesIs():
## the first node that uses a name wins when two nodes share an alias.
##
##   Species.is_a("dog", "Mammalia")   -> true   (a dog descends from the mammals)
##   Species.is_a("dog", "wolf")       -> true   (Canis lupus familiaris is under Canis lupus)
##   Species.is_a("human", "Aves")     -> false
##   Species.is_a("Unicorn", "Mammalia") -> false (not in the tree)
##
## Static only; the file is read once, the first time anything asks.

const PATH := "res://data/species.json"

## [{name, aliases, parent (index, -1 = root)}], parents before children.
static var _nodes: Array = []
## normalized name or alias -> node index
static var _by_key := {}


## "  Canis   Lupus " -> "canis lupus"  (JS: normalizeSpeciesName)
static func normalize(text: String) -> String:
	var parts := text.strip_edges().to_lower().split(" ", false)
	return " ".join(parts)


static func _load() -> void:
	if not _nodes.is_empty():
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not (data is Dictionary and data.get("nodes") is Array):
		push_warning("Species: can't read " + PATH)
		return
	for n in data.nodes:
		var i := _nodes.size()
		_nodes.append({"name": str(n[0]), "aliases": n[1], "parent": int(n[2])})
		for key in [n[0]] + Array(n[1]):
			var k := normalize(str(key))
			if not _by_key.has(k):  # first definition wins
				_by_key[k] = i


## Index of the node a name or alias points to, or -1.
static func find(text: String) -> int:
	_load()
	return _by_key.get(normalize(text), -1)


## The canonical name for a name or alias ("dog" -> "Canis lupus familiaris"), or "".
static func canonical(text: String) -> String:
	var i := find(text)
	return _nodes[i].name if i >= 0 else ""


static func exists(text: String) -> bool:
	return find(text) >= 0


## Is a the same taxon as b, or does it descend from b?  (JS: speciesIs)
static func is_a(a: String, b: String) -> bool:
	var ia := find(a)
	var ib := find(b)
	if ia < 0 or ib < 0:
		return false
	while ia >= 0:
		if ia == ib:
			return true
		ia = _nodes[ia].parent
	return false


## Does any of `types` (a unit's species list) count as `b`?
static func any_is_a(types: Array, b: String) -> bool:
	return types.any(func(t): return is_a(str(t), b))


## Every name and alias -> its canonical name.
static func all_names() -> Dictionary:
	_load()
	var out := {}
	for n in _nodes:
		for key in [n.name] + Array(n.aliases):
			if not out.has(key):
				out[key] = n.name
	return out


## The best matches for what is being typed, for the types editor:
## [{text (the name or alias that matched), name (canonical)}], at most `limit`, one per
## species. Ranked: exact match, then names starting with the text, then names containing
## it, then the rest by edit distance (so "wofl" still finds the wolf).
static func search(text: String, limit := 8) -> Array:
	_load()
	var q := normalize(text)
	if q == "":
		return []
	var best := {}  # node index -> [score, matched text]
	for i in _nodes.size():
		var n: Dictionary = _nodes[i]
		for key in [n.name] + Array(n.aliases):
			var k := normalize(str(key))
			var score: float
			if k == q:
				score = 4.0
			elif k.begins_with(q):
				score = 3.0 + q.length() / float(k.length())
			elif k.contains(q):
				score = 2.0 + q.length() / float(k.length())
			else:
				# Edit distance to the whole name and to each of its words, so a typo in one word
				# ("wofl" ~ "wolf", 1 swap) still scores high in a long name.
				score = _closeness(q, k)
				for word in k.split(" ", false):
					score = maxf(score, _closeness(q, word) - 0.05)
			if not best.has(i) or score > best[i][0]:
				best[i] = [score, str(key)]
	var ranked := best.keys().filter(func(i): return best[i][0] > 0.4)
	ranked.sort_custom(func(a, b):
		if best[a][0] != best[b][0]:
			return best[a][0] > best[b][0]
		return a < b)  # same score: tree order, so the result doesn't depend on sort stability
	var out := []
	for i in ranked.slice(0, limit):
		out.append({"text": best[i][1], "name": _nodes[i].name})
	return out


## 1 = the same text, 0 = nothing alike: 1 − edit distance / longer length.
static func _closeness(a: String, b: String) -> float:
	var n := maxi(a.length(), b.length())
	return 1.0 - float(distance(a, b)) / n if n > 0 else 1.0


## Edit distance (insert, delete, change a letter, or swap two neighbours: "wofl" -> "wolf"
## is 1). The "optimal string alignment" variant of Damerau-Levenshtein.
static func distance(a: String, b: String) -> int:
	var rows := []
	for i in a.length() + 1:
		var row := PackedInt32Array()
		row.resize(b.length() + 1)
		row[0] = i
		rows.append(row)
	for j in b.length() + 1:
		rows[0][j] = j
	for i in range(1, a.length() + 1):
		for j in range(1, b.length() + 1):
			var cost := 0 if a[i - 1] == b[j - 1] else 1
			var d := mini(mini(rows[i - 1][j] + 1, rows[i][j - 1] + 1), rows[i - 1][j - 1] + cost)
			if i > 1 and j > 1 and a[i - 1] == b[j - 2] and a[i - 2] == b[j - 1]:
				d = mini(d, rows[i - 2][j - 2] + 1)
			rows[i][j] = d
	return rows[a.length()][b.length()]
