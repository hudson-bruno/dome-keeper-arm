extends Node
## Puts PortPanel in the place of the game's big panel frames, before any scene loads them. DK_PANELS=0 turns it off.
const DIR := "res://gui/panels/"
const PANEL := preload("res://port_stubs/PortPanel.gd")
var _kept := {} # the game's frame -> ours; holds them in the resource cache
var _themes := {}

func _init() -> void:
	if OS.get_environment("DK_PANELS") == "0": return
	for f in DirAccess.get_files_at(DIR):
		var path := DIR + f.trim_suffix(".remap")
		if not path.ends_with(".tres"): continue
		var old := load(path) as StyleBoxTexture
		if old == null or not _simple(old): continue
		var new := PANEL.new()
		new.setup(old)
		new.take_over_path(path)
		_kept[old] = new
	_theme(ThemeDB.get_project_theme())

func _enter_tree() -> void:
	if not _kept.is_empty(): get_tree().node_added.connect(_on_node_added)

## Scenes and themes that were loaded before us still hold the game's frames.
func _on_node_added(node: Node) -> void:
	if not node is Control: return
	if node.theme: _theme(node.theme)
	if node is PanelContainer or node is Panel:
		_swap(node)
		_swap.call_deferred(node) # after its _ready

func _swap(node) -> void:
	if not is_instance_valid(node) or not node.has_theme_stylebox_override(&"panel"): return
	var ours = _kept.get(node.get_theme_stylebox(&"panel"))
	if ours: node.add_theme_stylebox_override(&"panel", ours)

func _theme(theme: Theme) -> void: # every theme once
	if theme == null or _themes.has(theme): return
	_themes[theme] = true
	for type in theme.get_stylebox_type_list():
		for n in theme.get_stylebox_list(type):
			var ours = _kept.get(theme.get_stylebox(n, type))
			if ours: theme.set_stylebox(n, type, ours)

func _simple(s: StyleBoxTexture) -> bool:
	if s.texture == null or not s.draw_center or s.axis_stretch_horizontal != 0 or s.axis_stretch_vertical != 0: return false
	var image := s.texture.get_image()
	if image == null: return false
	if image.is_compressed(): image.decompress()
	var r := s.region_rect if s.region_rect.has_area() else Rect2(Vector2.ZERO, image.get_size())
	r = r.grow_individual(-s.texture_margin_left, -s.texture_margin_top, -s.texture_margin_right, -s.texture_margin_bottom)
	if r.size.x < 1 or r.size.y < 1: return false
	var colour := image.get_pixelv(r.position)
	for y in range(int(r.position.y), int(r.end.y)):
		for x in range(int(r.position.x), int(r.end.x)):
			if image.get_pixel(x, y) != colour: return false
	return true
