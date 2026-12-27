extends Node
## Draws the dust of a broken tile and the specks of the keeper's drill without a particle system. Those touch nothing, so where each piece
## is follows from its age alone: one mesh that never changes and a short vertex shader do it, and the processor only sends the age. All
## values (amount, speeds, colours, pictures) are read from the game's own nodes when they start. DK_SPECKS=0 turns it off.
const MOST := 64 # pieces in one mesh
const CODE := """shader_type canvas_item;
uniform float age;
uniform float number;
uniform float seed;
uniform float life;
uniform float life_random;
uniform float late; // the last piece starts this much later
uniform float spread;
uniform vec2 speed;
uniform vec2 turn;
uniform vec2 gravity; // in the node's own axes
uniform vec2 box;
uniform vec2 size;
uniform vec2 frames = vec2(1.0);
uniform float frame_random;
uniform float frame_speed;
uniform float by_age; // 1: the colours run over the life of a piece, 0: each piece has one of them
uniform sampler2D colors : repeat_disable;
uniform sampler2D sizes : repeat_disable;
varying flat lowp vec4 tint;
highp float rnd(highp float i, highp float k) { return fract(sin(mod(i * 12.9898 + k * 78.233 + seed, 6.2831853) + i * 0.37) * 4375.5453); }
void vertex() {
	highp float i = floor(VERTEX.x + 0.5);
	float t = age - late * i / number;
	float lasts = life * (1.0 - life_random * rnd(i, 1.0));
	float part = t / lasts;
	vec2 corner = UV - 0.5;
	if (i >= number || t < 0.0 || part >= 1.0) { VERTEX = vec2(0.0); tint = vec4(0.0); }
	else {
		float way = spread * (rnd(i, 2.0) * 2.0 - 1.0);
		float a = 6.2831853 * rnd(i, 4.0) + mix(turn.x, turn.y, rnd(i, 5.0)) * t;
		float s = textureLod(sizes, vec2(part, 0.5), 0.0).r;
		vec2 p = corner * size / frames * s;
		VERTEX = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p + box * (vec2(rnd(i, 6.0), rnd(i, 7.0)) * 2.0 - 1.0)
			+ vec2(cos(way), sin(way)) * mix(speed.x, speed.y, rnd(i, 3.0)) * t + gravity * 0.5 * t * t;
		tint = textureLod(colors, vec2(mix(rnd(i, 8.0), part, by_age), 0.5), 0.0);
	}
	float f = min(floor((frame_random * rnd(i, 9.0) + frame_speed * part) * frames.x * frames.y), frames.x * frames.y - 1.0);
	UV = (UV + vec2(mod(f, frames.x), floor(f / frames.x))) / frames;
}
void fragment() { COLOR *= tint; }"""
var on := OS.get_environment("DK_SPECKS") != "0"
var _mesh: ArrayMesh
var _shader: Shader
var _white: GradientTexture1D
var _free := {} # parent -> pieces that can be used again
var _busy := [] # [MeshInstance2D, age, how fast time runs, when all is over]
var _drills := [] # GPUParticles2D of the keepers
var _textures := {} # gradient or curve -> its texture
var drawn := 0

func _ready() -> void:
	process_priority = 800 # after the keepers have moved
	get_tree().node_added.connect(_on_node_added)

func _on_node_added(node: Node) -> void:
	if node is CPUParticles2D and node.get_script() and node.get_script().resource_path == "res://content/map/tile/TileBreakParticles.gd": node.ready.connect(_dust.bind(node), CONNECT_ONE_SHOT)
	elif node is GPUParticles2D and node.name == &"DrillHitParticles": _drills.append(node)

func _process(delta: float) -> void:
	for i in range(_busy.size() - 1, -1, -1):
		var b: Array = _busy[i]
		if not is_instance_valid(b[0]): _busy.remove_at(i)
		else:
			b[1] += delta * b[2]
			if b[1] >= b[3]:
				b[0].hide()
				_free.get_or_add(b[0].get_parent(), []).append(b[0])
				_busy.remove_at(i)
			else: b[0].material.set_shader_parameter("age", b[1])
	for i in range(_drills.size() - 1, -1, -1):
		var d = _drills[i]
		if not is_instance_valid(d): _drills.remove_at(i)
		elif on and d.emitting and d.is_visible_in_tree(): _specks(d)
	for p in _free.keys(): if not is_instance_valid(p): _free.erase(p)

func _dust(n: CPUParticles2D) -> void:
	if not on or not n.is_inside_tree() or n.amount > MOST or not n.material is CanvasItemMaterial or n.material.blend_mode != CanvasItemMaterial.BLEND_MODE_MIX: return
	var at := n.global_transform
	_start(n, n.get_parent(), at, {number = float(n.amount), life = n.lifetime, life_random = n.lifetime_randomness, late = n.lifetime * (1.0 - n.explosiveness), spread = deg_to_rad(n.spread),
		speed = Vector2(n.initial_velocity_min, n.initial_velocity_max), turn = Vector2(deg_to_rad(n.angular_velocity_min), deg_to_rad(n.angular_velocity_max)), gravity = n.gravity.rotated(-at.get_rotation()),
		box = n.emission_rect_extents, size = n.texture.get_size(), frames = Vector2(n.material.particles_anim_h_frames, n.material.particles_anim_v_frames), frame_random = n.anim_offset_max, frame_speed = n.anim_speed_max,
		by_age = 0.0, colors = _texture(n.color_initial_ramp), sizes = _texture(n.scale_amount_curve)}, n.speed_scale)
	n.hide()
	n.queue_free() # its pieces of dirt are on their way already

func _specks(n: GPUParticles2D) -> void:
	var m := n.process_material as ParticleProcessMaterial
	if m == null or n.amount > MOST or n.get_viewport() == null: return
	n.emitting = false # it stays as it is for the game, but the graphics chip has nothing to do for it
	var at := n.global_transform
	var parent: Node = n.owner.get_parent() if n.owner else n.get_parent() # the specks stay where they are when the keeper moves on
	_start(n, parent, at, {number = float(n.amount), life = n.lifetime, life_random = m.lifetime_randomness, late = n.lifetime * (1.0 - n.explosiveness), spread = deg_to_rad(m.spread),
		speed = Vector2(m.initial_velocity_min, m.initial_velocity_max), turn = Vector2(deg_to_rad(m.angular_velocity_min), deg_to_rad(m.angular_velocity_max)), gravity = Vector2(m.gravity.x, m.gravity.y).rotated(-at.get_rotation()),
		box = Vector2.ZERO, size = n.texture.get_size(), frames = Vector2.ONE, frame_random = 0.0, frame_speed = 0.0, by_age = 1.0, colors = m.color_ramp if m.color_ramp else _texture(null), sizes = _texture(null)}, n.speed_scale)

func _start(from: CanvasItem, parent: Node, at: Transform2D, values: Dictionary, fast: float) -> void:
	if _mesh == null: _make()
	var l: Array = _free.get_or_add(parent, [])
	var it: MeshInstance2D
	while it == null and not l.is_empty():
		it = l.pop_back()
		if not is_instance_valid(it): it = null
	if it == null:
		it = MeshInstance2D.new()
		it.name = "PortSpecks"
		it.mesh = _mesh
		it.material = ShaderMaterial.new()
		it.material.shader = _shader
		parent.add_child(it)
	var z := from.z_index # the same height as the game's own node
	var p := from
	while p.z_as_relative and p.get_parent() is CanvasItem:
		p = p.get_parent()
		z += p.z_index
	it.z_as_relative = false
	it.z_index = clampi(z, RenderingServer.CANVAS_ITEM_Z_MIN, RenderingServer.CANVAS_ITEM_Z_MAX)
	it.texture = from.texture
	it.texture_filter = from.texture_filter
	it.light_mask = from.light_mask
	var tint := from.modulate * from.self_modulate
	p = from
	while p.get_parent() is CanvasItem and p.get_parent() != parent:
		p = p.get_parent()
		tint *= p.modulate
	it.modulate = tint
	it.global_transform = at
	values.age = 0.0
	values.seed = randf() * 6.0
	for k in values: it.material.set_shader_parameter(k, values[k])
	it.show()
	_busy.append([it, 0.0, fast, values.life + values.late])
	drawn += 1

func _texture(from: Resource) -> Texture2D:
	if from == null:
		if _white == null:
			_white = GradientTexture1D.new()
			_white.width = 2
			_white.gradient = Gradient.new()
			_white.gradient.colors = PackedColorArray([Color.WHITE, Color.WHITE])
		return _white
	if not _textures.has(from):
		var t
		if from is Gradient:
			t = GradientTexture1D.new()
			t.gradient = from
		else:
			t = CurveTexture.new()
			t.curve = from
		_textures[from] = t
	return _textures[from]

func _make() -> void:
	var points := PackedVector2Array()
	var corners := PackedVector2Array()
	var order := PackedInt32Array()
	for i in MOST:
		for c in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			points.append(Vector2(i, 0))
			corners.append(c)
		for o in [0, 1, 2, 0, 2, 3]: order.append(i * 4 + o)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = points
	a[Mesh.ARRAY_TEX_UV] = corners
	a[Mesh.ARRAY_INDEX] = order
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_mesh.custom_aabb = AABB(Vector3(-120, -120, -1), Vector3(240, 240, 2)) # how far a piece can get, so that it is not left out at the edge
	_shader = Shader.new()
	_shader.code = CODE

## For PortEffects: the shaders made here, so that they can be prepared before a game.
func port_shaders() -> Array: return [CODE]
