extends Node
## Draws the fog banks cheaply. The game's shader works out colour, pixel grid and the fading edges anew for every pixel.
## Here the edges come from the corners of a mesh that is fine where they fade, and a pixel only reads the two moving clouds.
## _lighter() makes that from the player's own shader; only the rounding to whole texture pixels is left out. DK_FOG=0 turns it off.
## The dust in the fog starts 20 seconds old: 600 steps for each bank within one picture, 0.2 s on a Mali-G31. Here its first second runs that much
## faster instead, while the fog, which takes 10 seconds to appear, cannot be seen yet.
## While PortSky.gd shows finished pictures of the sky, both banks are worked out at half the size, one in red and one in green, and laid over
## the pictures in the same draw as these (DK_FOG_ONE=0 = each bank by itself).
const EARLY := 0.8
const PATH := "res://content/weather/fog/mist.gdshader"
const ALL_IN_ONE := """shader_type canvas_item;
uniform sampler2D front : filter_nearest, repeat_disable; // the layers between the two banks; their colours are already weakened by their transparency
uniform sampler2D fog : filter_linear, repeat_disable;
uniform vec3 far_colour;
uniform vec3 near_colour;
void fragment() {
	lowp vec4 back = texture(TEXTURE, UV);
	lowp vec4 f = texture(front, UV);
	lowp vec2 a = texture(fog, UV).rg;
	COLOR = vec4(mix(mix(back.rgb, far_colour, a.r) * (1.0 - f.a) + f.rgb, near_colour, a.g), back.a);
}"""
var one := OS.get_environment("DK_FOG_ONE") != "0"
var on := OS.get_environment("DK_FOG") != "0": # tests switch it at run time
	set(value):
		on = value
		for f in _banks: if is_instance_valid(f[0]): _dress(f)
var _banks := [] # [node, the game's material, ours, ours for one colour channel, is it part of the sky's picture now?]
var _shader: Shader
var _channels: Array[Shader] = []
var _one_shader: Shader
var _mesh: ArrayMesh

func _ready() -> void:
	if on: get_node("/root/PortNodes").tell(_on_node_added, ["Sprite2D", "GPUParticles2D"])

func _is_bank(node: Node) -> bool:
	return node is Sprite2D and node.material is ShaderMaterial and node.material.shader and node.material.shader.resource_path == PATH

func _age_slowly(dust: GPUParticles2D) -> void:
	var usual := dust.speed_scale
	dust.speed_scale = usual * (1.0 + dust.preprocess / EARLY)
	dust.preprocess = 0.0
	dust.create_tween().tween_callback(func(): dust.speed_scale = usual).set_delay(EARLY)

func _on_node_added(node: Node) -> void:
	if node is GPUParticles2D and node.preprocess > 1.0 and _is_bank(node.get_parent()): _age_slowly(node)
	if _is_bank(node):
		_take.call_deferred(node) # the game sets speed and direction right after adding it

static func _channel(code: String, c: String) -> String:
	return code.insert(code.rfind("}"), "\tmediump float v = clamp(COLOR.a, 0.0, 1.0);\n\tCOLOR = vec4(%s, 0.0, 1.0);\n" % c).replace("shader_type canvas_item;", "shader_type canvas_item;\nrender_mode blend_add, unshaded;")

## For PortEffects: the shaders put together here, so that they can be prepared before a game.
func port_shaders() -> Array:
	var code := _lighter(load(PATH).code)
	return [code, _channel(code, "v, 0.0"), _channel(code, "0.0, v"), ALL_IN_ONE] if code != "" else []

func _make_shaders() -> void:
	if _shader: return
	_shader = Shader.new()
	_shader.code = _lighter(load(PATH).code)
	if _shader.code == "":
		print("[fog] unknown shader, left as it is")
		return
	for c in ["v, 0.0", "0.0, v"]:
		var s := Shader.new()
		s.code = _channel(_shader.code, c)
		_channels.append(s)
	_one_shader = Shader.new()
	_one_shader.code = ALL_IN_ONE
	_mesh = _grid()

## For PortWarm.
func port_warm() -> Array:
	if not on: return []
	_make_shaders()
	if _shader.code == "": return []
	return [[_shader, _mesh], [_channels[0], _mesh], [_channels[1], _mesh], [_one_shader, null]]

func _take(node: Sprite2D) -> void:
	if not is_instance_valid(node) or _banks.any(func(f): return is_instance_valid(f[0]) and f[0] == node): return
	var own := node.material as ShaderMaterial
	if own == null or own.get_shader_parameter("palette") != null or node.region_enabled or node.hframes * node.vframes != 1: return
	_make_shaders()
	if _shader.code == "": return
	_banks = _banks.filter(func(f): return is_instance_valid(f[0]))
	var ours := ShaderMaterial.new()
	ours.shader = _shader
	var bank := [node, own, ours, ShaderMaterial.new(), false]
	_banks.append(bank)
	node.draw.connect(_draw_bank.bind(bank))
	_dress(bank)

func _dress(f: Array) -> void:
	for k in ["speed", "fade", "direction"]:
		var v = f[1].get_shader_parameter(k)
		if v != null:
			f[2].set_shader_parameter(k, v)
			f[3].set_shader_parameter(k, v)
	f[0].material = f[2] if on else f[1]
	f[0].queue_redraw()

func _draw_bank(f: Array) -> void:
	if not on or f[0].texture == null: return
	var item: RID = f[0].get_canvas_item()
	var box: Rect2 = f[0].get_rect()
	RenderingServer.canvas_item_clear(item)
	if f[4]: return
	RenderingServer.canvas_item_add_mesh(item, _mesh.get_rid(), Transform2D(0.0, box.size, 0.0, box.position), Color.WHITE, f[0].texture.get_rid())

## The bank in this slot's layer, if nothing else is painted there but the dust that belongs to it.
func bank_of(layer: Node) -> Array:
	var found := []
	for slot in layer.get_children():
		for c in slot.get_children():
			if not c is CanvasItem or c.get_class() == "Node2D" and not c.get_children().any(func(n): return n is CanvasItem): continue # paints nothing, such as the weather's own node
			if not found.is_empty(): return []
			for f in _banks: if is_instance_valid(f[0]) and f[0] == c and c.visible and c.texture and slot.modulate == Color.WHITE: found = f
			if found.is_empty(): return []
	return found

func set_apart(f: Array, apart: bool) -> void:
	if f.is_empty() or f[4] == apart: return
	f[4] = apart
	if is_instance_valid(f[0]): _draw_bank(f)

## Prepares the picture of both banks for this frame.
func paint(item: RID, f: Array, channel: int, to_pixels: Transform2D) -> void:
	f[3].shader = _channels[channel]
	var box: Rect2 = f[0].get_rect()
	RenderingServer.canvas_item_clear(item)
	RenderingServer.canvas_item_set_material(item, f[3].get_rid())
	RenderingServer.canvas_item_set_default_texture_filter(item, RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_LINEAR)
	RenderingServer.canvas_item_set_default_texture_repeat(item, RenderingServer.CANVAS_ITEM_TEXTURE_REPEAT_ENABLED)
	RenderingServer.canvas_item_set_transform(item, to_pixels * f[0].global_transform)
	RenderingServer.canvas_item_set_modulate(item, f[0].modulate * f[0].self_modulate)
	RenderingServer.canvas_item_add_mesh(item, _mesh.get_rid(), Transform2D(0.0, box.size, 0.0, box.position), Color.WHITE, f[0].texture.get_rid())

## The same shader with less work for a pixel, or "" when it is not built as expected.
static func _lighter(code: String) -> String:
	var parts := code.split("void fragment()")
	if parts.size() != 2: return ""
	var corner := "\tport_edge = 1.0;\n"; var pixel := ""; var clouds := 0; var edges := 0
	for raw in parts[1].substr(parts[1].find("{") + 1, parts[1].rfind("}") - parts[1].find("{") - 1).split("\n"):
		var line := raw.get_slice("//", 0).strip_edges()
		if line == "": continue
		if line.contains("smoothstep("): # a fading edge
			corner += "\tport_edge *= %s\n" % line.get_slice("*=", 1); edges += 1
		elif line.contains("texture(TEXTURE, uv)"): # one of the clouds, at the place reached so far
			clouds += 1
			corner += "\tport_place%d = uv - floor(uv - UV);\n" % clouds # stays small, however long the game runs
			pixel += "\t%s\n" % line.replace("texture(TEXTURE, uv)", "texture(TEXTURE, port_place%d)" % clouds)
		elif line.contains("texture("): pixel += "\tmediump %s= vec4(1.0);\n" % line.get_slice("=", 0) # the palette, which the fog does not use (see _take)
		elif line.contains("TIME") or line.begins_with("float ") or line.begins_with("vec2 "): corner += "\t%s\n" % line
		elif line.contains("COLOR"): pixel += "\t%s\n\tCOLOR.a *= port_edge;\n" % line
		elif not (line.contains("TEXTURE_PIXEL_SIZE") or line.contains("floor(")): return "" # those two: the pixel grid
	if clouds != 2 or edges != 4 or not parts[0].contains("void vertex()"): return ""
	var head := parts[0].insert(parts[0].rfind("}"), corner)
	return head.replace("void vertex()", "varying highp vec2 port_place1;\nvarying highp vec2 port_place2;\nvarying mediump float port_edge;\nvoid vertex()") + "void fragment() {\n" + pixel + "}\n"

func _grid() -> ArrayMesh: # a unit square
	var xs := []; var ys := []
	for i in 7: xs.append(i / 60.0)
	for i in range(6, -1, -1): xs.append(1.0 - i / 60.0)
	for i in 21: ys.append(i / 20.0)
	var at := PackedVector2Array(); var index := PackedInt32Array()
	for y in ys: for x in xs: at.append(Vector2(x, y))
	var w := xs.size()
	for j in ys.size() - 1:
		for i in w - 1:
			var k := j * w + i
			index.append_array([k, k + 1, k + w, k + 1, k + w + 1, k + w])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = at
	arrays[Mesh.ARRAY_TEX_UV] = at
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
