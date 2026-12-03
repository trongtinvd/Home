extends TestSuite
## Group stat (Backstab) and the card text / file export.  (JS: tests/groupstat.js)


func backstab() -> Array:
	return card([g("magicdmg"), opp(), g("groupstat", {"group": "enemy", "agg": "max", "stat": "power"})])


func register() -> void:
	test("Backstab hits the opponent for the greatest enemy power", func():
		await play(backstab())
		eq(hp("opp"), 95, "Wraith has 5 power: 5 damage"))

	test("Backstab ignores my own creatures", func():
		Game.board.place(Unit.new("Giant", 20, 5), 3, 0)
		await play(backstab())
		eq(hp("opp"), 95, "still 5 damage"))

	test("Backstab with no enemy creatures deals 0", func():
		clear_rows(0, 1)
		await play(backstab())
		eq(hp("opp"), 100, "0 damage"))

	test("Group stat: total, count, lowest, average", func():
		eq(Game.rules.eval_group({"group": "enemy", "agg": "sum", "stat": "power"}), 16, "total enemy power")
		eq(Game.rules.eval_group({"group": "enemy", "agg": "count", "stat": "power"}), 6, "enemy count")
		eq(Game.rules.eval_group({"group": "mine", "agg": "min", "stat": "hp"}), 6, "lowest my HP")
		eq(Game.rules.eval_group({"group": "all", "agg": "avg", "stat": "power"}), 18.0 / 7.0, "average power of all"))

	test("Group stat works inside Math", func():
		await play(card([g("magicdmg"), opp(), g("math2", {"op": "mul"}),
				g("groupstat", {"group": "enemy", "agg": "max", "stat": "power"}), v(2)]))
		eq(hp("opp"), 90, "5 x 2"))

	test("Legal: Backstab", func(): eq(errors_text(backstab()), "", "should be legal"))

	test("Group stat on its own is legal but warned about", func():
		eq(errors_text([g("groupstat")]), "", "a value on top is legal")
		ok(CardCheck.analyze([g("groupstat")])[0].warn.size() > 0, "warned"))

	# The text dump is English here, like the web test (the game has only English so far).
	test("Export lists every node and round-trips the JSON", func():
		var c := {"name": "Backstab", "glyphs": sample("Backstab")}
		var t := SavedCards.export_text([c])
		ok("Card: Backstab" in t, "has the name")
		ok("Group stat (Group: Enemy creatures, Combine: Greatest, Stat: Power)" in t, "has Group stat params")
		ok("Target ← Opponent" in t, "shows the target as an input")
		var m := RegEx.create_from_string("JSON: (.*)").search(t)
		if not ok(m != null, "has a JSON line"):
			return
		var j: Variant = JSON.parse_string(m.get_string(1))
		if not ok(j is Dictionary, "the JSON line parses"):
			return
		eq(j.glyphs.size(), 3, "3 nodes in JSON")
		eq(errors_text(j.glyphs), "", "JSON card is legal"))

	test("JSON export file round-trips through import parsing", func():
		var c := {"name": "Backstab", "glyphs": sample("Backstab")}
		var r := SavedCards.parse(SavedCards.cards_to_json([c]))
		if not eq(r.cards.size(), 1, "1 card"):
			return
		eq(r.cards[0].name, "Backstab", "name")
		eq(r.cards[0].glyphs.size(), 3, "3 nodes")
		eq(errors_text(r.cards[0].glyphs), "", "imported card is legal")
		eq(SavedCards.parse(JSON.stringify(c)).cards.size(), 1, "bare single card accepted")
		eq(SavedCards.parse(JSON.stringify([c, {"name": "x", "glyphs": [{"id": "nope", "p": {}}]}])).skipped, 1, "unknown node skipped")
		ok(SavedCards.parse("{oops").error != "", "bad JSON reported"))
