extends Node
## One full-screen draw instead of three. The game shows the finished world, then the HUD, then the glow of the split screen, each as a
## see-through layer over the whole picture. With one player the glow is always empty, and world and HUD fit into one draw.
## Split screen gets the game's own layers back. DK_COMBINE=0 turns it off.
## The port also does the game's colour adjustment (WorldEnvironment: a little less contrast and a colour curve). Godot does it with its 3D
## renderer, which copies the whole picture there and back in every frame: 17 ms for 1280x720 on a Mali-G31. Here the world gets it in its own
## small size (_grade), and the HUD where it covers the world. DK_GRADE=0 leaves it to Godot.
## The HUD needs no picture of its own then: its canvases are drawn straight onto the last picture, over the world, and memtrim.so gives them
## the colours (lighter.c; it knows them by their modulation). DK_DIRECT=0 leaves the HUD in its own picture.
## The game darkens the deep mine around the keeper (Vignette) with a last layer over the world that reads the picture below it. For that the
## graphics chip has to put the picture away and start again, 3.5 ms on a Mali-G31. The step that adjusts the colours has the finished world
## anyway, so it darkens it too, with a shader that the converter makes from the game's (tools/hy320.py). Only with one centre, the keeper; DK_DARK=0 leaves it to the game.
## While the upgrades screen is open and the game stands still, the hidden world is not drawn again.
const BOTH := """shader_type canvas_item;
render_mode blend_disabled;
uniform sampler2D hud;
void fragment() {
	lowp vec4 h = texture(hud, UV);
	COLOR = vec4(mix(COLOR.rgb, h.rgb, h.a), 1.0);
}"""
const BOTH_GRADED := """shader_type canvas_item;
render_mode blend_disabled;
uniform sampler2D hud;
uniform sampler2D world : FILTER, repeat_disable;
void fragment() {
	lowp vec4 h = texture(hud, UV);
	vec3 w = texture(world, UV).rgb;
	if (h.a > 0.0) {
		vec3 c = textureLod(hud, UV, 0.0).rgb; // read again: only then the compiler really skips all this where the HUD is empty
		GRADE
		w = mix(w, c, h.a);
	}
	COLOR = vec4(w, 1.0);
}"""
const BOTH_ONCE := """shader_type canvas_item;
render_mode blend_disabled;
uniform sampler2D hud;
uniform sampler2D world : FILTER, repeat_disable;
void fragment() {
	lowp vec4 h = texture(hud, UV);
	vec3 c = mix(texture(world, UV).rgb, h.rgb, h.a);
	GRADE
	COLOR = vec4(c, 1.0);
}"""
const WORLD_ONLY := """shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D world : FILTER, repeat_disable;
void fragment() { COLOR = texture(world, UV); }"""
const GRADE_MARK := Color(1, 1, 1, 1.002)
const WORLD := """shader_type canvas_item;
render_mode blend_disabled;
void fragment() {
	vec3 c = COLOR.rgb;
	GRADE
	COLOR = vec4(c, 1.0);
}"""

const VIGNETTE_VALUES: Array[StringName] = [&"light_cutouts", &"zoom", &"color_conversion", &"vignette_alpha", &"light_cutout_offset", &"light_cutout_scale", &"aspect_ratio", &"brightness_bias", &"brightness_bands"]

const GAME_CURVE := "3c3eba9f69b53f33" # checksum of the contrast, offsets and colours that CUBIC was fitted to
const CUBIC := "c = clamp(((vec3(-0.41001, 0.17108, 1.23709) * c + vec3(0.47852, -0.28583, -1.80251)) * c + vec3(0.94216, 1.12668, 1.59859)) * c - vec3(0.01146, 0.01849, 0.04441), 0.0, 1.0);"

var _once := OS.get_environment("DK_GRADE") == "2" # colours in the last draw only, without PortGrade
var _shader := Shader.new()
var _world_shader := Shader.new()
var _dark_shader := Shader.new()
var _darkens := OS.get_environment("DK_DARK") != "0"
var _grades := {} # the rectangle that shows the HUD -> the viewport with the world in its final colours
var _direct := {} # the rectangle that shows the HUD -> [its canvas, transform] of all that is drawn straight onto the last picture
var _direct_shader := Shader.new()
var _can_direct := false
var _readers: Array = [] # parts of the HUD that read the picture behind them: while one is seen the HUD has its own picture
var _env: Environment
var _graded := false # our draw does the colour adjustment
var on := true # tests switch it at run time
var _views := {} # the rectangle that shows the HUD -> the world's own material while both are drawn as one

func _ready() -> void:
	if OS.get_environment("DK_COMBINE") == "0": return
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000
	_shader.code = BOTH
	get_node("/root/PortNodes").tell(_on_node_added, ["CanvasItem", "CanvasLayer"])

## Godot's own steps as one formula: its way to linear colours and back makes dark ones darker (d, at most 0.35 of 255 off), contrast around 0.5, then a gradient of 4 points in a picture 64 pixels wide, read between pixel centres.
func _find_grade() -> void:
	_env = get_tree().root.find_world_3d().environment
	if _env == null or OS.get_environment("DK_GRADE") == "0": return
	var picture := _env.adjustment_color_correction as GradientTexture2D
	if not _env.adjustment_enabled or _env.background_mode != Environment.BG_CANVAS or _env.background_canvas_max_layer != 0 or _env.glow_enabled \
			or _env.fog_enabled or _env.tonemap_mode != Environment.TONE_MAPPER_LINEAR or _env.tonemap_exposure != 1.0 or picture == null \
			or picture.fill != GradientTexture2D.FILL_LINEAR or picture.fill_from != Vector2.ZERO or picture.fill_to != Vector2.RIGHT \
			or _env.adjustment_brightness != 1.0 or _env.adjustment_saturation != 1.0: return
	var g := picture.gradient
	if g.get_point_count() != 4 or g.interpolation_mode != Gradient.GRADIENT_INTERPOLATE_LINEAR or g.offsets[0] != 0.0 or g.offsets[3] != 1.0: return
	var steps := [] # how steep the curve is between two points
	for i in 3:
		var d: Color = (g.colors[i + 1] - g.colors[i]) / (g.offsets[i + 1] - g.offsets[i])
		steps.append(Vector3(d.r, d.g, d.b))
	var w := float(picture.width); var k := _env.adjustment_contrast * w / (w - 1.0)
	var add := ((0.5 - 0.5 * _env.adjustment_contrast) * w - 0.5) / (w - 1.0)
	var first := Vector3(g.colors[0].r, g.colors[0].g, g.colors[0].b)
	var grade := "vec3 d = max(vec3(0.254) - c, 0.0); c = max(c - d * d * 0.505, 0.0); c = c * %.6f + %.6f; c = %s + c * %s + max(c - %.6f, 0.0) * %s + max(c - %.6f, 0.0) * %s;" % [
		k, add, _vec(first), _vec(steps[0]), g.offsets[1], _vec(steps[1] - steps[0]), g.offsets[2], _vec(steps[2] - steps[1])]
	if OS.get_environment("DK_GRADE") != "long" and ("%.3f" % _env.adjustment_contrast + str(g.offsets) + str(g.colors)).sha256_text().left(16) == GAME_CURVE:
		grade = CUBIC # the curve this game has: the same within 3 of 255, for half the work
	_world_shader.code = WORLD.replace("GRADE", grade)
	_dark_shader.code = _dark().replace("GRADE", grade)
	var smooth: bool = get_tree().root.canvas_item_default_texture_filter in [Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR, Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS]
	_shader.code = (BOTH_ONCE if _once else BOTH_GRADED).replace("GRADE", grade).replace("FILTER", "filter_linear" if smooth else "filter_nearest")
	_direct_shader.code = WORLD_ONLY.replace("FILTER", "filter_linear" if smooth else "filter_nearest")
	_can_direct = grade == CUBIC and not _once and OS.get_environment("DK_HUD_GRADE") == "1" and OS.get_environment("DK_DIRECT") != "0"
	print("PortCombine: colours ", "short" if grade == CUBIC else "long")
	_graded = true

## For PortEffects: the shaders put together here, so that they can be prepared before a game.
func port_shaders() -> Array:
	if OS.get_environment("DK_COMBINE") == "0": return []
	var out := [WORLD.replace("GRADE", CUBIC), _dark().replace("GRADE", CUBIC)]
	for f in ["filter_linear", "filter_nearest"]: out.append_array([BOTH_GRADED.replace("GRADE", CUBIC).replace("FILTER", f), WORLD_ONLY.replace("FILTER", f)])
	return out

static func _dark() -> String: return FileAccess.get_file_as_string("res://port_stubs/dark.txt")

static func _vec(v: Vector3) -> String: return "vec3(%.6f, %.6f, %.6f)" % [v.x, v.y, v.z]

## A small viewport that shows the finished world in its final colours. As "parent" of the world's viewport it is drawn after it.
func _grade(hud: TextureRect, world: TextureRect) -> SubViewport:
	if is_instance_valid(_grades.get(hud)): return _grades[hud]
	var from: SubViewport = world.get_node("SubViewport")
	var view := SubViewport.new()
	view.name = "PortGrade"
	view.disable_3d = true
	view.size = from.size
	view.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var picture := TextureRect.new()
	picture.texture = from.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.material = ShaderMaterial.new()
	picture.material.shader = _world_shader
	view.add_child(picture)
	hud.get_parent().add_child.call_deferred(view)
	view.ready.connect(func(): RenderingServer.viewport_set_parent_viewport(from.get_viewport_rid(), view.get_viewport_rid()))
	_grades[hud] = view
	return view

func _keep_grade(hud: TextureRect, world: TextureRect, single: bool) -> void:
	var view: SubViewport = _grades[hud]; var from: SubViewport = world.get_node("SubViewport")
	if view.size != from.size: view.size = from.size
	var still: bool = single and GameWorld.paused and _covered(hud)
	if still != view.has_meta("still"):
		if still:
			view.set_meta("still", from.render_target_update_mode)
			from.render_target_update_mode = SubViewport.UPDATE_DISABLED
		else:
			from.render_target_update_mode = view.get_meta("still")
			view.remove_meta("still")
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if single and not still else SubViewport.UPDATE_DISABLED

## Darkens the deep mine in our own step while the game's layer would, and hides that layer from the drawing only: the game reads and sets its
## "visible" as before.
func _darken(hud: TextureRect, world: TextureRect, single: bool) -> void:
	var vignette: ColorRect = world.get_node_or_null("SubViewport/VignetteLayer/Vignette")
	if vignette == null: return
	var from: ShaderMaterial = vignette.material
	var yes: bool = single and _darkens and vignette.is_visible_in_tree() and vignette.modulate == Color.WHITE and vignette.self_modulate == Color.WHITE and vignette.color.a == 1.0 \
		and from != null and from.get_shader_parameter(&"nmb_of_targets") == 1
	var material: ShaderMaterial = _grades[hud].get_child(0).material
	RenderingServer.canvas_item_set_visible(vignette.get_canvas_item(), vignette.visible and not yes)
	var shader := _dark_shader if yes else _world_shader
	if material.shader != shader: material.shader = shader
	if not yes: return
	for value in VIGNETTE_VALUES:
		var now: Variant = from.get_shader_parameter(value)
		if now != null: material.set_shader_parameter(value, now)
	material.set_shader_parameter(&"center", from.get_shader_parameter(&"target_center_offsets_and_strengths")[0])
	material.set_shader_parameter(&"base", Vector3(vignette.color.r, vignette.color.g, vignette.color.b))

## The upgrades screen hides the world but for a narrow edge.
func _covered(hud: TextureRect) -> bool:
	var box := hud.get_node_or_null("SubViewport/PlayerCanvas/AreaLimiter/TechtreeContainer")
	return box != null and box.is_visible_in_tree() and box.get_child_count() > 0 and box.get_child(0).visible and box.get_child(0).modulate.a == 1.0 \
		and not box.get_child(0).get("asleep") # PortTree.gd keeps the menu there between two openings

## The canvases of the HUD with their transforms, or nothing if a part of it cannot be drawn over the world: one that reads the picture behind it.
func _hud_canvases(view: SubViewport) -> Array:
	if view.canvas_item_default_texture_filter > Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR: return []
	var all := [[view.find_world_2d().canvas, view, 0]]
	for layer: CanvasLayer in view.find_children("*", "CanvasLayer", true, false):
		if layer.get_viewport() == view and layer.custom_viewport == null: all.append([layer.get_canvas(), layer, layer.layer])
	for item in view.find_children("*", "CanvasItem", true, false):
		if _reads_screen(item) and not _readers.has(item): _readers.append(item)
		_keep_filter(item, view)
	return all

func _set_direct(hud: TextureRect, wanted: bool) -> void:
	var view: SubViewport = hud.get_node("SubViewport"); var root := get_tree().root.get_viewport_rid()
	if wanted == _direct.has(hud): return
	if wanted:
		var all := _hud_canvases(view)
		if all.is_empty():
			_can_direct = false
			return
		var above := hud.get_canvas_layer_node(); var layer := above.layer if above else 0
		for c in all:
			RenderingServer.viewport_attach_canvas(root, c[0])
			RenderingServer.viewport_set_canvas_stacking(root, c[0], layer, 1000 + c[2])
			RenderingServer.canvas_set_modulate(c[0], GRADE_MARK)
		_direct[hud] = all
		view.set_meta("port_mode", view.render_target_update_mode)
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_place(hud)
	else:
		for c in _direct[hud]:
			RenderingServer.viewport_remove_canvas(root, c[0])
			RenderingServer.canvas_set_modulate(c[0], Color.WHITE)
		_direct.erase(hud)
		view.render_target_update_mode = view.get_meta("port_mode")

func _place(hud: TextureRect) -> void:
	var root := get_tree().root.get_viewport_rid()
	for c in _direct[hud]: RenderingServer.viewport_set_canvas_transform(root, c[0], c[1].canvas_transform if c[1] is Viewport else c[1].get_final_transform())

func _reads_screen(node: Node) -> bool:
	return node is CanvasItem and node.material is ShaderMaterial and node.material.shader != null \
		and (node.material.shader.code.contains("hint_screen_texture") or node.material.shader.code.contains("SCREEN_TEXTURE"))

## An item that leaves its texture filter to the viewport would get the last picture's (hard pixels) and not the HUD's (smooth).
func _keep_filter(item: CanvasItem, view: SubViewport) -> void:
	if item.texture_filter == CanvasItem.TEXTURE_FILTER_PARENT_NODE and (item.top_level or not item.get_parent() is CanvasItem):
		item.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if view.canvas_item_default_texture_filter == Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR else CanvasItem.TEXTURE_FILTER_NEAREST

func _on_node_added(node: Node) -> void:
	if node is CanvasItem and not _direct.is_empty() and (node.top_level or not node.get_parent() is CanvasItem):
		for hud in _direct:
			if is_instance_valid(hud) and hud.is_ancestor_of(node): _keep_filter(node, hud.get_node("SubViewport"))
	if _can_direct and (node is CanvasLayer or _reads_screen(node)):
		for hud in _direct.keys():
			if is_instance_valid(hud) and hud.is_ancestor_of(node):
				if not node is CanvasLayer: _readers.append(node)
				_set_direct(hud, false) # taken up again in the next frame, with the new layer
	if node.name != &"UISubviewportRect" or not node is TextureRect or _views.has(node): return
	_views[node] = null
	node.draw.connect(_on_hud_drawn.bind(node))

## The rectangle keeps its texture and size, which the game reads, but draws nothing itself.
func _on_hud_drawn(hud: TextureRect) -> void:
	if _views.get(hud): RenderingServer.canvas_item_clear(hud.get_canvas_item())

func _process(_delta: float) -> void:
	if _env == null: _find_grade()
	var ours := true # nothing on the screen needs Godot's colour adjustment
	for hud in _views.keys():
		if not is_instance_valid(hud):
			_views.erase(hud); _grades.erase(hud); _direct.erase(hud)
			continue
		if not hud.is_inside_tree(): continue
		var world: TextureRect = hud.get_node("../SubViewportContainer")
		var single: bool = on and not Keepers.isSplitScreen and hud.visible and world.visible and hud.texture != null \
			and hud.get_rect() == world.get_rect() and hud.modulate == Color.WHITE and hud.self_modulate == Color.WHITE
		if not single and world.is_visible_in_tree(): ours = false
		if _grades.has(hud):
			_keep_grade(hud, world, single)
			_darken(hud, world, single)
		if _can_direct and _graded and _views[hud] != null:
			_readers = _readers.filter(func(n): return is_instance_valid(n))
			var direct: bool = single and not _readers.any(func(n): return n.is_visible_in_tree())
			if direct != _direct.has(hud):
				_set_direct(hud, direct)
				if single: world.material.shader = _direct_shader if _direct.has(hud) else _shader
			elif direct: _place(hud)
		if single == (_views[hud] != null): continue
		if single:
			var both := ShaderMaterial.new()
			both.shader = _shader
			both.set_shader_parameter("hud", hud.texture)
			if _graded: both.set_shader_parameter("world", _grade(hud, world).get_texture() if not _once else world.get_node("SubViewport").get_texture())
			_views[hud] = world.material
			world.material = both
		else:
			world.material = _views[hud]
			_views[hud] = null
		hud.get_node("../SplitGlow").visible = not single
		hud.queue_redraw()
	if _graded:
		var mode := Environment.BG_CLEAR_COLOR if ours else Environment.BG_CANVAS
		if _env.background_mode != mode: _env.background_mode = mode
