extends Control
## The main screen (Main.tscn). Connects the Game autoload's signals to the UI.
## Later phases add the hand, designer... here or in their own scenes.
##
## Looks (colors, font sizes) come from themes/main_theme.tres, texts from
## locale/strings.csv. This script only decides WHAT is shown.

## The zone scene, loaded once when this script loads. instantiate() makes a copy of it.
const ZoneScene := preload("res://scenes/board/zone_view.tscn")

## _zone_views[row][col] = the ZoneView node for that zone.
var _zone_views: Array = []


func _ready() -> void:
	_build_board()

	# Signals: "when Game emits X, call this function". The logic never touches UI nodes.
	Game.logged.connect(_on_game_logged)
	Game.changed.connect(_refresh)
	# Buttons are signals too: Button.pressed fires on click.
	%DeckPile.pressed.connect(Game.draw_top)
	%ResetButton.pressed.connect(_on_reset_pressed)
	%OpponentFace.pressed.connect(_on_face_pressed)
	%MyFace.pressed.connect(_on_face_pressed)

	_refresh()
	Game.game_log("LOG_READY", "sys", {"n": Game.deck.size()})


## Build the board ONCE: per row, a row label + 5 zones (the GridContainer has 6 columns,
## so it wraps to the next row by itself). _refresh() only updates what the zones show.
func _build_board() -> void:
	for r in Game.ROWS:
		var label := Label.new()
		label.text = Game.NAMES[r]  # a translation key: Labels translate their text by themselves
		label.theme_type_variation = &"RowLabel"
		label.custom_minimum_size = Vector2(90, 0)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.size_flags_vertical = Control.SIZE_FILL
		%Board.add_child(label)

		var row_views := []
		for c in Game.COLS:
			var view: ZoneView = ZoneScene.instantiate()
			view.row = r  # set before add_child: the view's _ready() uses row for its look
			view.col = c
			view.pressed.connect(_on_zone_pressed)
			%Board.add_child(view)  # _ready() of the view runs here
			row_views.append(view)
		_zone_views.append(row_views)


## Log colors by kind (good / hit / dim / sys) are colors of the custom theme type "Log".
func _on_game_logged(message: String, kind: String) -> void:
	var line := message.replace("[", "[lb]")  # escape BBCode so card names can't break formatting
	if kind != "" and %Log.has_theme_color(kind, &"Log"):
		var color: Color = %Log.get_theme_color(kind, &"Log")
		line = "[color=#%s]%s[/color]" % [color.to_html(false), line]
	%Log.append_text(line + "\n")


## Redraw from Game's state.  (JS: render())
func _refresh() -> void:
	for r in Game.ROWS:
		for c in Game.COLS:
			_zone_views[r][c].show_zone(Game.board.zone(r, c))
	for face: PlayerFace in [%OpponentFace, %MyFace]:
		face.show_hp(Game.hp[face.who], Game.max_hp[face.who], Game.sh[face.who])
	%DeckPile.text = tr("DECK_PILE").format({"n": Game.deck.size()})


## Reset board button.  (JS: $('#resetBtn').onclick in dragdrop.js)
## Phase 8 adds: cancel targeting first, like the web's choose(null).
func _on_reset_pressed() -> void:
	Game.reset_board()  # emits changed -> _refresh()
	Game.game_log("LOG_BOARD_RESET", "sys")
	%StackName.text = "STACK_IDLE"
	%StackMessage.text = "STACK_BOARD_RESET"


## Clicks on the board and the player bars. They only matter while a card asks for a
## target, which comes in phase 8 (manual targeting). Until then they do nothing.
func _on_zone_pressed(_row: int, _col: int) -> void:
	pass


func _on_face_pressed(_who: String) -> void:
	pass
