class_name Ledger
extends RefCounted
## Helpers for damage ledgers (2026-12-03): the list of hits a unit or a spell on the spell
## zone has taken, one entry per hit: {amount, card_id, card_name, via, entry_id, play_no}.
## Units keep theirs in Unit.damage, spell-zone entries in card.damage. Static only.


static func total(ledger: Array) -> float:
	var t := 0.0
	for d in ledger:
		t += float(d.amount)
	return t


## Take up to `amount` off the ledger, newest entries first (the last one hit is split when
## only part of it goes). Returns how much was removed.
static func remove(ledger: Array, amount: float) -> float:
	var left := maxf(0.0, amount)
	var removed := 0.0
	while left > 0 and not ledger.is_empty():
		var d: Dictionary = ledger.back()
		var take := minf(left, float(d.amount))
		d["amount"] = float(d.amount) - take
		left -= take
		removed += take
		if d.amount <= 0:
			ledger.pop_back()
	return removed


## The ledger grouped by source (the spell-zone entry that dealt it), in the order the
## sources first hit: "Fire Ball 3 · Double Fire Ball 3×2". Equal amounts are counted
## (3×2), different ones added (3+1).
static func text(ledger: Array) -> String:
	var groups := {}  # entry key -> [name, amounts]
	var order := []
	for d in ledger:
		var key := str(d.get("entry_id", d.get("card_id", -1))) + "|" + str(d.get("card_name", ""))
		if not groups.has(key):
			var nm: String = d.get("card_name", "")
			groups[key] = [nm if nm != "" else String(TranslationServer.translate("SOURCE_UNKNOWN")), []]
			order.append(key)
		groups[key][1].append(float(d.amount))
	var parts := []
	for key in order:
		var amounts: Array = groups[key][1]
		var same := amounts.all(func(a): return a == amounts[0])
		var nums := Glyphs.num_text(amounts[0]) + ("×%d" % amounts.size() if amounts.size() > 1 else "") if same \
				else "+".join(PackedStringArray(amounts.map(func(a): return Glyphs.num_text(a))))
		parts.append("%s %s" % [groups[key][0], nums])
	return " · ".join(PackedStringArray(parts))
