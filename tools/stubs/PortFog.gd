extends Node
## Draws the fog banks cheaply. The game's shader works out pixel grid, movement and fading edges anew for every pixel. Here _lighter() takes that shader from
## the player's own copy and moves what changes slowly to the corners of a mesh that is fine where the edges fade; a pixel only reads the two moving clouds.
## Left out: the rounding to whole texture pixels. If the shader is not built as expected, the game's own stays. DK_FOG=0 turns this off.
const PATH := "res://content/weather/fog/mist.gdshader"
var on := OS.get_environment("DK_FOG") != "0": # tests switch it at run time
	set(value):
		on = value
		for f in _banks: if is_instance_valid(f[0]): _dress(f)
var _banks := [] # [node, the game's material, ours]
var _shader: Shader
var _mesh: ArrayMesh

func _ready() -> void:
	if on: get_tree().node_added.connect(_on_node_added)

func _on_node_added(node: Node) -> void:
	if node is Sprite2D and node.material is ShaderMaterial and node.material.shader and node.material.shader.resource_path == PATH:
		_take.call_deferred(node) # the game sets speed and direction right after adding it

func _take(node: Sprite2D) -> void:
	if not is_instance_valid(node) or _banks.any(func(f): return is_instance_valid(f[0]) and f[0] == node): return
	var own := node.material as ShaderMaterial
	if own == null or own.get_shader_parameter("palette") != null or node.region_enabled or node.hframes * node.vframes != 1: return
	if _shader == null:
		_shader = Shader.new()
		_shader.code = _lighter(own.shader.code)
		_mesh = _grid()
		if _shader.code == "": print("[fog] unknown shader, left as it is")
	if _shader.code == "": return
	_banks = _banks.filter(func(f): return is_instance_valid(f[0]))
	var ours := ShaderMaterial.new()
	ours.shader = _shader
	var bank := [node, own, ours]
	_banks.append(bank)
	node.draw.connect(_draw_bank.bind(bank))
	_dress(bank)

func _dress(f: Array) -> void:
	for k in ["speed", "fade", "direction"]:
		var v = f[1].get_shader_parameter(k)
		if v != null: f[2].set_shader_parameter(k, v)
	f[0].material = f[2] if on else f[1]
	f[0].queue_redraw()

func _draw_bank(f: Array) -> void:
	if not on or f[0].texture == null: return
	var item: RID = f[0].get_canvas_item()
	var box: Rect2 = f[0].get_rect()
	RenderingServer.canvas_item_clear(item)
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

## For PortEffects: the shaders made here, so that they can be prepared before a game.
func port_shaders() -> Array: return [_lighter(load(PATH).code)].filter(func(c): return c != "") if on else []
