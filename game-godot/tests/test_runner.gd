class_name TestRunner
extends RefCounted
## Runs every test suite in SUITES and returns the results (phase 12; JS: tests/runner.js).
##
## Used two ways:
##   - in the game: the Run tests button (main.gd run_tests)
##   - headless, from a terminal or GitHub Actions:  godot --headless -s res://tests/run_tests.gd
##
## Each test starts from a fresh board (the 7 sample creatures, 100 HP each, no demo
## attachments), an empty hand / spell zone / graveyard / deck, and a scratch saved-cards
## file. Your own game is put aside first and put back afterwards: Game's state lives in
## plain variables (board, players, hand...), so we keep the old values, give Game new
## ones for the tests, and assign the old ones back at the end.
##
## Game.mute_events stops every event on its way to the screen, and Game.log_mute sends
## log lines to Game.test_log instead, so nothing of the tests shows up in your game.
##
## A result is {name, ok, message}: message = the first failed check (empty when ok).

const SUITES := [
	"res://tests/test_fizzles.gd",
	"res://tests/test_combinations.gd",
	"res://tests/test_groupstat.gd",
	"res://tests/test_rules_2026_12_01.gd",
	"res://tests/test_then.gd",
	"res://tests/test_attachments.gd",
	"res://tests/test_designer.gd",
	"res://tests/test_saved_cards.gd",
	"res://tests/test_logic.gd",
	"res://tests/test_capsules.gd",
	"res://tests/test_pools.gd",
	"res://tests/test_frames.gd",
	"res://tests/test_triggers.gd",
	"res://tests/test_activate.gd",
	"res://tests/test_passive.gd",
]
## Where the saved-card tests write (not your real saved cards).
const SCRATCH_SAVED := "user://test_saved_cards.json"

## Things the UI hands over: {"designer": CardDesigner, "saved": SavedPanel}. Tests that
## need one of them pass (are skipped) when it's missing.
var context := {}
## [{name, fn}] in the order they were added.
var _tests: Array = []
## The suite objects. Kept here so their lambdas stay valid while the tests run.
var _suites: Array = []
## The first failed check of the test that is running, "" = none so far.
var _failure := ""


## Called by the suites (TestSuite.test).
func add(test_name: String, fn: Callable) -> void:
	_tests.append({"name": test_name, "fn": fn})


## Called by the suites' checks (TestSuite.ok / eq). Only the first failure is kept,
## like the web version's exception stopping the test.
func fail(message: String) -> void:
	if _failure == "":
		_failure = message


## Run everything. A coroutine: tests `await` plays (they finish at once, but the
## functions are coroutines because a play *could* wait for a target pick).
func run_all(ctx := {}) -> Array:
	context = ctx
	for path in SUITES:
		var suite: TestSuite = load(path).new()
		suite.runner = self
		_suites.append(suite)
		suite.register()

	var keep := _put_game_aside()
	var results := []
	for t in _tests:
		_fresh_game()
		_failure = ""
		await t.fn.call()
		Game.test_picks = null
		results.append({"name": t.name, "ok": _failure == "", "message": _failure})
	_bring_game_back(keep)
	# The suites point at this runner and the runner at the suites: a reference cycle,
	# which RefCounted can't free by itself. Break it now that we're done.
	for suite in _suites:
		suite.runner = null
	_suites.clear()
	_tests.clear()
	return results


func _put_game_aside() -> Dictionary:
	var keep := {
		"board": Game.board, "players": Game.players, "hand": Game.hand, "queue": Game.queue,
		"gy": Game.gy, "deck": Game.deck, "play_no": Game.play_no,
		"over": Game.over, "busy": Game.busy, "demo": Game.demo_attachments,
		"unit_counts": Game.unit_counts, "history": Game.history, "pending_triggers": Game.pending_triggers,
		"bindings": Game.bindings, "turn_player": Game.turn_player,
		"saved_path": SavedCards.path,
	}
	Game.mute_events = true
	Game.log_mute = true
	Game.demo_attachments = false
	SavedCards.path = SCRATCH_SAVED
	return keep


## A new board and empty card lists for the next test.  (JS: the loop body in runTests)
func _fresh_game() -> void:
	Game.board = Board.new(Game.ROWS, Game.COLS)
	Game.hand = []
	Game.queue = []
	Game.gy = []
	Game.deck = []
	Settings.overrides.clear()
	Game.test_log.clear()
	Game.test_log_keys.clear()
	Game.test_sorts = []
	Game.turn_player = "me"
	Game.reset_board()  # the sample creatures, new players, over / busy off, no triggers waiting
	DirAccess.remove_absolute(SCRATCH_SAVED)  # no saved cards
	SavedCards.forget_cache()


func _bring_game_back(keep: Dictionary) -> void:
	DirAccess.remove_absolute(SCRATCH_SAVED)
	SavedCards.forget_cache()
	Settings.overrides.clear()
	for k in ["board", "players", "hand", "queue", "gy", "deck", "play_no", "over", "busy",
			"unit_counts", "history", "pending_triggers", "bindings", "turn_player"]:
		Game.set(k, keep[k])
	Game.demo_attachments = keep.demo
	SavedCards.path = keep.saved_path
	Game.test_picks = null
	Game.test_sorts = []
	Game.log_mute = false
	Game.mute_events = false
	Game.test_log.clear()
	Game.test_log_keys.clear()
	Game.state()  # one fresh snapshot of your game for the screen
