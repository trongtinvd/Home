class_name BoardPieces
extends RefCounted
## Makes board pieces: the theme's model if it loads, otherwise a generated placeholder;
## plus the small helpers every 3D piece uses (texts, bars, click boxes, overlays).
## Static only.
##
## Every piece comes back wrapped in a Node3D whose origin is the piece's bottom centre,
## with meta "placeholder" = true/false, so callers never care which one they got.
##
## Why a model can fail: the path is empty (no model yet), the file is missing, the import
## failed (load() returns null), or the file isn't a scene / doesn't have a 3D root.
## Each case falls back to the placeholder; the non-empty cases print a warning once.

## Group of every node the mouse can hit (see pickable() and Board3D.pick()).
const PICK_GROUP := &"board_pick"

static var _warned := {}


## piece: the BoardTheme property name ("zone_tile"...). size: the placeholder's size
## (x = width, y = height, z = depth, in layout units). color: the placeholder's color.
## shape: &"box" or &"capsule" (standing figures).
static func make(theme: BoardTheme, piece: StringName, size: Vector3, color: Color,
		shape := &"box") -> Node3D:
	var root := Node3D.new()
	root.name = String(piece).to_pascal_case()
	var model := _load_model(theme, piece)
	if model:
		root.add_child(model)
		root.set_meta(&"placeholder", false)
	else:
		root.add_child(placeholder(size, color, shape))
		root.set_meta(&"placeholder", true)
	return root


## A box (or capsule) of `size` standing on y = 0, centred on x / z.
static func placeholder(size: Vector3, color: Color, shape := &"box") -> MeshInstance3D:
	var mesh: PrimitiveMesh
	if shape == &"capsule":
		var capsule := CapsuleMesh.new()
		capsule.radius = minf(size.x, size.z) / 2
		capsule.height = size.y
		mesh = capsule
	else:
		var box := BoxMesh.new()
		box.size = size
		mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.name = "Placeholder"
	mi.mesh = mesh
	mi.position.y = size.y / 2
	return mi


## A flat colored box (HP bars, badges). Its origin is its bottom centre like the pieces.
static func slab(size: Vector3, color: Color) -> MeshInstance3D:
	var mi := placeholder(size, color)
	mi.name = "Slab"
	var mat: StandardMaterial3D = mi.mesh.material
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mi


## A text on the board. `height` = height of one line in layout units; the text is laid
## out like on a page lying on the table (flat, readable from above). Callers turn it
## (Board3D tilts these toward the side camera, figures use billboard).
## Label3D draws its text with a font size in pixels and a pixel_size in units per pixel,
## so font_size * pixel_size = the text height in the 3D world.
static func text(theme: BoardTheme, value: String, height: float, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = value
	label.font_size = 64
	label.pixel_size = height / 64.0
	label.outline_size = 14
	label.modulate = color
	label.outline_modulate = theme.outline_color if theme else Color.BLACK
	if theme and theme.label_font:
		label.font = theme.label_font
	label.rotation_degrees.x = -90  # lie flat, top of the text toward the opponent (screen up)
	label.double_sided = true
	label.shaded = false
	# Draw texts after the meshes at the same depth, so a text lying on a surface wins.
	label.render_priority = 1
	label.outline_render_priority = 0
	return label


## Cut a text so it fits `width` units at `height` (Label3D can't add "…" by itself).
static func fit(value: String, width: float, height: float) -> String:
	var chars := maxi(3, int(width / (height * 0.55)))
	return value if value.length() <= chars else value.left(chars - 1) + "…"


## Make `node` clickable: Board3D.pick() tests the mouse ray against `box` (in the node's
## own coordinates) and returns `info` for the nearest hit. Hidden nodes are skipped.
## A box is all a click needs; real models can stay as detailed as they like.
static func pickable(node: Node3D, box: AABB, info: Dictionary) -> void:
	node.set_meta(&"pick_box", box)
	node.set_meta(&"pick", info)
	node.add_to_group(PICK_GROUP)


static func _load_model(theme: BoardTheme, piece: StringName) -> Node3D:
	if theme == null:
		return null
	var path: Variant = theme.get(piece)
	if not path is String or path == "":
		return null  # no model yet: placeholder, no warning
	if not ResourceLoader.exists(path):
		_warn(path, "file not found")
		return null
	var res := load(path)
	if not res is PackedScene:
		_warn(path, "not a scene (import failed?)")
		return null
	var inst: Node = (res as PackedScene).instantiate()
	if inst == null:
		_warn(path, "could not be instantiated")
		return null
	if not inst is Node3D:
		inst.free()
		_warn(path, "root is not a 3D node")
		return null
	return inst


static func _warn(path: String, why: String) -> void:
	if _warned.has(path):
		return
	_warned[path] = true
	push_warning("Board model %s: %s. Using a placeholder." % [path, why])


## Every mesh under `node` (models can have many). Texts (Label3D) are not meshes here:
## an overlay on a text would paint over the letters.
static func meshes(node: Node) -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	if node is GeometryInstance3D and not node is Label3D:
		out.append(node)
	for child in node.get_children():
		out.append_array(meshes(child))
	return out


## Put `mat` over every mesh of a piece (null removes it). Works the same for placeholders
## and imported models, so highlights don't depend on how a theme built its materials.
static func set_overlay(node: Node, mat: Material) -> void:
	for m in meshes(node):
		m.material_overlay = mat


## An unshaded see-through material for overlays (highlights, marks, flashes).
static func overlay(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	return m
