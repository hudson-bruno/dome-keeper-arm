extends Node
## Draws the mine cheaply. The game runs two long shaders for every pixel of rock and background in every frame, although
## their result has one colour per map pixel and changes only where a tile is dug, damaged or cracks. Here the result is kept in
## one texture (rock and background never show at the same pixel), only the changed part is drawn again, and two short shaders
## add the light. The picture stays the same.
## DK_BAKE=0 turns it off.
## A tile that is all rock is drawn once, without looking for gaps, and nothing behind it is drawn at all; one without any rock is drawn as
## background only. Only the tiles at the edge of a tunnel need both (Cells). DK_CELLS=0 draws both everywhere.
## With the two, every pixel of the map is covered, so the plain ground behind it ("Background") is drawn only outside of the map.
const ROCK_SHOW := """shader_type canvas_item;
uniform sampler2D light_map : filter_nearest;
void fragment() {
	lowp vec4 baked = texture(TEXTURE, UV);
	if (baked.a < 0.45) discard;
	lowp vec4 light = texture(light_map, UV);
	COLOR = vec4(mix(baked.rgb, light.rgb, light.a * (baked.a * 2.0 - 1.0)), 1.0);
}"""
const SOLID_SHOW := """shader_type canvas_item;
render_mode blend_disabled;
uniform sampler2D light_map : filter_nearest;
void fragment() {
	lowp vec4 baked = texture(TEXTURE, UV);
	lowp vec4 light = texture(light_map, UV);
	COLOR = vec4(mix(baked.rgb, light.rgb, light.a * (baked.a * 2.0 - 1.0)), 1.0);
}"""
const REACH := 1.5 # the light of the sky reaches down this many times grad_length; the rows of tiles below that are drawn without it
const TILE := 24
const MARGIN := 2 * TILE
const STRIP := 160 # rows of the first full picture that are drawn in one frame
const WAIT_FRAMES := 4 # until the game's own render targets are filled
var max_pixels := int(OS.get_environment("PORT_BAKE_PIXELS")) if OS.has_environment("PORT_BAKE_PIXELS") else 10000000 # larger maps would need too much memory and keep the game's own shaders

class Layer:
	var sprite: Sprite2D
	var game_material: ShaderMaterial
	var game_shader: Shader
	var source: RID
	var item := RenderingServer.canvas_item_create()

	func _init(target: Sprite2D, bake: Shader, show_code: String, view: SubViewport, order: int, map: Node) -> void:
		sprite = target
		game_material = sprite.material
		game_shader = game_material.shader
		source = sprite.texture.get_rid()
		game_material.shader = bake # the game keeps setting its parameters on this material
		RenderingServer.canvas_item_set_parent(item, view.find_world_2d().canvas)
		RenderingServer.canvas_item_set_draw_index(item, order)
		RenderingServer.canvas_item_set_material(item, game_material.get_rid())
		var look := ShaderMaterial.new()
		look.shader = Shader.new()
		look.shader.code = show_code
		look.set_shader_parameter("light_map", map.get_node("ViewportLights").get_texture())
		sprite.material = look
		sprite.texture = view.get_texture()
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func draw(areas: Array) -> void:
		RenderingServer.canvas_item_clear(item)
		for a: Rect2 in areas: RenderingServer.canvas_item_add_texture_rect_region(item, a, source, a, Color.WHITE, false, false)

## Which tiles are all rock, all open or both, by the game's small picture of the holes (4 pixels a tile), and one canvas item for each row of
## tiles and kind of drawing, so that rows out of sight cost nothing.
class Cells:
	const NEAR := 2 # pixels around a tile that must be the same too; the shader's edge reaches less than 1
	var on := false
	var tiles: Vector2i
	var kind := PackedByteArray() # 0 both, 1 all rock, 2 no rock
	var solid: Array[RID] = []
	var rock: Array[RID] = []
	var back: Array[RID] = []
	var look := ShaderMaterial.new()
	var picture: RID
	var sprites: Array[Sprite2D] = []
	var open := ShaderMaterial.new()
	var low := ShaderMaterial.new() # the same below the light of the sky
	var ground: Sprite2D

	func _init(b: Baked, code: String, open_code: String, low_code: String) -> void:
		tiles = Vector2i(b.full.size) / TILE
		picture = b.view.get_texture().get_rid()
		look.shader = Shader.new()
		look.shader.code = code
		for p in ["light_map"]: look.set_shader_parameter(p, b.rock.sprite.material.get_shader_parameter(p))
		# The background without "discard" and blending. Where there is rock it writes nonsense, which the rock then covers.
		open.shader = Shader.new()
		open.shader.code = open_code
		low.shader = Shader.new()
		low.shader.code = low_code
		for u in open.shader.get_shader_uniform_list(): open.set_shader_parameter(u.name, b.back.sprite.material.get_shader_parameter(u.name))
		kind.resize(tiles.x * tiles.y)
		for y in tiles.y:
			back.append(_item(b.back.sprite, y, open.get_rid()))
			solid.append(_item(b.rock.sprite, y, look.get_rid()))
			rock.append(_item(b.rock.sprite, tiles.y + y, RID()))
		share()
		sprites = [b.rock.sprite, b.back.sprite]
		for s in sprites: s.draw.connect(func(): if on: RenderingServer.canvas_item_clear(s.get_canvas_item()))
		ground = b.map.get_node("Background")
		if ground.region_enabled:
			ground.draw.connect(_draw_ground)
			b.back.sprite.visibility_changed.connect(ground.queue_redraw)
			b.rock.sprite.visibility_changed.connect(ground.queue_redraw)

	## Left, right and below the map; the map begins above the ground.
	func _draw_ground() -> void:
		if not on or not sprites.all(func(s): return s.is_visible_in_tree()): return
		var all := ground.get_rect()
		var map := (ground.get_global_transform().affine_inverse() * (sprites[1].get_global_transform() * sprites[1].get_rect())).grow(-1.0)
		if map.position.y > all.position.y or not all.intersects(map): return
		var item := ground.get_canvas_item()
		RenderingServer.canvas_item_clear(item)
		var low := minf(map.end.y, all.end.y)
		for r in [Rect2(all.position, Vector2(map.position.x - all.position.x, low - all.position.y)),
				Rect2(map.end.x, all.position.y, all.end.x - map.end.x, low - all.position.y), Rect2(all.position.x, low, all.size.x, all.end.y - low)]:
			if r.has_area(): RenderingServer.canvas_item_add_texture_rect_region(item, r, ground.texture.get_rid(), Rect2(r.position - all.position + ground.region_rect.position, r.size), Color.WHITE, false, false)

	func _item(parent: Sprite2D, order: int, material: RID) -> RID:
		var item := RenderingServer.canvas_item_create()
		RenderingServer.canvas_item_set_parent(item, parent.get_canvas_item())
		RenderingServer.canvas_item_set_draw_index(item, order)
		RenderingServer.canvas_item_set_default_texture_filter(item, RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_NEAREST)
		if material.is_valid(): RenderingServer.canvas_item_set_material(item, material)
		else: RenderingServer.canvas_item_set_use_parent_material(item, true)
		return item

	## Which rows need the light of the sky: again when the game changes how deep it reaches.
	func share() -> void:
		var depth: float = REACH * _number("grad_length") - _number("u_grad_offset")
		for u in ["light_map"]: low.set_shader_parameter(u, open.get_shader_parameter(u))
		for y in tiles.y: RenderingServer.canvas_item_set_material(back[y], (low if y * TILE >= depth else open).get_rid())

	func _number(name: String) -> float:
		var value = open.get_shader_parameter(name)
		return RenderingServer.shader_get_parameter_default(open.shader.get_rid(), name) if value == null else value

	func free_items() -> void:
		for list in [solid, rock, back]: for item in list: RenderingServer.free_rid(item)

	func show(yes: bool) -> void:
		on = yes
		ground.queue_redraw()
		for list in [solid, rock, back]: for item in list: RenderingServer.canvas_item_set_visible(item, yes)
		for s in sprites:
			if yes: RenderingServer.canvas_item_clear(s.get_canvas_item())
			else: s.queue_redraw()

	## Looks again at the tiles within this part of the map (in its pixels) and draws their rows anew.
	func update(area: Rect2, hole: Image) -> void:
		var data := hole.get_data()
		var w := hole.get_width()
		var h := hole.get_height()
		var bytes := data.size() / (w * h)
		var per := w / tiles.x
		var from := (Vector2i(area.position) / TILE - Vector2i.ONE).clamp(Vector2i.ZERO, tiles - Vector2i.ONE)
		var to := (Vector2i(area.end) / TILE + Vector2i.ONE).clamp(Vector2i.ZERO, tiles - Vector2i.ONE)
		for y in range(from.y, to.y + 1):
			var changed := false
			for x in range(from.x, to.x + 1):
				var x0 := maxi(x * per - NEAR, 0)
				var x1 := mini((x + 1) * per + NEAR, w)
				var none := true
				var all := true
				for j in range(maxi(y * per - NEAR, 0), mini((y + 1) * per + NEAR, h)):
					var line := data.slice((j * w + x0) * bytes, (j * w + x1) * bytes)
					if none and line.count(0) != line.size(): none = false
					if all and line.count(255) != line.size(): all = false
					if not none and not all: break
				var k := 1 if none else 2 if all else 0
				if kind[y * tiles.x + x] != k:
					kind[y * tiles.x + x] = k
					changed = true
			if changed or not on: _draw_row(y)

	func _draw_row(y: int) -> void:
		for item in [solid[y], rock[y], back[y]]: RenderingServer.canvas_item_clear(item)
		var x := 0
		while x < tiles.x:
			var k := kind[y * tiles.x + x]
			var end := x + 1
			while end < tiles.x and kind[y * tiles.x + end] == k: end += 1
			var r := Rect2(x * TILE, y * TILE, (end - x) * TILE, TILE)
			if k == 1: _add(solid[y], r)
			else:
				_add(back[y], r)
				if k == 0: _add(rock[y], r)
			x = end

	func _add(item: RID, r: Rect2) -> void: RenderingServer.canvas_item_add_texture_rect_region(item, r, picture, r, Color.WHITE, false, false)

class Baked:
	var map: Node
	var full: Rect2
	var view := SubViewport.new()
	var rock: Layer
	var back: Layer
	var seen := {} # small map image -> its bytes when last drawn
	var dirty := {} # small map images that the game has changed since
	var images := 0
	var cracks: Array = []
	var strip := 0
	var cells: Cells # after the first full picture
	var cells_wait := 3

var _rock: Shader
var _back: Shader
var _use_cells := OS.get_environment("DK_CELLS") != "0"
var _waiting := {}
var _baked: Array[Baked] = []
var _see_through := {} # large layers of a map -> how to tell that they are empty

## Made by the converter from the player's own shader (tools/hy320.py): over rock with holes, or alone.
static func _back_show(alone: bool) -> String:
	return FileAccess.get_file_as_string("res://port_stubs/back_show.txt").replace("MODE", "blend_disabled" if alone else "blend_mix") \
		.replace("HOLES", "" if alone else "if (baked.a < 0.05 || baked.a > 0.45) discard;")

static func _without_sky(code: String) -> String:
	return code.get_slice("// SKY", 0) + code.get_slice("// END", 1)

## For PortEffects: the shaders put together here, so that they can be prepared before a game.
func port_shaders() -> Array:
	if OS.get_environment("DK_BAKE") == "0": return []
	return [ROCK_SHOW, SOLID_SHOW, _back_show(false), _back_show(true), _without_sky(_back_show(true))]

func _ready() -> void:
	if OS.get_environment("DK_BAKE") == "0": return
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000 # after the game has changed the map in this frame
	_rock = load("res://port_stubs/rock_bake.gdshader")
	_back = load("res://port_stubs/back_bake.gdshader")
	get_node("/root/PortNodes").tell(_on_node_added, [], [&"MainStones"])

func _on_node_added(node: Node) -> void:
	if node.name == &"MainStones" and node is Sprite2D and not node.has_meta("port_bake"): _waiting[node] = 0

func _process(_delta: float) -> void:
	for stones in _waiting.keys():
		if not is_instance_valid(stones): _waiting.erase(stones)
		elif stones.is_inside_tree() and _ready_to_bake(stones):
			_waiting[stones] += 1
			if _waiting[stones] > WAIT_FRAMES:
				_waiting.erase(stones)
				stones.set_meta("port_bake", true)
				_install(stones)
	for layer in _see_through.keys():
		if is_instance_valid(layer): layer.visible = _see_through[layer].call()
		else: _see_through.erase(layer)
	for b: Baked in _baked.duplicate():
		if not is_instance_valid(b.map):
			RenderingServer.free_rid(b.rock.item)
			RenderingServer.free_rid(b.back.item)
			if b.cells: b.cells.free_items()
			_baked.erase(b)
		elif b.map.is_inside_tree(): _update(b)

func _ready_to_bake(stones: Sprite2D) -> bool:
	var map := stones.get_parent().get_parent()
	return "holeImage" in map and map.get("_isMapReady") and map.holeImage != null and stones.material is ShaderMaterial

func _install(stones: Sprite2D) -> void:
	var map := stones.get_parent().get_parent()
	# The glow of carried resources and the pixel effects lie over the whole map, also while there is nothing in them.
	var glow := map.get_node("AdditionalEffects/BundleResourceTracker")
	_see_through[glow.effect_sprite] = func(): return is_instance_valid(glow) and not glow.tracked_resources.is_empty()
	_see_through[map.get_node("PixelatedEffects")] = func(): return is_instance_valid(map) and map.viewportTopEffectsAnchor.get_child_count() > 0
	var size := Vector2i(map.tilemap_size) * TILE
	if size.x * size.y > max_pixels or map.get_node("ViewportRocks").size != size:
		print("PortBake: left as it is, ", size)
		return
	var b := Baked.new()
	b.map = map
	b.full = Rect2(Vector2.ZERO, size)
	b.view.name = "PortBakeView"
	b.view.size = size
	b.view.disable_3d = true
	b.view.transparent_bg = true
	b.view.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	b.view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	map.add_child(b.view) # so that it is freed with the map
	b.back = Layer.new(map.get_node("BackgroundRender/BackgroundSprite"), _back, _back_show(false), b.view, 0, map)
	b.rock = Layer.new(stones, _rock, ROCK_SHOW, b.view, 1, map)
	for image in ["hole", "rockFalloff", "damage"]:
		map.get(image + "Texture").changed.connect(func(): b.dirty[image] = true)
		b.seen[image] = map.get(image + "Image").get_data()
	b.images = map.get_node("ViewportBackgroundAlpha/AlphaImages").get_child_count()
	_baked.append(b)
	print("PortBake: ", size)

func _update(b: Baked) -> void:
	for p in ["palette", "ground_color", "grad_length", "u_grad_offset"]:
		var value = b.back.game_material.get_shader_parameter(p)
		if value != null and b.back.sprite.material.get_shader_parameter(p) != value:
			b.back.sprite.material.set_shader_parameter(p, value)
			if b.cells:
				b.cells.open.set_shader_parameter(p, value)
				b.cells.share()
			if p == "palette": b.strip = 0
	var areas := []
	for image in b.dirty:
		var area := _changed(b, image)
		if area.has_area(): areas.append(area)
		if area.has_area() and image == "hole" and b.cells: b.cells.update(area, b.map.holeImage)
	b.dirty.clear()
	var images: int = b.map.get_node("ViewportBackgroundAlpha/AlphaImages").get_child_count()
	if images != b.images:
		b.images = images
		b.strip = 0
	if b.strip * STRIP < b.full.size.y: # the first full picture, spread over some frames, from the surface down
		var strip := Rect2(0, b.strip * STRIP, b.full.size.x, STRIP).intersection(b.full)
		b.strip += 1
		areas.append(strip)
	elif b.cells == null and _use_cells and b.map.holeImage.get_width() == int(b.full.size.x) / TILE * 4 and b.map.holeImage.get_format() == Image.FORMAT_RGB8:
		b.cells_wait -= 1 # the last strip has to be there: these tiles are drawn as they are, without a look at what is behind them
		if b.cells_wait < 0:
			b.cells = Cells.new(b, SOLID_SHOW, _back_show(true), _without_sky(_back_show(true)))
			b.cells.update(b.full, b.map.holeImage)
			b.cells.show(true)
	areas = _joined(areas)
	var cracks := []
	var impacts: SubViewport = b.map.viewport_crack_impact
	if impacts.render_target_update_mode != SubViewport.UPDATE_DISABLED:
		for c in impacts.get_children():
			if c is Node2D: cracks.append(Rect2(c.position - Vector2(48, 48), Vector2(96, 96)).intersection(b.full))
	var rock_only := [] # a flash of cracks changes neither the tunnels nor the background
	for c in _joined(cracks + b.cracks): # once more after the last flash
		if not areas.any(func(a): return a.encloses(c)): rock_only.append(c)
	b.cracks = cracks
	if areas.is_empty() and rock_only.is_empty(): return
	b.back.draw(areas)
	b.rock.draw(areas + rock_only) # over the background: where there is no rock this shader writes nothing
	b.view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	b.view.render_target_update_mode = SubViewport.UPDATE_ONCE

## The same areas with those joined that together cover less than each for itself: both shaders are slow for every pixel.
func _joined(areas: Array) -> Array:
	var out := []
	for a: Rect2 in areas:
		var i := 0
		while i < out.size():
			var both := a.merge(out[i])
			if both.get_area() <= a.get_area() + out[i].get_area():
				a = both
				out.remove_at(i)
				i = 0
			else: i += 1
		out.append(a)
	return out

## The part of the map, in its pixels, where a small map image has changed, with room for the shaders' blur and noise.
func _changed(b: Baked, which: String) -> Rect2:
	var image: Image = b.map.get(which + "Image")
	var old: PackedByteArray = b.seen[which]
	var new := image.get_data()
	b.seen[which] = new
	if old == new or old.size() != new.size(): return Rect2()
	var w := image.get_width()
	var h := image.get_height()
	var row := new.size() / h
	var bytes := row / w
	var top := _same(old, new) / row
	var bottom := h - 1 - _same_end(old, new) / row
	var left := w
	var right := 0
	for y in range(top, bottom + 1):
		var o := old.slice(y * row, (y + 1) * row)
		var n := new.slice(y * row, (y + 1) * row)
		if o == n: continue
		left = mini(left, _same(o, n) / bytes)
		right = maxi(right, w - 1 - _same_end(o, n) / bytes)
	var scale := b.full.size / Vector2(w, h)
	return Rect2(Vector2(left, top) * scale, Vector2(right - left + 1, bottom - top + 1) * scale).grow(MARGIN).intersection(b.full)

## How many bytes are the same at the start and at the end of two different byte arrays of one size (halving the search each time).
func _same(a: PackedByteArray, b: PackedByteArray) -> int:
	var low := 0
	var high := a.size() - 1
	while low < high:
		var mid := (low + high) / 2
		if a.slice(low, mid + 1) == b.slice(low, mid + 1): low = mid + 1
		else: high = mid
	return low

func _same_end(a: PackedByteArray, b: PackedByteArray) -> int:
	var low := 0
	var high := a.size() - 1
	while low < high:
		var mid := (low + high + 1) / 2
		if a.slice(mid, high + 1) == b.slice(mid, high + 1): high = mid - 1
		else: low = mid
	return a.size() - 1 - low
