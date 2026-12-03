class_name TargetRequest
extends RefCounted
## "The rules are waiting for you to pick a target." Made by Rules when a Target glyph
## resolves, sent to the UI inside a "choose" event, answered with Game.choose_target(key).
##   (JS: the Promise made by pickTarget, resolved by choose())
##
## The rules code does `var k = await request.chosen`: the function stops there and
## continues when the signal is emitted. A board reset answers "skip" with Rules.aborting
## on, so the play unwinds at once without doing anything (see Game.reset_board).

## Emitted with the picked key, or "" for "skip".
signal chosen(key: String)

## Text for the stack bar: "Fire Bolt: pick a target (enemy creature)."
var prompt: String
## Keys (see Targets.key) of everything that may be picked.
var keys: Array[String] = []
## key -> how to show it in a menu ("Goblin", "Sword").
var labels: Dictionary = {}
## "target" = pick a zone / object / player on the board; "branch" = a Choose node asks
## which input to run (keys "branch:0", "branch:1"; the UI shows a menu); "sort" (phase 2) =
## put new triggered spells in order (the UI's sorting zone; answered with Game.choose_sort).
var kind := "target"
## "sort": the triggered spells to put in order (copies, in the order they fired), and the
## answer: their card_ids top (first onto the spell zone) to bottom, and the skipped ones.
var entries: Array = []
var order: Array = []
var trashed: Array = []


func _init(prompt_text: String, target_keys: Array[String], target_labels: Dictionary) -> void:
	prompt = prompt_text
	keys = target_keys
	labels = target_labels


func allows(key: String) -> bool:
	return key in keys

