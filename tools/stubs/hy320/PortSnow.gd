extends Node
## Draws the snow without a particle system. The game moves two clouds of 4000 flakes on the graphics chip and draws each as a square of
## its own; here a flake is a single point, and a vertex shader finds its place from its age alone. Amount, speeds, sizes, wind, colour and
## the height at which flakes land come from the player's own snow_new.gdshader (tools/hy320.py). What is not the same: the slow swirl of the air, which the
## game reads from a noise picture at every step, is an average with a sway per flake here. DK_SNOW=0 turns it off.
## Godot 4.3 cannot set the size of a point in 2D by itself: without memtrim.so (DK_POINTS=1, see lighter.c) the game's own snow stays.
const PATH := "res://content/weather/snow/snow_new.gdshader"
const SHARE := 0.8 # of the flakes: in the game, too, not all that are counted can be seen (matched by counting bright pixels)
var on := OS.get_environment("DK_SNOW") != "0" and OS.get_environment("DK_POINTS") == "1": # tests switch it at run time
	set(value):
		on = value
		for c in _clouds: if is_instance_valid(c.node): _dress(c)
var _shader: Shader
var _meshes := {} # number of points -> mesh
var _clouds := []

class Cloud:
	var node: GPUParticles2D
	var material := ShaderMaterial.new()
	var own: Material # the game's
	var clock := 0.0
	var way := PackedFloat32Array()
	var since := 0.0
	var mesh: ArrayMesh
	var width := 1280.0

func _ready() -> void:
	if not on: return
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000 # after the camera
	get_node("/root/PortNodes").tell(_on_node_added, ["GPUParticles2D"])

func _on_node_added(node: Node) -> void:
	if node is GPUParticles2D and node.amount > 1000 and not _clouds.any(func(c): return c.node == node): node.ready.connect(_take.bind(node), CONNECT_ONE_SHOT | CONNECT_DEFERRED)

func _make_shader() -> void:
	if _shader: return
	_shader = Shader.new()
	_shader.code = _code()

## For PortWarm.
func port_warm() -> Array:
	if not on: return []
	_make_shader()
	return [[_shader, _points(8)]]

func _take(node: GPUParticles2D) -> void:
	if not is_instance_valid(node): return
	var m := node.process_material as ShaderMaterial
	if m == null or m.shader == null or m.shader.resource_path != PATH: return
	_make_shader()
	var c := Cloud.new()
	c.node = node
	c.own = node.material if not node.has_meta("port_snow") else null # a copy of a cloud that is already ours
	node.set_meta("port_snow", true)
	c.material.shader = _shader
	c.way.resize(17)
	_clouds.append(c)
	node.draw.connect(_draw_cloud.bind(c))
	_step(c, 0.0)
	_dress(c)

func _dress(c: Cloud) -> void:
	c.node.material = c.material if on else c.own
	if on: c.node.set_meta(&"port_snow_drawn", true)
	else: c.node.remove_meta(&"port_snow_drawn")
	c.node.queue_redraw()

func _draw_cloud(c: Cloud) -> void:
	if not on or c.mesh == null: return
	var item := c.node.get_canvas_item()
	RenderingServer.canvas_item_clear(item) # the game's flakes; out of sight they are not moved either
	RenderingServer.canvas_item_add_mesh(item, c.mesh.get_rid())

func _process(delta: float) -> void:
	for i in range(_clouds.size() - 1, -1, -1):
		var c: Cloud = _clouds[i]
		if not is_instance_valid(c.node): _clouds.remove_at(i)
		elif c.node.is_inside_tree(): _step(c, delta * c.node.speed_scale if c.node.can_process() else 0.0)

func _step(c: Cloud, delta: float) -> void:
	var from := c.node.process_material as ShaderMaterial
	var wind: Vector3 = from.get_shader_parameter("wind")
	c.clock += delta
	c.way[0] += wind.x * delta
	c.since += delta
	while c.since >= 1.0:
		c.since -= 1.0
		for j in range(16, 0, -1): c.way[j] = c.way[j - 1]
	if not on or not c.node.is_visible_in_tree(): return
	var area: float = from.get_shader_parameter("spawn_area")
	var view := c.node.get_viewport()
	var to := view.get_canvas_transform()
	var full := Vector2(view.size)
	if view is SubViewport and view.size_2d_override.x > 0: full = Vector2(view.size_2d_override)
	var seen := to.affine_inverse() * Rect2(Vector2.ZERO, full)
	var width := area
	while width * 0.5 > seen.size.x + 8.0: width *= 0.5
	if c.mesh == null or width != c.width:
		c.width = width
		c.mesh = _points(ceili(c.node.amount * SHARE * width / area))
		c.node.queue_redraw()
	var m := c.material
	var veil: Array = c.node.get_meta(&"port_veil", [])
	if veil.is_empty() or not is_instance_valid(veil[0]): m.set_shader_parameter("veil_tint", Vector4.ZERO)
	else:
		var box: Rect2 = veil[0].get_global_transform() * Rect2(Vector2.ZERO, veil[0].size)
		m.set_shader_parameter("veil", veil[0].texture)
		m.set_shader_parameter("veil_box", Vector4(box.position.x, box.position.y, box.size.x, box.size.y))
		m.set_shader_parameter("veil_tint", Vector4(veil[1].r, veil[1].g, veil[1].b, veil[1].a))
	m.set_shader_parameter("clock", c.clock)
	m.set_shader_parameter("number", c.node.amount * SHARE)
	m.set_shader_parameter("width", area)
	m.set_shader_parameter("shown", width)
	m.set_shader_parameter("middle", seen.get_center().x)
	m.set_shader_parameter("life", c.node.lifetime)
	m.set_shader_parameter("size_all", from.get_shader_parameter("scale"))
	m.set_shader_parameter("fall", from.get_shader_parameter("gravity"))
	m.set_shader_parameter("top", c.node.global_position.y)
	m.set_shader_parameter("origin", c.node.global_position)
	m.set_shader_parameter("strength", absf(wind.x))
	m.set_shader_parameter("since", c.since)
	m.set_shader_parameter("way", c.way)
	m.set_shader_parameter("pixels", to.get_scale().x * view.size.x / full.x)

func _points(number: int) -> ArrayMesh:
	if _meshes.has(number): return _meshes[number]
	var all := PackedVector2Array()
	all.resize(number)
	for i in number: all[i] = Vector2(i, 0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = all
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, arrays)
	mesh.custom_aabb = AABB(Vector3(-700, -20, 0), Vector3(1400, 540, 1)) # where the flakes can be, seen from the node
	_meshes[number] = mesh
	return mesh

## For PortEffects: prepared before a game.
func port_shaders() -> Array: return [_code()]

static func _code() -> String: return FileAccess.get_file_as_string("res://port_stubs/snow.txt")
