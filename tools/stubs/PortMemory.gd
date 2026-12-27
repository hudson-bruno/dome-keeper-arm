extends Node
## Keeps the memory of the mine's maps down.
## 1. The loadout keeps every map it generated, each with large render targets. Free the ones that are off screen;
##    the loadout generates a map again when it needs it. Single player only: hosts send all maps to clients.
## 2. Lights, cracks, cave edges and the carried-resource glow are soft masks: draw them at half width and height.
const MASKS := ["ViewportLights", "ViewportCrackImpact", "ViewportBackgroundAlpha"]
const SHRINK := 2
var _off := {}
var _busy := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_node_added)

func _on_node_added(node: Node) -> void:
	if not node is SubViewport or node.has_meta("port_small"): return
	var glow: bool = node.name == &"SubViewport" and node.get_parent().name == &"BundleResourceTracker"
	if not glow and not String(node.name) in MASKS: return
	node.set_meta("port_small", Vector2i.ZERO)
	node.size_changed.connect(_shrink.bind(node, glow))

## The game has just set the size. Lights and glow set size_2d_override (renamed by the converter), the others size.
## A run continued from its save sets the size twice, so this must work every time and not only the first.
func _shrink(view: SubViewport, glow: bool) -> void:
	if _busy: return # sent by the lines below
	var by_override: bool = glow or view.name == &"ViewportLights"
	var before: Vector2i = view.get_meta("port_small")
	var full: Vector2i = view.size_2d_override if by_override else view.size
	if full.x < 600 or full.y < 256 or view.size == before and (not by_override or full / SHRINK == before): return # not the map's size yet, or done
	_busy = true
	view.set_meta("port_small", full / SHRINK)
	view.size_2d_override = full
	view.size_2d_override_stretch = true
	view.size = full / SHRINK
	_busy = false
	if view.name == &"ViewportBackgroundAlpha": # the game centres these images with half of the width it reads back
		var shift := full.x / 2 - view.size.x / 2
		view.get_node("AlphaImages").position.x += shift - view.get_meta("port_shift", 0)
		view.set_meta("port_shift", shift)
	if before != Vector2i.ZERO: return
	var parent: Node = view.get_parent()
	if glow: _enlarge(parent.get("effect_sprite"))
	elif view.name == &"ViewportLights": _enlarge(parent.get_node("LightSprite"))

func _enlarge(sprite) -> void:
	if sprite is Sprite2D: sprite.scale *= SHRINK
	else: push_warning("PortMemory: no sprite to enlarge")

func _process(_delta: float) -> void:
	var stage = StageManager.currentStage
	if not is_instance_valid(stage) or not stage.is_inside_tree() or not "pregeneratedMaps" in stage or stage.isMultiplayerMode():
		_off.clear()
		return
	var maps: Dictionary = stage.pregeneratedMaps
	var off := {}
	for key in maps.keys():
		var map = maps[key]
		if not is_instance_valid(map) or map.is_inside_tree() or map == stage.MAP or map == Level.map: continue
		if _off.has(map.get_instance_id()): # off screen for two frames in a row
			maps.erase(key)
			map.queue_free()
		else: off[map.get_instance_id()] = true
	_off = off
