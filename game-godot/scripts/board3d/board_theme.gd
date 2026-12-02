class_name BoardTheme
extends Resource
## A board theme: which 3D model to use for each board piece (art/board_themes/<theme>/),
## and the colors / text sizes of everything drawn on the board.
## Swap the theme = point Board3D at another .tres; no code changes.
##
## Models are FILE PATHS, not PackedScene references, on purpose: a missing or broken
## .glb then can't stop the theme itself from loading. BoardPieces.make() tries the path
## and builds a generated placeholder (box or capsule) when the path is empty, missing,
## or fails.
##
## Every model follows the size contract of the layout spec (origin at the bottom centre,
## 1 unit = 1 Blender unit, modelled at the origin; Board3D places it).

@export_group("Models (.glb / .gltf / .tscn, empty = placeholder)")
@export_file("*.glb", "*.gltf", "*.tscn", "*.scn") var table := ""
@export_file("*.glb", "*.gltf", "*.tscn", "*.scn") var board_base := ""
@export_file("*.glb", "*.gltf", "*.tscn", "*.scn") var zone_tile := ""
@export_file("*.glb", "*.gltf", "*.tscn", "*.scn") var pile := ""
## One card of a pile's stack (1.8 x 2.52); stretched in height to show the pile size.
@export_file("*.glb", "*.gltf", "*.tscn", "*.scn") var card := ""
@export_file("*.glb", "*.gltf", "*.tscn", "*.scn") var hand_tray := ""
@export_file("*.glb", "*.gltf", "*.tscn", "*.scn") var player_plate := ""
@export_file("*.glb", "*.gltf", "*.tscn", "*.scn") var action_strip := ""
## One button of the action strip (2.4 x 0.8).
@export_file("*.glb", "*.gltf", "*.tscn", "*.scn") var action_button := ""
## The flat token a unit lies on in the top-down view (stretched to fit the zone).
@export_file("*.glb", "*.gltf", "*.tscn", "*.scn") var unit_token := ""
## The same for objects that are not units (a mech hull, a sword...).
@export_file("*.glb", "*.gltf", "*.tscn", "*.scn") var object_token := ""
## The standing model of a summon in the side view, until summons bring their own model
## (planned: a 3D-model input on the Summon node). Real size: 1 unit = 4/2.6 m.
@export_file("*.glb", "*.gltf", "*.tscn", "*.scn") var summon_figure := ""
## The side-view model of an object that is not a unit.
@export_file("*.glb", "*.gltf", "*.tscn", "*.scn") var object_figure := ""

@export_group("Placeholder colors")
@export var table_color := Color(0.078, 0.086, 0.106)
@export var board_color := Color(0.16, 0.17, 0.21)
@export var tile_opp_color := Color(0.761, 0.235, 0.243)
@export var tile_mine_color := Color(0.227, 0.251, 0.549)
@export var pile_color := Color(0.25, 0.27, 0.33)
@export var card_color := Color(0.33, 0.27, 0.48)
@export var tray_color := Color(0.19, 0.21, 0.27)
@export var plate_color := Color(0.23, 0.22, 0.32)
@export var strip_color := Color(0.12, 0.13, 0.16)
@export var button_color := Color(0.32, 0.36, 0.62)
@export var unit_mine_color := Color(0.13, 0.15, 0.3)
@export var unit_opp_color := Color(0.36, 0.11, 0.13)
@export var object_color := Color(0.22, 0.22, 0.24)
@export var figure_mine_color := Color(0.42, 0.55, 0.95)
@export var figure_opp_color := Color(0.92, 0.42, 0.4)
@export var hp_back_color := Color(0.05, 0.05, 0.07)
@export var hp_mine_color := Color(0.35, 0.8, 0.45)
@export var hp_opp_color := Color(0.9, 0.35, 0.35)

@export_group("Text on the board")
## Font of all board texts. Empty = Godot's default font.
@export var label_font: Font
@export var text_color := Color(0.93, 0.94, 0.98)
@export var dim_text_color := Color(0.62, 0.65, 0.74)
@export var power_color := Color(1.0, 0.78, 0.45)
@export var hp_text_color := Color(0.55, 0.92, 0.6)
@export var shield_color := Color(0.55, 0.8, 1.0)
@export var outline_color := Color(0.03, 0.03, 0.05)
## Text heights in layout units (1 unit = 50 px at 1600x900 in the top-down view).
@export var name_size := 0.3
@export var stat_size := 0.3
@export var small_size := 0.22
@export var button_size := 0.3
@export var count_size := 0.5

@export_group("Highlights")
## Overlay tint on a tile that can be picked as a target.
@export var target_color := Color(1, 0.85, 0.4, 0.45)
## Overlay on tiles that can't be picked while a target is being chosen.
@export var dim_color := Color(0, 0, 0, 0.55)
## Overlay used by flash() (fades out).
@export var flash_color := Color(1, 0.95, 0.6, 0.8)
## Overlay on the piece under the mouse (buttons, piles, plates, units).
@export var hover_color := Color(1, 1, 1, 0.14)
## Overlay on my deck pile while a hand card is dragged over it.
@export var drop_color := Color(0.5, 1, 0.6, 0.35)
## How far a hovered button / pile / plate / token lifts (layout units).
@export var hover_lift := 0.05
