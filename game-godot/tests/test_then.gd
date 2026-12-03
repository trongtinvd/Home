extends TestSuite
## The Then node: run the second ability only if the first one succeeded.  (JS: tests/then.js)


func then_() -> Dictionary:
	return g("then")


## Magic damage on an empty zone: fizzles (fails).  (JS: NOPE)
func nope(n: float) -> Array:
	return md(n, auto("enemy", "empty"))


func register() -> void:
	var legal_cards := [
		["Then with two abilities", card([then_(), md(1), md(2)])],
		["Then with targets inside each ability", card([then_(), md(1), sum("X", 1, 1, pick("mine", "empty"))])],
		["Then nested: Then Then A B C", card([then_(), then_(), md(1), md(2), md(3)])],
		["Then nested in the second slot", card([then_(), md(1), then_(), md(2), md(3)])],
		["Then with a value as an input (2026-12-03: inputs take any node)", card([then_(), md(1), v(2)])],
	]
	for entry in legal_cards:
		var gl: Array = entry[1]
		test("Legal: " + entry[0], func(): eq(errors_text(gl), "", "should be legal"))

	var illegal := [
		["Then on its own", [then_()]],
		["Then with one ability", card([then_(), md(1)])],
		["Then with a String as an input", card([then_(), md(1), g("string")])],
		["Then followed by a leftover ability", card([then_(), md(1), md(2), md(3)])],
		["Then whose second slot is a Target", card([then_(), md(1), g("auto")])],
		["Then Then with only two abilities", card([then_(), then_(), md(1), md(2)])],
		["Target in front of Then (old style)", card([opp(), then_(), md(1), md(2)])],
	]
	for entry in illegal:
		var gl: Array = entry[1]
		test("Illegal: " + entry[0], func(): ok(not legal(gl), "should be illegal"))

	test("Then: first succeeds, so the second runs", func():
		await play(card([then_(), md(3), md(4)]))
		eq(hp("opp"), 93, "3 + 4 damage"))

	test("Then: first fails, so the second is skipped", func():
		await play(card([then_(), nope(3), md(4)]))
		eq(hp("opp"), 100, "second never ran")
		ok(logged("LOG_THEN_FIRST_FAILED"), "log says it was skipped"))

	test("Then: a skipped Target prompt counts as a fail", func():
		await play(card([then_(), md(3, pick()), md(4)]), [SKIP])
		eq(hp("opp"), 100, "second never ran"))

	test("Then: a missing target counts as a fail", func():
		await play(card([then_(), g("magicdmg"), v(3), md(4)]))
		eq(hp("opp"), 100, "second never ran"))

	test("Then: 0 damage still counts as a success", func():
		await play(card([then_(), md(0), md(4)]))
		eq(hp("opp"), 96, "second ran"))

	test("Then: negative damage still counts as a success", func():
		await play(card([then_(), md(-5), md(4)]))
		eq(hp("opp"), 96, "second ran"))

	test("Then: a summon that dies at once still counts as a success", func():
		await play(card([then_(), sum("Ghost", 1, 0), md(4)]))
		eq(hp("opp"), 96, "second ran"))

	test("Then Then A B C: all succeed, all run in order", func():
		await play(card([then_(), then_(), md(1), md(2), md(3)]))
		eq(hp("opp"), 94, "1 + 2 + 3"))

	test("Then Then A B C: B fails, so the inner Then fails and C is skipped", func():
		await play(card([then_(), then_(), md(1), nope(2), md(3)]))
		eq(hp("opp"), 99, "only A hit"))

	test("Then Then A B C: A fails, so B and C are skipped", func():
		await play(card([then_(), then_(), nope(1), md(2), md(3)]))
		eq(hp("opp"), 100, "nothing hit"))

	test("Then: a value 0 as the first input stops it, non-zero lets it go on", func():
		await play(card([then_(), v(0), md(4)]))
		eq(hp("opp"), 100, "0: second never ran")
		await play(card([then_(), v(2), md(4)]))
		eq(hp("opp"), 96, "2: second ran"))
