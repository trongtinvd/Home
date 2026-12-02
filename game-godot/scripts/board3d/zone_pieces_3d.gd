class_name ZonePieces3D
extends Node3D
## The objects standing on one zone tile (replaces the old 2D ZoneView). Board3D makes 20
## of these, one on top of each tile. show_zone() keeps one ObjectPiece3D per object:
## new objects get a piece, objects still here keep theirs (updated), objects that left
## lose theirs. Objects are matched by object_id, like the old ZoneView did.
##
## The tile is shared between the objects: in the top-down view each token gets a slice
## of the tile (top to bottom, in the zone's order); in the side view the figures stand
## side by side.

## Room for the tokens inside a 2.6 tile.
const AREA := Vector2(2.36, 2.36)
const GAP := 0.08

var row := 0
var col := 0

var _theme: BoardTheme
var _mats: Dictionary
var _side_view := false
var _data := {}


func _init(theme: BoardTheme, mats: Dictionary, r: int, c: int) -> void:
	_theme = theme
	_mats = mats
	row = r
	col = c
	name = "Objects_r%d_c%d" % [r, c]


## Show a zone snapshot {row, col, objects: [object snapshots]}.
func show_zone(d: Dictionary) -> void:
	_data = d
	var old := {}  # object_id -> piece
	for p: ObjectPiece3D in pieces():
		old[p.data.object_id] = p
	var keep: Array[ObjectPiece3D] = []
	for o: Dictionary in d.objects:
		var piece: ObjectPiece3D = old.get(o.object_id)
		if piece and piece.data.kind == o.kind:
			old.erase(o.object_id)
			piece.show_object(o)
		else:
			piece = ObjectPiece3D.new(_theme, o, _mats)
			piece.row = row
			piece.col = col
			add_child(piece)
			piece.set_side_view(_side_view)
		keep.append(piece)
	for p: ObjectPiece3D in old.values():  # objects that left the zone
		remove_child(p)
		p.queue_free()
	for i in keep.size():
		move_child(keep[i], i)  # same order as the zone's objects
	_arrange()


func _arrange() -> void:
	var list := pieces()
	var n := list.size()
	if n == 0:
		return
	var depth := (AREA.y - GAP * (n - 1)) / n
	for i in n:
		var p := list[i]
		p.position = Vector3(0, 0, -AREA.y / 2 + depth / 2 + i * (depth + GAP))
		p.fit(Vector2(AREA.x, depth))
		# Side view: figures in a row across the tile (x), all on the tile's centre line.
		var x := 0.0 if n == 1 else lerpf(-0.75, 0.75, float(i) / (n - 1))
		p.set_figure_offset(x)
		p.get_node("Figure").position.z = -p.position.z
		p.get_node("FigureText").position.z = -p.position.z


## The pieces on this zone, in the zone's order (attachments are written on their host).
func pieces() -> Array[ObjectPiece3D]:
	var out: Array[ObjectPiece3D] = []
	for child in get_children():
		if child is ObjectPiece3D and not child.is_queued_for_deletion():
			out.append(child)
	return out


func set_side_view(on: bool) -> void:
	_side_view = on
	for p in pieces():
		p.set_side_view(on)


## Hover text of the tile: the row name, then one line per object (as before).
func tooltip() -> String:
	var row_name := tr(Game.NAMES[row])
	var list := pieces()
	if list.is_empty():
		return tr("ZONE_EMPTY_TOOLTIP").format({"row": row_name})
	var lines := [row_name]
	for p in list:
		lines.append(p.tooltip())
	return "\n".join(lines)
