extends Node
## The screen for a new game has its panels in the world, so the game draws that whole world at the full size of the window, for the text.
## Here the panels and the player get a canvas of their own, drawn at full size straight onto the last picture (PortCombine does the same with the
## HUD), and the cave behind them is drawn at half size, as in a run. Mouse and buttons are not touched: only the renderer's parents change.
## The player goes back into the world near the dome, whose glass is in front of him. DK_LOADOUT=0 turns it off.
const DEEP := 90.0 # below the dome's cellar, above the first panel
var on := true # tests switch it at run time
var _canvas := RID() # exists while the screen is drawn our way
var _hud: TextureRect
var _view: SubViewport
var _full := Vector2i.ZERO # the size the game gave its world
var _moved := {} # node -> true
var _combine: Node

func _ready() -> void:
	if OS.get_environment("DK_LOADOUT") == "0": return set_process(false)
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1001 # after PortCombine
	_combine = get_node("/root/PortCombine")

func _process(_delta: float) -> void:
	var stage = StageManager.currentStage if StageManager.isInLoadout() else null
	var hud: TextureRect = null
	if on and is_instance_valid(stage) and stage.is_inside_tree():
		for h in _combine._direct: if is_instance_valid(h) and stage.is_ancestor_of(h): hud = h
	if hud:
		var effect = hud.get_node_or_null("../SubViewportContainer/SubViewport/WorldCanvas/MainControl/TeleportScreenSpaceEffect")
		if effect and effect.is_visible_in_tree(): hud = null # it bends all of the world's picture, also the panels
	if _hud != hud or (_canvas.is_valid() and not is_instance_valid(_view)): _stop()
	if hud == null: return
	if not _canvas.is_valid(): _start(hud)
	if _view.size != _full / 2: # the game sets it again with every change of the window or the options
		_full = _view.size
		_view.size = _full / 2
	for c in _view.get_children():
		if c.name == &"UI" or c.name == &"MoveReminder" or c is Keeper: _keep(c, not c is Keeper or c.global_position.y > DEEP)
	# The last picture already has the window's own enlargement, so only the way from the world's units to those of the rectangle that shows it.
	var fit := Transform2D().scaled(_hud.size / Vector2(_view.size_2d_override))
	RenderingServer.viewport_set_canvas_transform(get_tree().root.get_viewport_rid(), _canvas, _hud.get_global_transform() * fit * _view.canvas_transform)

func _start(hud: TextureRect) -> void:
	_hud = hud
	_view = hud.get_node("../SubViewportContainer/SubViewport")
	_full = Vector2i.ZERO
	_canvas = RenderingServer.canvas_create()
	var root := get_tree().root.get_viewport_rid(); var above := hud.get_canvas_layer_node()
	RenderingServer.viewport_attach_canvas(root, _canvas)
	RenderingServer.viewport_set_canvas_stacking(root, _canvas, above.layer if above else 0, 900) # over the world, under the HUD
	RenderingServer.canvas_set_modulate(_canvas, _combine.GRADE_MARK)

func _keep(node: CanvasItem, ours: bool) -> void:
	if ours == _moved.has(node): return
	RenderingServer.canvas_item_set_parent(node.get_canvas_item(), _canvas if ours else node.get_canvas())
	if ours:
		_moved[node] = true
		for item in [node] + node.find_children("*", "CanvasItem", true, false): _combine._keep_filter(item, _view)
	else: _moved.erase(node)

func _stop() -> void:
	if not _canvas.is_valid(): return
	for node in _moved: if is_instance_valid(node) and node.is_inside_tree(): RenderingServer.canvas_item_set_parent(node.get_canvas_item(), node.get_canvas())
	_moved.clear()
	RenderingServer.viewport_remove_canvas(get_tree().root.get_viewport_rid(), _canvas)
	RenderingServer.free_rid(_canvas)
	_canvas = RID()
	if is_instance_valid(_view) and _full != Vector2i.ZERO: _view.size = _full
	_hud = null; _view = null
