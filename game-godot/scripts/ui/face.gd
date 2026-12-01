class_name PlayerFace
extends PanelContainer
## A player's HP bar (the "Opponent" and "You" panels in Main.tscn). Both panels use this
## same script; the exported "who" property (set in the Inspector) says which player it shows.
##   (JS: faceEl(who))

## Emitted on left click. Phase 8 (manual targeting) uses it.  (JS: f.onclick = choose({face: who}))
signal pressed(who: String)

## Which player: "me" or "opp". @export shows it in the Inspector, so each panel can set its own.
@export_enum("me", "opp") var who: String = "me"

## Bar colors.  (CSS: .face .bar i = green, .face.opp .bar i = red)
const FILL_ME := Color("#3fb950")
const FILL_OPP := Color("#e5534b")
const BAR_BG := Color("#0c0d10")

# @onready: look the child nodes up when _ready runs (they don't exist before that).
@onready var _bar: ProgressBar = $Margin/VBox/Row/HpBar
@onready var _hp: Label = $Margin/VBox/Row/Hp


func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE  # let clicks on the bar reach the panel
	_bar.add_theme_stylebox_override("background", _flat(BAR_BG))
	_bar.add_theme_stylebox_override("fill", _flat(FILL_ME if who == "me" else FILL_OPP))


## Show HP, max HP and shield.  ProgressBar clamps the value to 0..max by itself.
func show_hp(hp, max_hp, shield) -> void:
	_bar.max_value = maxf(max_hp, 1)
	_bar.value = hp
	_hp.text = "♥ %s/%s" % [Glyphs.num_text(hp), Glyphs.num_text(max_hp)]
	if shield:
		_hp.text += "  🛡 " + Glyphs.num_text(shield)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit(who)
		accept_event()


## A rounded flat StyleBox in one color (made in code here; a Theme replaces this in phase 11).
static func _flat(color: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(6)
	return s
