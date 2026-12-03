extends TestSuite
## Logic nodes and the one-top-node rule (2026-12-03): If, And, All, Any, Choose, Then with
## any inputs, Math1, the new Math2 comparisons. Every node returns a number; non-zero = true.


## Magic damage on an empty enemy zone: fails (gives 0).
func nope(n: float) -> Array:
	return md(n, auto("enemy", "empty"))


func s(text_: String) -> Dictionary:
	return g("string", {"text": text_})


## Evaluate a card's top node directly and get its number (no spell zone, no picks).
func ev(glyphs: Array) -> float:
	var trees: Array = Game.rules.parse_card(glyphs)
	var r: float = await Game.rules.eval_any(trees[0])
	return r


func register() -> void:
	# --- the card checker ---
	var legal_cards := [
		["If with values and abilities", card([g("if"), v(1), md(3), md(5)])],
		["If whose condition is an ability", card([g("if"), md(1), md(3), v(1)])],
		["And with two abilities", card([g("and"), md(1), md(2)])],
		["All with Count 3", card([g("all", {"count": 3}), md(1), md(2), v(0)])],
		["Any with Count 2", card([g("any"), md(1), nope(2)])],
		["Choose with two abilities", card([g("choose"), md(1), sum()])],
		["Nested logic: If(And(...), All(...), Value 1)", card([g("if"), g("and"), v(1), v(1), g("all"), md(1), md(2), v(1)])],
		["Math1 and comparisons feeding an If", card([g("if"), g("math2", {"op": "gt"}), g("math1", {"op": "not"}), v(0), v(0), md(1), md(2)])],
	]
	for entry in legal_cards:
		var gl: Array = entry[1]
		test("Legal: " + entry[0], func(): eq(errors_text(gl), "", "should be legal"))

	var illegal := [
		["If with a missing branch", card([g("if"), v(1), md(3)])],
		["All with Count 3 but two inputs", card([g("all", {"count": 3}), md(1), md(2)])],
		["A String as a condition", card([g("if"), s("yes"), md(1), md(2)])],
		["A Target as an input of And", card([g("and"), md(1), g("tme")])],
		["Two top nodes", card([md(1), md(2)])],
	]
	for entry in illegal:
		var gl: Array = entry[1]
		test("Illegal: " + entry[0], func(): ok(not legal(gl), "should be illegal"))

	test("Leftover nodes are reported on the leftover node", func():
		var an := CardCheck.analyze(card([md(1), md(2)]))
		ok(any_contains(an[3].err, text("CHECK_EXTRA_NODE")), "second Magic damage is left over")
		eq(an[0].err.size(), 0, "the top node itself is fine"))

	test("All / Any: Count sets the inputs, kept between 2 and 8", func():
		eq(Glyphs.args_of(g("all", {"count": 5})).size(), 5, "5 inputs")
		eq(Glyphs.args_of(g("any", {"count": 99})).size(), 8, "at most 8")
		eq(Glyphs.args_of(g("any", {"count": 1.0})).size(), 2, "at least 2"))

	# --- If ---
	test("If: non-zero condition runs only the first branch", func():
		await play(card([g("if"), v(2), md(3), md(5)]))
		eq(hp("opp"), 97, "3 damage, the other branch never ran"))

	test("If: zero condition runs only the second branch", func():
		await play(card([g("if"), v(0), md(3), md(5)]))
		eq(hp("opp"), 95, "5 damage"))

	test("If: an ability as the condition runs once; its fail picks the second branch", func():
		await play(card([g("if"), md(1, [g("tme")]), md(3), md(5)]))
		eq(hp("me"), 99, "the condition ran once")
		eq(hp("opp"), 97, "it succeeded: first branch")
		await play(card([g("if"), nope(1), md(3), md(5)]))
		eq(hp("opp"), 92, "it failed: second branch"))

	test("If gives back what its branch gave (Value 1 = do nothing but succeed)", func():
		eq(await ev(card([g("if"), v(1), v(7), v(2)])), 7, "7 from the first branch")
		eq(await ev(card([g("if"), v(0), md(3), v(1)])), 1, "Value 1 in the second branch")
		eq(hp("opp"), 100, "the first branch never ran"))

	# --- Then with any inputs ---
	test("Then: values count as success when non-zero", func():
		eq(await ev(card([g("then"), v(3), v(4)])), 1, "both non-zero: 1")
		eq(await ev(card([g("then"), v(3), v(0)])), 0, "second zero: 0"))

	# --- And / All / Any ---
	test("And runs both even when the first fails, and gives 0", func():
		eq(await ev(card([g("and"), nope(1), md(2)])), 0, "one failed: 0")
		eq(hp("opp"), 98, "the second still ran")
		eq(await ev(card([g("and"), md(1), md(2)])), 1, "both succeed: 1")
		eq(hp("opp"), 95, "and both ran"))

	test("All runs every input; 1 only if all are non-zero", func():
		eq(await ev(card([g("all", {"count": 3}), md(1), nope(1), md(2)])), 0, "one failed")
		eq(hp("opp"), 97, "1 + 2: everything ran")
		eq(await ev(card([g("all", {"count": 3}), md(1), v(5), md(2)])), 1, "all non-zero"))

	test("Any runs every input; 1 if at least one is non-zero", func():
		eq(await ev(card([g("any", {"count": 3}), nope(1), md(2), md(3)])), 1, "two succeed")
		eq(hp("opp"), 95, "both ran, not just the first success")
		eq(await ev(card([g("any"), nope(1), v(0)])), 0, "nothing non-zero"))

	# --- Choose ---
	test("Choose runs the picked input only", func():
		await play(card([g("choose"), md(3), md(5)]), ["branch:1"])
		eq(hp("opp"), 95, "second picked: 5 damage")
		await play(card([g("choose"), md(3), md(5)]), ["branch:0"])
		eq(hp("opp"), 92, "first picked: 3 damage"))

	test("Choose: skipping runs nothing; a wrong answer asks again", func():
		await play(card([g("choose"), md(3), md(5)]), [SKIP])
		eq(hp("opp"), 100, "skipped")
		ok(logged("LOG_CHOOSE_SKIPPED"), "logged")
		var left: int = await play(card([g("choose"), md(3), md(5)]), ["zone:1:0", "branch:0"])
		eq(left, 0, "both answers used")
		eq(hp("opp"), 97, "the second answer counted"))

	test("Choose inside If: the pick comes after the condition", func():
		await play(card([g("if"), v(1), g("choose"), md(1), md(2), md(9)]), ["branch:1"])
		eq(hp("opp"), 98, "2 damage"))

	test("Fork (premade): damage or a summoned Wolf", func():
		await play(sample("Fork"), ["branch:0"])
		eq(hp("opp"), 95, "5 damage")
		var left: int = await play(sample("Fork"), ["branch:1", zone_key(3, 0)])
		eq(left, 0, "branch + zone picked")
		ok(unit_at(3, 0) != null and unit_at(3, 0).name == "Wolf", "a Wolf"))

	test("Finisher (premade): 10 damage only under 20 HP", func():
		await play(sample("Finisher"))
		eq(hp("opp"), 98, "100 HP: 2 damage")
		Game.players.opp.hp = 15
		await play(sample("Finisher"))
		eq(hp("opp"), 5, "15 HP: 10 damage"))

	test("Twin Sprites (premade): And of two Summons", func():
		await play(sample("Twin Sprites"))
		eq(units_on("mine").filter(func(u): return u.name == "Sprite").size(), 2, "two Sprites"))

	# --- Math1 / Math2 ---
	test("Math1: Not, 1 − x, rounding", func():
		eq(await ev(card([g("math1", {"op": "not"}), v(0)])), 1, "not 0 = 1")
		eq(await ev(card([g("math1", {"op": "not"}), v(-3)])), 0, "not -3 = 0")
		eq(await ev(card([g("math1", {"op": "oneminus"}), v(0.25)])), 0.75, "1 − 0.25")
		eq(await ev(card([g("math1", {"op": "up"}), v(2.1)])), 3, "up")
		eq(await ev(card([g("math1", {"op": "down"}), v(2.9)])), 2, "down")
		eq(await ev(card([g("math1", {"op": "near"}), v(2.5)])), 3, "nearest"))

	test("Math2 comparisons give 1 or 0", func():
		var m := func(op: String, a: float, b: float): return card([g("math2", {"op": op}), v(a), v(b)])
		eq(await ev(m.call("gt", 3, 2)), 1, "3 > 2")
		eq(await ev(m.call("gt", 2, 2)), 0, "2 > 2")
		eq(await ev(m.call("lt", 1, 2)), 1, "1 < 2")
		eq(await ev(m.call("eq", 2, 2)), 1, "2 = 2")
		eq(await ev(m.call("eq", 2, 2.5)), 0, "2 = 2.5")
		eq(await ev(m.call("step", 5, 5)), 1, "step(5, 5): B >= edge")
		eq(await ev(m.call("step", 5, 4)), 0, "step(5, 4)"))

	test("Math2 Equal uses the epsilon from the settings", func():
		var gl := card([g("math2", {"op": "eq"}), g("math2", {"op": "add"}), v(0.1), v(0.2), v(0.3)])
		eq(await ev(gl), 1, "0.1 + 0.2 = 0.3 within the default epsilon")
		Settings.overrides["rules/equal_epsilon"] = 0.0
		eq(await ev(card([g("math2", {"op": "eq"}), v(1), v(1.0001)])), 0, "epsilon 0: not equal"))
