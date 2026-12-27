extends Node
## Draws the mine cheaply. The game runs two long shaders for every pixel of rock and background in every frame, although
## their result has one colour per map pixel and changes only where a tile is dug, damaged or cracks. Here the result is kept in
## one texture (rock and background never show at the same pixel), only the changed part is drawn again, and two short shaders
## add the light. The picture stays the same.
## DK_BAKE=0 turns it off.
## A very large mine would take too much memory for that. There the texture is only as wide as the mine and BAND rows high, and holds the rows
## around the view: row y of the mine is row y modulo BAND of the texture, and rows are drawn again as they come near. DK_BAND=0 turns this off.
const ROCK_SHOW := """shader_type canvas_item;
uniform sampler2D light_map : filter_nearest;
uniform vec2 pixel_size;
void fragment() {
	vec2 at = floor(UV * pixel_size) / pixel_size;
	lowp vec4 baked = texture(TEXTURE, UV);
	if (baked.a < 0.45) discard;
	lowp vec4 light = texture(light_map, at);
	COLOR = vec4(mix(baked.rgb, light.rgb, light.a * (baked.a * 2.0 - 1.0)), 1.0);
}"""
const TILE := 24
const MARGIN := 2 * TILE
const STRIP := 160 # rows of the first full picture that are drawn in one frame
const BAND := 1024 # the camera shows at most 720 rows
const STEP := 2 * TILE # rows that are added to the band at a time
const WAIT_FRAMES := 4 # until the game's own render targets are filled
var max_pixels := int(OS.get_environment("PORT_BAKE_PIXELS")) if OS.has_environment("PORT_BAKE_PIXELS") else 10000000 # larger maps would need too much memory and keep the game's own shaders

class Layer:
	var sprite: Sprite2D
	var game_material: ShaderMaterial
	var game_shader: Shader
	var source: RID
	var item := RenderingServer.canvas_item_create()
	var band := 0 # height of the texture, if it holds only a part of the rows
	var look := ShaderMaterial.new()

	func _init(target: Sprite2D, bake: Shader, show_code: String, view: SubViewport, order: int, map: Node, rows: int) -> void:
		band = rows
		sprite = target
		game_material = sprite.material
		game_shader = game_material.shader
		source = sprite.texture.get_rid()
		game_material.shader = bake # the game keeps setting its parameters on this material
		RenderingServer.canvas_item_set_parent(item, view.find_world_2d().canvas)
		RenderingServer.canvas_item_set_draw_index(item, order)
		RenderingServer.canvas_item_set_material(item, game_material.get_rid())
		look.shader = Shader.new()
		var size := Vector2(sprite.texture.get_size())
		look.shader.code = show_code if not band else _banded(show_code)
		look.set_shader_parameter("pixel_size", size)
		look.set_shader_parameter("light_map", map.get_node("ViewportLights").get_texture())
		sprite.material = look
		if band: # the sprite keeps the game's texture, which gives it its size
			look.set_shader_parameter("band_map", view.get_texture())
			look.set_shader_parameter("turns", size.y / band)
		else: sprite.texture = view.get_texture()
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func draw(areas: Array) -> void:
		RenderingServer.canvas_item_clear(item)
		for a: Rect2 in areas:
			var from := a
			while band and from.has_area(): # cut where the texture begins again from its top
				var y := fposmod(from.position.y, band)
				var part := Rect2(from.position, Vector2(from.size.x, minf(from.size.y, band - y)))
				RenderingServer.canvas_item_add_texture_rect_region(item, Rect2(Vector2(part.position.x, y), part.size), source, part, Color.WHITE, false, false)
				from = Rect2(from.position.x, part.end.y, from.size.x, from.size.y - part.size.y)
			if not band: RenderingServer.canvas_item_add_texture_rect_region(item, a, source, a, Color.WHITE, false, false)

	static func _banded(code: String) -> String:
		return code.replace("texture(TEXTURE, UV)", "texture(band_map, vec2(UV.x, fract(UV.y * turns)))") \
			.replace("uniform vec2 pixel_size;", "uniform vec2 pixel_size;\nuniform sampler2D band_map : filter_nearest, repeat_disable;\nuniform float turns;")

	## The game's own shader again, while the view shows more rows than the band has.
	func as_in_the_game(yes: bool, bake: Shader) -> void:
		game_material.shader = game_shader if yes else bake
		sprite.material = game_material if yes else look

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
	var band := 0
	var low := 0 # the band holds the rows from low to high
	var high := 0
	var plain := false # as in the game for now

var _rock: Shader
var _back: Shader
var _back_show := "" # made by the converter from the player's own shader (tools/bake_shaders.py)
var _waiting := {}
var _baked: Array[Baked] = []
var _see_through := {} # large layers of a map -> how to tell that they are empty

func _ready() -> void:
	if OS.get_environment("DK_BAKE") == "0": return
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000 # after the game has changed the map in this frame
	_rock = load("res://port_stubs/rock_bake.gdshader")
	_back = load("res://port_stubs/back_bake.gdshader")
	_back_show = load("res://port_stubs/back_show.gdshader").code
	get_tree().node_added.connect(_on_node_added)
	RenderingServer.frame_pre_draw.connect(_before_drawing)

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
			_baked.erase(b)
		elif b.map.is_inside_tree() and not b.band: _update(b)

func _before_drawing() -> void: # the camera is where this frame shows it
	for b: Baked in _baked: if b.band and is_instance_valid(b.map) and b.map.is_inside_tree(): _update(b)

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
	var band := BAND if size.x * size.y > max_pixels and size.y > BAND and not Keepers.isSplitScreen and OS.get_environment("DK_BAND") != "0" else 0
	if (size.x * size.y > max_pixels and not band) or map.get_node("ViewportRocks").size != size:
		print("PortBake: left as it is, ", size)
		return
	var b := Baked.new()
	b.map = map
	b.full = Rect2(Vector2.ZERO, size)
	b.view.name = "PortBakeView"
	b.band = band
	b.view.size = Vector2i(size.x, band) if band else size
	b.view.disable_3d = true
	b.view.transparent_bg = true
	b.view.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	b.view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	map.add_child(b.view) # so that it is freed with the map
	b.back = Layer.new(map.get_node("BackgroundRender/BackgroundSprite"), _back, _back_show, b.view, 0, map, band)
	b.rock = Layer.new(stones, _rock, ROCK_SHOW, b.view, 1, map, band)
	for image in ["hole", "rockFalloff", "damage"]:
		map.get(image + "Texture").changed.connect(func(): b.dirty[image] = true)
		b.seen[image] = map.get(image + "Image").get_data()
	b.images = map.get_node("ViewportBackgroundAlpha/AlphaImages").get_child_count()
	_baked.append(b)
	print("PortBake: ", size, ", %d rows at a time" % band if band else "")

func _update(b: Baked) -> void:
	for p in ["palette", "ground_color", "grad_length", "u_grad_offset"]:
		var value = b.back.game_material.get_shader_parameter(p)
		if value != null and b.back.sprite.material.get_shader_parameter(p) != value:
			b.back.sprite.material.set_shader_parameter(p, value)
			if p == "palette": _anew(b)
	var areas := []
	for image in b.dirty:
		var area := _changed(b, image)
		if area.has_area(): areas.append(area)
	b.dirty.clear()
	var images: int = b.map.get_node("ViewportBackgroundAlpha/AlphaImages").get_child_count()
	if images != b.images:
		b.images = images
		_anew(b)
	if b.band:
		areas = _band_rows(b, areas)
		if b.plain: return
	elif b.strip * STRIP < b.full.size.y: # the first full picture, spread over some frames, from the surface down
		var strip := Rect2(0, b.strip * STRIP, b.full.size.x, STRIP).intersection(b.full)
		b.strip += 1
		areas.append(strip)
	areas = _joined(areas)
	var cracks := []
	var impacts: SubViewport = b.map.viewport_crack_impact
	if impacts.render_target_update_mode != SubViewport.UPDATE_DISABLED:
		for c in impacts.get_children():
			if c is Node2D: cracks.append(Rect2(c.position - Vector2(48, 48), Vector2(96, 96)).intersection(b.full))
		if b.band: cracks = _inside(b, cracks)
	var rock_only := [] # a flash of cracks changes neither the tunnels nor the background
	for c in _joined(cracks + (_inside(b, b.cracks) if b.band else b.cracks)): # once more after the last flash
		if not areas.any(func(a): return a.encloses(c)): rock_only.append(c)
	b.cracks = cracks
	if areas.is_empty() and rock_only.is_empty(): return
	b.back.draw(areas)
	b.rock.draw(areas + rock_only) # over the background: where there is no rock this shader writes nothing
	b.view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	b.view.render_target_update_mode = SubViewport.UPDATE_ONCE

func _anew(b: Baked) -> void:
	b.strip = 0
	b.low = 0
	b.high = 0

func _inside(b: Baked, areas: Array) -> Array: # the parts in rows that the band holds
	var rows := Rect2(0, b.low, b.full.size.x, b.high - b.low)
	return areas.map(func(a): return a.intersection(rows)).filter(func(a): return a.has_area())

## Moves the band along with the view. Returns what has to be drawn: changes in the rows it holds, and the rows that are new in it.
func _band_rows(b: Baked, changed: Array) -> Array:
	var sprite: Sprite2D = b.rock.sprite
	var shown: Rect2 = (sprite.get_viewport().get_canvas_transform() * sprite.get_global_transform()).affine_inverse() * sprite.get_viewport().get_visible_rect()
	var all := int(b.full.size.y)
	var from := clampi(floori((shown.position.y - MARGIN) / STEP) * STEP, 0, all)
	var to := clampi(ceili((shown.end.y + MARGIN) / STEP) * STEP, 0, all)
	var plain := to - from > b.band
	if plain != b.plain:
		b.plain = plain
		b.back.as_in_the_game(plain, _back)
		b.rock.as_in_the_game(plain, _rock)
		_anew(b)
	if plain or to <= from: return []
	var out := _inside(b, changed)
	if from > b.high or to < b.low or b.low == b.high: # nothing of the old rows is of use
		b.low = from
		b.high = from
		out = []
	var before := out.size()
	if to > b.high: _add_rows(b, out, b.high, to)
	if from < b.low: _add_rows(b, out, from, b.low)
	if out.size() == before and out.is_empty() and b.high - b.low < b.band: # a quiet frame: a few rows in advance, below first
		if b.high < all: _add_rows(b, out, b.high, mini(b.high + STEP, all))
		elif b.low > 0: _add_rows(b, out, maxi(b.low - STEP, 0), b.low)
	return out

func _add_rows(b: Baked, out: Array, from: int, to: int) -> void:
	out.append(Rect2(0, from, b.full.size.x, to - from))
	if to > b.high: # rows that fall out at the other end are written over
		b.high = to
		b.low = maxi(b.low, to - b.band)
	else:
		b.low = from
		b.high = mini(b.high, from + b.band)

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

## For PortEffects: the shaders made here, so that they can be prepared before a game.
func port_shaders() -> Array: return [ROCK_SHOW, _back_show, Layer._banded(ROCK_SHOW), Layer._banded(_back_show)] if _back_show else []
