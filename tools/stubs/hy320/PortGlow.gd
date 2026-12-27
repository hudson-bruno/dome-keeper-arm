extends Node
## The lights of the mine also lie over the finished picture of it as a faint glow (LightSprite), a layer over the whole screen that is empty but for
## some small parts. Here only the part with lights is drawn, and the picture rests while no light is in it. DK_GLOW=0 draws all of it.
var crop := OS.get_environment("DK_GLOW") != "0": # tests switch it at run time
	set(value):
		crop = value
		for l in _lights: if is_instance_valid(l) and is_instance_valid(l.sprite): l.sprite.queue_redraw()
var _lights: Array[Node] = []
var _glows := {} # lights of a map -> the part of their picture that is drawn, in its pixels
var _dark := {} # lights of a map -> frames without any light
var _reach := {} # a light's shape on the picture -> [its points, how far they reach]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000 # after the camera, and after PortLights.gd, which comes before it in the tree
	get_node("/root/PortNodes").tell(_on_node_added, [], [&"ViewportLights"])

func _on_node_added(node: Node) -> void:
	if node.name == &"ViewportLights" and node.has_method("_process_light") and not node in _lights: _lights.append(node)

func _process(_delta: float) -> void:
	for i in range(_lights.size() - 1, -1, -1):
		var l = _lights[i]
		if not is_instance_valid(l):
			_lights.remove_at(i)
			for all in [_glows, _dark, _reach]: for n in all.keys(): if not is_instance_valid(n): all.erase(n)
		elif crop and l.is_inside_tree() and is_instance_valid(l.sprite):
			_crop(l)
			_rest(l)

func _crop(l: SubViewport) -> void:
	var part := Rect2()
	for name in l.lights:
		var effect = l.lights[name]
		if not is_instance_valid(effect) or not effect.visible: continue
		var r := Rect2(effect.position, Vector2.ZERO).grow(_reach_of(effect) * maxf(effect.scale.x, effect.scale.y) * 1.1 + 8.0)
		part = part.merge(r) if part.has_area() else r
	for node in l.get_children():
		if node is LightEffect or not node is CanvasItem or not node.visible: continue
		var r := Rect2(Vector2.ZERO, l.size_2d_override if l.size_2d_override.x > 0 else l.size)
		if node is Sprite2D and node.get_child_count() == 0: r = (node.get_global_transform() * node.get_rect()).grow(node.get_rect().size.length() * node.global_scale.length() * 0.1 + 8.0)
		part = part.merge(r) if part.has_area() else r
	var small := Vector2(l.size) / Vector2(l.size_2d_override) if l.size_2d_override.x > 0 else Vector2.ONE
	part = Rect2(part.position * small, part.size * small)
	var from := (part.position / 16.0).floor() * 16.0
	part = Rect2(from, ((part.end / 16.0).ceil() * 16.0) - from).intersection(Rect2(Vector2.ZERO, l.size)) if part.has_area() else Rect2()
	if not _glows.has(l): l.sprite.draw.connect(_draw_glow.bind(l))
	elif _glows[l] == part: return
	_glows[l] = part
	l.sprite.queue_redraw()

## Nobody in the mine, no light in it: the picture stays empty and is not drawn again until one comes.
func _rest(l: SubViewport) -> void:
	_dark[l] = 0 if _glows[l].has_area() else _dark.get(l, 0) + 1
	var rest: bool = _dark[l] > 3 # empty in the picture itself by then
	if rest and l.render_target_update_mode == SubViewport.UPDATE_ALWAYS: l.render_target_update_mode = SubViewport.UPDATE_DISABLED
	elif _dark[l] == 0 and l.render_target_update_mode == SubViewport.UPDATE_DISABLED: l.render_target_update_mode = SubViewport.UPDATE_ALWAYS

func _reach_of(effect: Node) -> float:
	var shape: PackedVector2Array = effect._ray_light_polygon.polygon
	if not _reach.has(effect) or _reach[effect][0] != shape:
		var most := 0.0
		for p in shape: most = maxf(most, p.length())
		_reach[effect] = [shape, most]
	return _reach[effect][1]

## Instead of the whole picture, which the sprite has just drawn.
func _draw_glow(l: SubViewport) -> void:
	var s: Sprite2D = l.sprite
	if not crop or s.texture == null or s.region_enabled or s.centered or Vector2(l.size) != s.get_rect().size: return
	RenderingServer.canvas_item_clear(s.get_canvas_item())
	var part: Rect2 = _glows[l]
	if part.has_area(): RenderingServer.canvas_item_add_texture_rect_region(s.get_canvas_item(), Rect2(part.position + s.offset, part.size), s.texture.get_rid(), part, Color.WHITE, false, false)
