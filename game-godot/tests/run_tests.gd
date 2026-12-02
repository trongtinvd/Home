extends SceneTree
## Run all tests without a window, from a terminal or GitHub Actions:
##
##   godot --headless --path game-godot -s res://tests/run_tests.gd
##
## (On Windows: Godot_v4.6-stable_win64_console.exe instead of godot.)
## Prints one line per test and exits with code 0 when everything passed, 1 otherwise,
## so a CI job fails when a test fails.
##
## -s runs this script INSTEAD of the main scene. It extends SceneTree (the main loop) and
## builds the real screen itself, so the designer / saved-card tests have their controls.
## This file must not name classes like TestRunner or CardDesigner: an -s script is
## compiled before the autoloads (Game, Glyphs) exist, and those classes use them.
## Main.tscn and its scripts are loaded later, at run time, when the autoloads are there.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1600, 900)  # headless windows start tiny
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var results: Array = await main.run_tests()
	var failed := results.filter(func(r): return not r.ok)
	for r in results:
		print(("  ok    " if r.ok else "  FAIL  ") + r.name + ("" if r.ok else "  — " + r.message))
	print("%d / %d passed" % [results.size() - failed.size(), results.size()])
	main.queue_free()  # free the screen before quitting, so Godot reports no leaks
	await process_frame
	quit(0 if failed.is_empty() and not results.is_empty() else 1)
