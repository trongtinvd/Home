class_name EventPlayer
extends Node
## Plays Game's events on screen one after another, at the speed of Game.speed, and
## queues the player's actions while something is still playing.
##
##   Game.event ──► _events ──► (one by one; "wait" starts the timer) ──► event_played ──► main.gd draws
##   main.gd: do(action) ──► _actions ──► run when nothing is playing ──► Game.run_action
##
## Because the rules never wait for animations, the screen can lag behind the game state.
## Actions are therefore never sent to Game while events are still waiting to be shown:
## they wait in _actions (main.gd shows them as "pending") and run in order afterwards.
## (JS: no equivalent; the web version slept inside the rules and ignored clicks while busy.)

## One event to show now (any type except "wait", which this node handles itself).
signal event_played(ev: Dictionary)
## The list of queued actions changed (main.gd redraws the pending cards).
signal pending_changed

var _events: Array[Dictionary] = []
var _actions: Array[Dictionary] = []
var _timer := Timer.new()
var _pumping := false


func _ready() -> void:
	_timer.one_shot = true
	_timer.timeout.connect(_pump)
	add_child(_timer)
	Game.event.connect(_on_game_event)


## Do a player action now, or after the animations if something is still playing.
## (2026-12-03) pending_changed only when the action really has to wait: an action that runs
## at once would otherwise make main.gd draw its preview, then a redraw that removes it again,
## then the real state (three redraws per click, the stutter when Draw is clicked fast).
func do(action: Dictionary) -> void:
	_actions.append(action)
	_pump()
	if _actions.has(action):
		pending_changed.emit()


## The actions still waiting to run, oldest first.
func pending_actions() -> Array[Dictionary]:
	return _actions


## True while events are being shown or a play waits for a target pick.
func is_busy() -> bool:
	return not _timer.is_stopped() or not _events.is_empty() or Game.busy


## Drop everything not shown yet and every queued action (Reset board).
func cancel_all() -> void:
	_events.clear()
	_actions.clear()
	_timer.stop()
	pending_changed.emit()


func _on_game_event(ev: Dictionary) -> void:
	_events.append(ev)
	_pump()


## Show events until a "wait" starts the timer; when nothing is left, run the next action.
## Running an action makes Game emit more events: they arrive in _on_game_event while we
## are still inside this loop. _pumping stops that call from starting a second loop; the
## events are just appended and this loop picks them up.
func _pump() -> void:
	if _pumping:
		return
	_pumping = true
	var ran := false
	while _timer.is_stopped():
		if not _events.is_empty():
			var ev: Dictionary = _events.pop_front()
			if ev.type == "wait":
				var seconds: float = ev.time * Game.speed / 1000.0
				if seconds > 0:
					_timer.start(seconds)  # the loop stops; timeout calls _pump again
			else:
				event_played.emit(ev)
		elif not _actions.is_empty() and not Game.busy:
			var action: Dictionary = _actions.pop_front()
			Game.run_action(action)
			ran = true  # its events are shown first (next turns of this loop), then pending_changed
		else:
			break
	_pumping = false
	if ran:
		pending_changed.emit()
