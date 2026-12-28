extends Node
## Puts PortPanel in the place of the game's big panel frames, before any scene loads them. DK_PANELS=0 turns it off.
## The middle of a big frame, which has only one colour, is drawn without its picture and without mixing it with what lies behind: a small GPU then also
## skips all that it covers. The upgrades screen at 1280x720 on a Mali-G31: 23.2 -> 16.9 ms, the same picture. Only while the frame is not faded in any way. DK_FLAT=0 turns it off.
const DIR := "res://gui/panels/"
const PANEL := preload("res://port_stubs/PortPanel.gd")
const LABEL := "res://systems/style/materials/sprite_palette_for_label.tres" # the game's material that gives frames their colours
const BIG := 30000.0 # a smaller middle is not worth a drawing step of its own

class Flat:
	var node: Control
	var item := RID() # draws the middle, below all that is in the frame
	var above: Array[CanvasItem] = [] # the frame and all that it is drawn in: each can fade it
	var on := false

var flat := OS.get_environment("DK_FLAT") != "0" # tests switch it at run time
var _flats := {} # frame -> Flat
var _looks := {} # colour in the frame's picture -> material
var _label: ShaderMaterial
var _shader := Shader.new()
var _kept := {} # the game's frame -> ours; holds them in the resource cache
var _themes := {}

func _init() -> void:
	if OS.get_environment("DK_PANELS") == "0": return
	for f in DirAccess.get_files_at(DIR):
		var path := DIR + f.trim_suffix(".remap")
		if not path.ends_with(".tres"): continue
		var old := load(path) as StyleBoxTexture
		if old == null or not _simple(old): continue
		var new := _made(old)
		new.take_over_path(path)
	_theme(ThemeDB.get_project_theme())
	_shader.code = _code()

func _made(old: StyleBoxTexture) -> StyleBox:
	var new := PANEL.new()
	new.setup(old)
	new.colour = _middle_colour(old)
	_kept[old] = new
	return new

## Our frame for any of the game's, or null where it has to stay: scenes and scripts also hold frames of their own.
func _ours(box: StyleBox) -> StyleBox:
	if not box is StyleBoxTexture: return null
	if not _kept.has(box):
		if _simple(box): _made(box)
		else: _kept[box] = null
	return _kept[box]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1001 # after everything that fades something
	_label = load(LABEL)

func _enter_tree() -> void:
	if not _kept.is_empty(): get_node("/root/PortNodes").tell(_on_node_added, ["Control"])

## Scenes and themes that were loaded before us still hold the game's frames.
func _on_node_added(node: Node) -> void:
	if not node is Control: return
	if node.theme: _theme(node.theme)
	if node is PanelContainer or node is Panel:
		_swap(node)
		_swap.call_deferred(node) # after its _ready
		if not node.has_meta("port_flat"):
			node.set_meta("port_flat", true)
			node.draw.connect(_on_drawn.bind(node))

func _on_drawn(node: Control) -> void:
	if node.has_theme_stylebox_override(&"panel") and _ours(node.get_theme_stylebox(&"panel")): _swap.call_deferred(node) # the game has changed it
	var f: Flat = _flats.get(node)
	if f and f.on:
		if _middle(node).get_area() >= BIG: _draw_flat(f)
		else: node.queue_redraw.call_deferred(); _set_flat(f, false)
	elif f == null and _middle(node).get_area() >= BIG:
		f = Flat.new(); f.node = node; _flats[node] = f; node.tree_exited.connect(f.above.clear)

func _middle(node: Control) -> Rect2:
	var box := node.get_theme_stylebox(&"panel")
	return box.middle(Rect2(Vector2.ZERO, node.size)) if box is PANEL and not box.plain and box.colour.a == 1.0 and box.old.modulate_color.a == 1.0 else Rect2()

func _draw_flat(f: Flat) -> void:
	var colour: Color = f.node.get_theme_stylebox(&"panel").colour
	if not _looks.has(colour):
		_looks[colour] = ShaderMaterial.new()
		_looks[colour].shader = _shader
		_looks[colour].set_shader_parameter("at", colour)
	var look: ShaderMaterial = _looks[colour]
	var palette = _label.get_shader_parameter("palette")
	if look.get_shader_parameter("palette") != palette: look.set_shader_parameter("palette", palette)
	RenderingServer.canvas_item_clear(f.item)
	RenderingServer.canvas_item_set_material(f.item, look.get_rid())
	RenderingServer.canvas_item_add_rect(f.item, _middle(f.node), Color.WHITE)

func _set_flat(f: Flat, yes: bool) -> void:
	f.on = yes
	if yes and not f.item.is_valid():
		f.item = RenderingServer.canvas_item_create()
		RenderingServer.canvas_item_set_parent(f.item, f.node.get_canvas_item())
		RenderingServer.canvas_item_set_draw_index(f.item, -1)
	if f.item.is_valid(): RenderingServer.canvas_item_set_visible(f.item, yes)
	if yes: PANEL.hollow[f.node.get_canvas_item()] = true
	else: PANEL.hollow.erase(f.node.get_canvas_item())

func _whole(f: Flat) -> bool: # nothing makes the frame see-through, and it has the usual colours
	if f.node.material != _label or f.node.self_modulate.a != 1.0: return false
	if f.above.is_empty():
		var at: Node = f.node
		while at is CanvasItem:
			f.above.append(at)
			if at.top_level: break
			at = at.get_parent()
	for c in f.above: if c.modulate.a != 1.0: return false
	return true

func _process(_delta: float) -> void:
	for node in _flats.keys():
		var f: Flat = _flats[node]
		if not is_instance_valid(node):
			if f.item.is_valid(): RenderingServer.free_rid(f.item)
			_flats.erase(node)
		elif not node.is_inside_tree(): f.above.clear() # it may come back somewhere else
		elif node.is_visible_in_tree():
			var yes: bool = flat and _whole(f) and (f.on or _middle(node).get_area() >= BIG)
			if yes != f.on:
				_set_flat(f, yes)
				node.queue_redraw()
	for colour in _looks: # the game changes its colours with the world
		var palette = _label.get_shader_parameter("palette")
		if _looks[colour].get_shader_parameter("palette") != palette: _looks[colour].set_shader_parameter("palette", palette)

func _middle_colour(s: StyleBoxTexture) -> Color: # see-through: the middle is not drawn at all
	if not s.draw_center: return Color(0, 0, 0, 0)
	var image := s.texture.get_image()
	if image.is_compressed(): image.decompress()
	return image.get_pixelv((s.region_rect.position if s.region_rect.has_area() else Vector2.ZERO) + Vector2(s.texture_margin_left, s.texture_margin_top))

func _swap(node) -> void:
	if not is_instance_valid(node) or not node.has_theme_stylebox_override(&"panel"): return
	var ours = _ours(node.get_theme_stylebox(&"panel"))
	if ours: node.add_theme_stylebox_override(&"panel", ours)

func _theme(theme: Theme) -> void: # every theme once
	if theme == null or _themes.has(theme): return
	_themes[theme] = true
	for type in theme.get_stylebox_type_list():
		for n in theme.get_stylebox_list(type):
			var ours = _kept.get(theme.get_stylebox(n, type))
			if ours: theme.set_stylebox(n, type, ours)

func _simple(s: StyleBoxTexture) -> bool:
	if s.texture == null or s.axis_stretch_horizontal != 0 or s.axis_stretch_vertical != 0: return false
	var image := s.texture.get_image()
	if image == null: return false
	if image.is_compressed(): image.decompress()
	var r := s.region_rect if s.region_rect.has_area() else Rect2(Vector2.ZERO, image.get_size())
	r = r.grow_individual(-s.texture_margin_left, -s.texture_margin_top, -s.texture_margin_right, -s.texture_margin_bottom)
	if r.size.x < 1 or r.size.y < 1: return false
	if not s.draw_center: return true
	var colour := image.get_pixelv(r.position)
	for y in range(int(r.position.y), int(r.end.y)):
		for x in range(int(r.position.x), int(r.end.x)):
			var c := image.get_pixel(x, y)
			if c != colour and c.a + colour.a > 0.0: return false
	return true

## For PortEffects: prepared before a game.
func port_shaders() -> Array: return [_code()]

static func _code() -> String: return FileAccess.get_file_as_string("res://port_stubs/flat.txt") # made by tools/hy320.py
