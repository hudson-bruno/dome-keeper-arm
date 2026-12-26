extends Node
## The sparks of a drill and the pieces of dirt of a broken tile, without a physics body, a sprite and an animation for each of them. They only
## ever touch tiles and nothing touches them, so a piece is a few numbers here: it flies on its curve, a ray looks 0.1 s ahead for the next tile,
## and all pieces with the same picture are drawn by one node. Values and pictures come from the game's own scenes when they are first needed.
## port_stubs/PortBit.gd stands in for those scenes. DK_BITS=0 turns it off: the game's own scenes are used then.
const AHEAD := 0.1
const SCENES := {spark = "res://port_stubs/GameSpark.tscn", dirt = "res://port_stubs/GameDirt.tscn"}
var on := OS.get_environment("DK_BITS") != "0"
var taken := 0
var _kinds := {} # kind -> values read from the game's scene
var _drawers := {} # [parent, kind, picture] -> Drawer
var _query := PhysicsRayQueryParameters2D.new()

class Bit:
	var p: Vector2 # where it was at the start of this part of its way
	var v: Vector2
	var t := 0.0 # time since then
	var until := 0.0 # when this part ends
	var hit := false # it ends at a tile
	var normal: Vector2
	var rests := false
	var angle := 0.0
	var turn := 0.0
	var age := 0.0
	var life := 1.0
	var size := 1.0
	var color: Color
	var frame := 0

class Drawer extends Node2D:
	var kind: Dictionary
	var picture: Texture2D
	var bits: Array[Bit] = []
	func _draw() -> void:
		var s: Vector2 = picture.get_size() / Vector2(kind.frames, 1)
		var g: Vector2 = kind.gravity * 0.5
		var at := Rect2(-s / 2, s)
		for b in bits:
			var c := b.color
			var z := b.size
			var part := b.age / b.life
			if kind.spark:
				c *= kind.colors.sample(part)
				z *= 1.0 - 0.5 * part
			else: c.a *= clampf((b.life - b.age) / 0.2, 0.0, 1.0)
			draw_set_transform(b.p if b.rests else b.p + (b.v + g * b.t) * b.t, b.angle, Vector2(z, z))
			draw_texture_rect_region(picture, at, Rect2(s.x * b.frame, 0, s.x, s.y), c)

func make(kind: StringName) -> Node: return load(SCENES[kind]).instantiate()

func _values(kind: StringName) -> Dictionary:
	if _kinds.has(kind): return _kinds[kind]
	var n: RigidBody2D = make(kind)
	var sprite: Sprite2D = n.get_node("Sprite2D")
	var shape: Shape2D = n.get_node("CollisionShape2D").shape
	var k := {spark = kind == &"spark", frames = sprite.hframes, picture = sprite.texture, pictures = {}, filter = sprite.texture_filter, mask = n.collision_mask, bounce = n.physics_material_override.bounce,
		friction = n.physics_material_override.friction, radius = shape.radius if shape is CircleShape2D else shape.size.x / 2, z = sprite.z_index if not sprite.z_as_relative else n.z_index + sprite.z_index, z_relative = sprite.z_as_relative,
		gravity = Vector2(0, float(ProjectSettings.get_setting("physics/2d/default_gravity")) * n.gravity_scale)}
	if k.spark:
		var a: Animation = n.get_node("AnimationPlayer").get_animation("default")
		var g := Gradient.new()
		var i := a.find_track(^"Sprite2D:modulate", Animation.TYPE_VALUE)
		var offsets := PackedFloat32Array()
		var colors := PackedColorArray()
		for j in a.track_get_key_count(i):
			offsets.append(a.track_get_key_time(i, j) / a.length)
			colors.append(a.track_get_key_value(i, j))
		g.offsets = offsets
		g.colors = colors
		k.colors = g
		k.light = get_node("/root/Style").getColor(get_node("/root/Style").keeper_highlight)
	else: for q in ["iron", "water", "sand"]: k.pictures[get_node("/root/CONST").get(q.to_upper())] = n.get("tex_" + q)
	n.free()
	_kinds[kind] = k
	return k

func take(kind: StringName, parent: Node, at: Vector2, push: Vector2, type: String, color: Color, size: float) -> void:
	var k := _values(kind)
	var picture: Texture2D = k.picture
	var b := Bit.new()
	if k.spark:
		b.color = color * lerp(k.light, Color.WHITE, randf())
		b.life = 1.0 / randf_range(1.0, 4.0)
	else:
		var n := 0 # as in the game: fewer pieces when there are very many already
		for d in _drawers.values(): if not d.kind.spark: n += d.bits.size()
		if n > 200 or n > 130 and randf() > 0.3: return
		if type != "default" and randf() > 0.7: picture = k.pictures.get(type, picture)
		b.frame = randi() % int(k.frames)
		var l := randf_range(0.88, 1.05)
		b.color = color * Color(l, l, l)
		b.size = ease(randf() * 0.5, 1.3) + 0.7
		b.life = randf_range(2.0, 3.0) + 0.2
	b.size *= size
	b.p = at
	b.v = push
	taken += 1
	var key := [parent.get_instance_id(), kind, picture]
	var d: Drawer = _drawers.get(key)
	if d == null:
		d = Drawer.new()
		d.name = "PortBits"
		d.kind = k
		d.picture = picture
		d.z_index = k.z
		d.z_as_relative = k.z_relative
		d.texture_filter = k.filter
		if picture != k.picture: # the game colours these with its palette
			var s := Sprite2D.new()
			get_node("/root/Style").init(s)
			d.material = s.material
			s.free()
		parent.add_child(d)
		d.global_transform = Transform2D.IDENTITY
		_drawers[key] = d
	d.bits.append(b)
	_look(b, k, d.get_world_2d().direct_space_state)

func _process(delta: float) -> void:
	for key in _drawers.keys():
		var d = _drawers[key]
		if not is_instance_valid(d):
			_drawers.erase(key)
			continue
		if not d.is_inside_tree(): d.bits.clear() # its room was taken away
		if d.bits.is_empty(): continue
		var k: Dictionary = d.kind
		var space: PhysicsDirectSpaceState2D = null
		var draw := false
		for i in range(d.bits.size() - 1, -1, -1):
			var b: Bit = d.bits[i]
			b.age += delta
			if b.age >= b.life:
				d.bits.remove_at(i)
				draw = true
				continue
			b.t += delta
			if not b.rests:
				b.angle += b.turn * delta
				draw = true
			elif b.age > b.life - 0.25: draw = true
			var more := 4 # parts of the way in one frame at most
			while b.t >= b.until and more > 0:
				if space == null: space = d.get_world_2d().direct_space_state
				var over := b.t - b.until
				_next(b, k, space)
				b.t = over
				more -= 1
			b.t = minf(b.t, b.until)
		if draw: d.queue_redraw()

## A part of the way is over: go on from there, or bounce off the tile.
func _next(b: Bit, k: Dictionary, space: PhysicsDirectSpaceState2D) -> void:
	if b.rests: # is the tile below still there?
		_query.from = b.p
		_query.to = b.p + Vector2(0, k.radius + 1.5)
		_query.collision_mask = k.mask
		if not space.intersect_ray(_query).is_empty():
			b.t = 0.0
			b.until = 0.25
			return
		b.rests = false
		b.v = Vector2.ZERO
	else:
		var t := b.until
		b.p += (b.v + k.gravity * 0.5 * t) * t
		b.v = (b.v + k.gravity * t) * (1.0 - 0.1 * t)
		if b.hit:
			var n := b.normal
			var into := b.v.dot(n)
			if into < 0.0:
				var along := b.v - n * into
				b.v = along * (1.0 - 0.33 * minf(k.friction, 1.0)) - n * into * k.bounce
				b.turn = clampf(along.dot(n.orthogonal()) / -k.radius, -25.0, 25.0)
				if n.y < -0.7 and -into * k.bounce < 6.0 and absf(b.v.x) < 8.0:
					b.rests = true
					b.turn = 0.0
					b.angle = roundf(b.angle / (PI / 2)) * PI / 2
					b.t = 0.0
					b.until = 0.25
					return
	_look(b, k, space)

## Looks for a tile on the next part of the way.
func _look(b: Bit, k: Dictionary, space: PhysicsDirectSpaceState2D) -> void:
	b.t = 0.0
	b.until = AHEAD
	b.hit = false
	var way: Vector2 = (b.v + k.gravity * 0.5 * AHEAD) * AHEAD
	var l := way.length()
	if l < 0.01: return
	_query.from = b.p
	_query.to = b.p + way * ((l + k.radius) / l)
	_query.collision_mask = k.mask
	var r := space.intersect_ray(_query)
	if r.is_empty(): return
	b.hit = true
	b.normal = r.normal
	b.until = AHEAD * clampf((b.p.distance_to(r.position) - k.radius) / l, 0.0, 1.0)
