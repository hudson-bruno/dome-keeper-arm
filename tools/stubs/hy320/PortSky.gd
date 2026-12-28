extends Node
## Draws the sky cheaply. The game paints five to seven see-through layers over the whole view in every frame, also deep in the mine,
## where the solid ground covers them. Here nothing of them is drawn below the ground's upper edge, and while neither the camera nor
## the layers move, finished pictures of them are shown: one, or with weather one for the layers up to each weather, so that the game's own weather is drawn between them in the same order.
## While they move, only the rows above the ground are painted.
## The veil that snow lays over everything behind it stands still as well: it goes into the next picture (and into the colour of the near
## flakes, which it covers), DK_SKY_VEILS=0 leaves it to the game.
## DK_SKY=0 turns it off, DK_SKY_WEATHER=0 gives weather the game's own drawing of all layers back.
const BEHIND := -1 # layers with a z index below this one lie behind the ground
const STILL_FRAMES := 2 # so long must the view be still before the picture is made

class Backdrop:
	var node: Node2D
	var layers: Array[Sprite2D] = []
	var pictures: Array[SubViewport] = [] # made when they are first needed
	var items: Array[RID] = []
	var quads: Array[RID] = []
	var last := []
	var still := 0
	var clipped := false
	var shown := 0 # 0: the game's own layers, 1: the pictures, 2: nothing
	var used := 0 # pictures in use
	var veils := {} # number of a layer -> [the game's veil in front of it, its colour, the clouds of flakes that it covers]
	var veils_last := []
	var veils_still := 0
	var hidden: Array[CanvasItem] = []
	var premultiplied := CanvasItemMaterial.new() # a picture with see-through parts holds colours that are already weakened by them

	func _init(sky: Node2D) -> void:
		node = sky
		premultiplied.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
		for c in sky.get_children():
			if c is Sprite2D and c.z_index < BEHIND and c.z_as_relative: layers.append(c)
		layers.sort_custom(func(a, b): return a.z_index < b.z_index)

	var fog_picture: SubViewport
	var fog_items: Array[RID] = []
	var fog_look: ShaderMaterial
	var fog_banks := []

	## Two banks of fog and the two pictures between them in one draw, see PortFog.gd.
	func join_fog(world: Viewport, to_pixels: Transform2D, fog: Node) -> void:
		var banks := []
		if shown == 1 and used == 2 and veils.is_empty() and fog.on and fog.one:
			for l in layers: if busy(l): banks.append(fog.bank_of(l))
			if banks.size() != 2 or banks[0].is_empty() or banks[1].is_empty() or not busy(layers[-1]): banks = []
		if banks != fog_banks:
			for f in fog_banks: if not f in banks: fog.set_apart(f, false)
			fog_banks = banks
			if not quads.is_empty(): RenderingServer.canvas_item_set_material(quads[0], fog_look.get_rid() if fog_look and not banks.is_empty() else RID())
		if banks.is_empty():
			if fog_picture: fog_picture.render_target_update_mode = SubViewport.UPDATE_DISABLED
			return
		if fog_picture == null:
			fog_picture = SubViewport.new()
			fog_picture.name = "PortSkyFog"
			fog_picture.disable_3d = true
			fog_picture.transparent_bg = true
			world.add_child(fog_picture)
			for i in 2:
				fog_items.append(RenderingServer.canvas_item_create())
				RenderingServer.canvas_item_set_parent(fog_items[i], fog_picture.find_world_2d().canvas)
				RenderingServer.canvas_item_set_interpolated(fog_items[i], false)
			fog_look = ShaderMaterial.new()
			fog_look.shader = fog._one_shader
			fog_look.set_shader_parameter("fog", fog_picture.get_texture())
			RenderingServer.canvas_item_set_material(quads[0], fog_look.get_rid())
		if fog_picture.size != world.size / 2: fog_picture.size = world.size / 2
		fog_look.set_shader_parameter("front", pictures[1].get_texture())
		var half := Transform2D(0.0, Vector2(fog_picture.size) / Vector2(world.size), 0.0, Vector2.ZERO) * to_pixels
		for i in 2:
			var colour: Color = banks[i][0].modulate * banks[i][0].self_modulate
			fog_look.set_shader_parameter("near_colour" if i else "far_colour", Vector3(colour.r, colour.g, colour.b))
			fog.paint(fog_items[i], banks[i], i, half)
			fog.set_apart(banks[i], true)
		RenderingServer.canvas_item_set_visible(quads[1], false)
		fog_picture.render_target_update_mode = SubViewport.UPDATE_ONCE

	func free_items() -> void:
		for i in fog_items: RenderingServer.free_rid(i)
		for i in items: RenderingServer.free_rid(i)
		for q in quads: RenderingServer.free_rid(q)

	## Finds the veils that do not change. The result only becomes part of the picture when they have been still for some frames.
	func look_for_veils(allowed: bool) -> void:
		var found := {}
		var state := []
		if allowed:
			for i in layers.size():
				if not is_instance_valid(layers[i]) or not busy(layers[i]): continue
				var drawn := []
				for slot in layers[i].get_children(): if slot is CanvasItem: _drawn(slot, Color.WHITE, drawn)
				if drawn.is_empty(): continue
				var veil: CanvasItem = drawn[-1][0]
				if not veil is TextureRect or not veil.texture is GradientTexture2D or veil.material or veil.use_parent_material or veil.get_child_count() > 0: continue
				var clouds := []
				if i == layers.size() - 1: # no picture comes after it: only flakes that take the veil's colour themselves may lie below it
					for d in drawn.slice(0, -1): if d[0].has_meta(&"port_snow_drawn"): clouds.append(d[0])
					if clouds.size() != drawn.size() - 1: continue
				found[i] = [veil, drawn[-1][1], clouds]
				state.append_array([i, veil, drawn[-1][1], veil.get_global_transform(), veil.size, clouds.size()])
		if state == veils_last: veils_still += 1
		else: veils_still = 0
		veils_last = state
		veils = found if veils_still >= STILL_FRAMES else {}

	func _drawn(n: CanvasItem, tint: Color, out: Array) -> void: # everything below a slot that is painted, in order
		if not n.visible: return
		tint *= n.modulate
		if tint.a < 0.007: return # the engine leaves it out as well
		if not (n is Marker2D or n is Sprite2D and n.texture == null): out.append([n, tint * n.self_modulate])
		for c in n.get_children(): if c is CanvasItem: _drawn(c, tint, out)

	func _hide_veils(what: int) -> void:
		var now: Array[CanvasItem] = []
		if what == 1: for v in veils.values(): now.append(v[0])
		for h in hidden:
			if is_instance_valid(h) and not h in now: RenderingServer.canvas_item_set_visible(h.get_canvas_item(), h.visible)
		for h in now: RenderingServer.canvas_item_set_visible(h.get_canvas_item(), false)
		hidden = now
		for v in veils.values():
			for c in v[2]: c.set_meta(&"port_veil", [v[0], v[1]] if what == 1 else [])

	func show(what: int) -> void:
		_hide_veils(what)
		for l in layers:
			if not is_instance_valid(l): continue
			var weather := busy(l)
			RenderingServer.canvas_item_set_visible(l.get_canvas_item(), l.visible and (what == 0 or weather))
			if what == 1 and weather: RenderingServer.canvas_item_clear(l.get_canvas_item()) # its picture is shown, only the weather in it is still drawn
			elif what != 1 and shown == 1: _own(l)
		for i in quads.size(): RenderingServer.canvas_item_set_visible(quads[i], what == 1 and i < used)
		shown = what

	## Gives a layer its own drawing back in this very frame; the game's node repeats it in the next one.
	func _own(l: Sprite2D) -> void:
		RenderingServer.canvas_item_clear(l.get_canvas_item())
		if l.texture: RenderingServer.canvas_item_add_texture_rect(l.get_canvas_item(), _box(l), l.texture.get_rid())
		l.queue_redraw()

	func _box(l: Sprite2D) -> Rect2:
		var box := l.get_rect()
		if l.flip_h: box.size.x = -box.size.x
		if l.flip_v: box.size.y = -box.size.y
		return box

	## Paints only the uppermost rows of the view; 0 = everything, as in the game.
	func clip(to_pixels: Transform2D, width: int, height: int) -> void:
		if height == 0 and not clipped: return
		clipped = height > 0
		for l in layers:
			if not is_instance_valid(l): continue
			var cut := clipped and not busy(l)
			if cut: RenderingServer.canvas_item_set_custom_rect(l.get_canvas_item(), true, (to_pixels * l.global_transform).affine_inverse() * Rect2(-1, -1, width + 2, height + 2))
			else: # the engine keeps this rectangle until the layer is drawn anew, so it has to be the full one
				RenderingServer.canvas_item_set_custom_rect(l.get_canvas_item(), false, l.get_rect())
			RenderingServer.canvas_item_set_clip(l.get_canvas_item(), cut)

	## Does the game have something in one of the layer's slots, such as weather?
	func busy(layer: Node) -> bool:
		for slot in layer.get_children():
			if slot.get_child_count() > 0 or not slot is Marker2D: return true
		return false

	## Only plain layers can go into the picture: nothing that moves by itself hangs below them.
	func plain(with_weather: bool) -> bool:
		if layers.is_empty(): return false
		for c in node.get_children():
			if c.z_index >= BEHIND: continue
			if c is Sprite2D:
				if c.region_enabled or c.hframes * c.vframes > 1 or c.modulate != Color.WHITE or c.self_modulate != Color.WHITE: return false
			if busy(c) and not (with_weather and _weather_fits(c)): return false
		return node.modulate == Color.WHITE and node.self_modulate == Color.WHITE

	## Weather that is drawn right after its layer, in front of it and behind the next one.
	func _weather_fits(layer: Node) -> bool:
		for slot in layer.get_children():
			if not slot is Marker2D or slot.z_index != 0 or slot.show_behind_parent: return false
			for w in slot.get_children(): if w is CanvasItem and (w.z_index != 0 or w.show_behind_parent or w.top_level): return false
		return true

	## The number of the picture that each layer goes into: a new one begins behind every layer that has something in front of it.
	func _groups() -> Array[int]:
		var out: Array[int] = []
		var n := 0
		for i in layers.size():
			if i > 0:
				var between := busy(layers[i - 1])
				for c in node.get_children(): if not c is Sprite2D and c is CanvasItem and c.z_index >= layers[i - 1].z_index and c.z_index <= layers[i].z_index and busy(c): between = true
				if between: n += 1
			out.append(n)
		return out

	func paint(world: Viewport, to_pixels: Transform2D, height: int) -> void:
		var group := _groups()
		used = group[-1] + 1
		while pictures.size() < used:
			var picture := SubViewport.new()
			picture.name = "PortSkyPicture%d" % pictures.size()
			picture.disable_3d = true
			picture.transparent_bg = true
			picture.render_target_update_mode = SubViewport.UPDATE_DISABLED
			world.add_child(picture) # drawn before the world, freed with it
			pictures.append(picture)
			var quad := RenderingServer.canvas_item_create()
			if pictures.size() > 1: RenderingServer.canvas_item_set_material(quad, premultiplied.get_rid())
			RenderingServer.canvas_item_set_parent(quad, node.get_canvas_item())
			RenderingServer.canvas_item_set_default_texture_filter(quad, RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_NEAREST)
			RenderingServer.canvas_item_set_interpolated(quad, false)
			quads.append(quad)
		while items.size() < layers.size() * 2:
			items.append(RenderingServer.canvas_item_create())
			RenderingServer.canvas_item_set_interpolated(items[-1], false) # the engine would blend from the place in the last picture, and this one is drawn only once
		for i in layers.size():
			var l := layers[i]
			var item := items[i]
			RenderingServer.canvas_item_clear(item)
			RenderingServer.canvas_item_set_parent(item, pictures[group[i]].find_world_2d().canvas)
			if not l.visible or l.texture == null: continue
			RenderingServer.canvas_item_set_draw_index(item, i * 2)
			RenderingServer.canvas_item_set_material(item, l.material.get_rid() if l.material else RID())
			RenderingServer.canvas_item_set_default_texture_filter(item, _filter(l))
			RenderingServer.canvas_item_set_transform(item, to_pixels * l.global_transform)
			RenderingServer.canvas_item_add_texture_rect(item, _box(l), l.texture.get_rid())
		for i in layers.size():
			var item := items[layers.size() + i]
			RenderingServer.canvas_item_clear(item)
			if not veils.has(i): continue
			var veil: TextureRect = veils[i][0]
			RenderingServer.canvas_item_set_parent(item, pictures[group[mini(i + 1, layers.size() - 1)]].find_world_2d().canvas)
			RenderingServer.canvas_item_set_draw_index(item, i * 2 + 1)
			RenderingServer.canvas_item_set_default_texture_filter(item, _filter(veil))
			RenderingServer.canvas_item_set_transform(item, to_pixels * veil.get_global_transform())
			RenderingServer.canvas_item_add_texture_rect(item, Rect2(Vector2.ZERO, veil.size), veil.texture.get_rid(), false, veils[i][1])
		var area := Rect2(0, 0, world.size.x, height)
		for i in used:
			var picture := pictures[i]
			if picture.size != world.size: picture.size = world.size
			picture.snap_2d_transforms_to_pixel = world.snap_2d_transforms_to_pixel
			picture.snap_2d_vertices_to_pixel = world.snap_2d_vertices_to_pixel
			picture.render_target_update_mode = SubViewport.UPDATE_DISABLED
			picture.render_target_update_mode = SubViewport.UPDATE_ONCE
			var quad := quads[i]
			RenderingServer.canvas_item_clear(quad)
			RenderingServer.canvas_item_set_z_index(quad, layers[group.find(i)].z_index)
			RenderingServer.canvas_item_set_visibility_layer(quad, node.visibility_layer)
			RenderingServer.canvas_item_set_transform(quad, (to_pixels * node.global_transform).affine_inverse())
			RenderingServer.canvas_item_add_texture_rect_region(quad, area, picture.get_texture().get_rid(), area, Color.WHITE, false, false)

	func _filter(n: CanvasItem) -> int:
		var c: Node = n
		while c is CanvasItem:
			if c.texture_filter != CanvasItem.TEXTURE_FILTER_PARENT_NODE: return c.texture_filter
			c = c.get_parent()
		return n.get_viewport().canvas_item_default_texture_filter + 1

var on := true # tests switch these at run time
var rows_only := OS.get_environment("DK_SKY_ROWS") != "0"
var pictures := true
var with_veils := OS.get_environment("DK_SKY_VEILS") != "0"
var with_weather := OS.get_environment("DK_SKY_WEATHER") != "0"
var counts := [0, 0, 0, 0] # frames: the game's layers, picture, nothing, pictures made
var _skies: Array[Backdrop] = []
var _grounds: Array[Sprite2D] = []

func _ready() -> void:
	if OS.get_environment("DK_SKY") == "0": return
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_node("/root/PortNodes").tell(_on_node_added, [], [&"MainStones"] + range(1, 10).map(func(i): return StringName("ParallaxBackgroundteam%d" % i)))
	RenderingServer.frame_pre_draw.connect(_before_drawing) # the camera and the layers are where this frame shows them

func _on_node_added(n: Node) -> void:
	if n.name == &"MainStones":
		var ground = n.get_node_or_null("../../Background")
		if ground is Sprite2D and not ground in _grounds: _grounds.append(ground)
	elif n is ParallaxBG and String(n.name).begins_with("ParallaxBackgroundteam"): _add.call_deferred(n)

func _add(n) -> void:
	if is_instance_valid(n) and n.is_inside_tree(): _skies.append(Backdrop.new(n))

func _before_drawing() -> void:
	_grounds.assign(_grounds.filter(func(g): return is_instance_valid(g)))
	for s: Backdrop in _skies.duplicate():
		if not is_instance_valid(s.node):
			s.free_items()
			_skies.erase(s)
		elif s.node.is_visible_in_tree():
			_update(s)
			if s.node.get_viewport() is SubViewport and has_node("/root/PortFog"):
				var world := s.node.get_viewport()
				s.join_fog(world, world.get_final_transform() * world.canvas_transform, get_node("/root/PortFog"))

func _update(s: Backdrop) -> void:
	var world: Viewport = s.node.get_viewport()
	if not world is SubViewport or not on:
		if s.shown != 0: s.show(0)
		s.clip(Transform2D(), 0, 0)
		s.last = []
		return
	var to_pixels: Transform2D = world.get_final_transform() * world.canvas_transform
	var height: int = world.size.y # how many rows of the view show sky
	for g in _grounds:
		if g.is_inside_tree() and g.is_visible_in_tree() and g.get_viewport() == world:
			var box: Rect2 = to_pixels * (g.global_transform * g.get_rect())
			if box.position.x <= 0 and box.end.x >= world.size.x and box.end.y >= world.size.y: height = clampi(ceili(box.position.y) + 1, 0, height)
	if height == 0 or height == 1:
		s.show(2) # every frame: weather may have come or gone
		s.last = []
		counts[2] += 1
		return
	s.look_for_veils(with_veils and with_weather and pictures)
	var now := [world.size, height, to_pixels, s.node.visibility_layer, with_weather]
	for i in s.veils: now.append_array([i, s.veils[i][0], s.veils[i][1]])
	for c in s.node.get_children(): now.append(s.busy(c))
	for l in s.layers:
		now.append_array([l.visible, l.global_transform, l.texture, l.material])
		if l.material is ShaderMaterial: now.append(l.material.get_shader_parameter("palette"))
	if now == s.last: s.still += 1
	else: s.still = 0
	s.last = now
	if s.still < STILL_FRAMES or not pictures or not s.plain(with_weather):
		if s.shown != 0: s.show(0)
		s.clip(to_pixels, world.size.x, height if rows_only and height < world.size.y else 0)
		counts[0] += 1
		return
	if s.shown != 1 or s.still == STILL_FRAMES:
		s.paint(world, to_pixels, height)
		counts[3] += 1
	s.show(1) # every frame: the game may have drawn a layer with weather anew
	counts[1] += 1
