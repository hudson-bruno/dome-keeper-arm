extends Node
## Lights of the mine, worked out once for each drawn frame instead of once for each physics step.
## What has to come out: a light that stands still in unchanged rock keeps its shape. One that moves in the open only takes its place along. One that has
## rock around it, or that a tile broke next to, gets a new outline: the ends of rays sent out all around it. The more lights had a new outline
## last time, the fewer rays each of them gets. After a tile breaks, outlines wait for HOLD frames, until its neighbours are uncovered and the
## changed rock is drawn; until then lights only move. All limits are asked from the game's own light node, which also keeps and draws the outlines.
## DK_LIGHTS=0 turns it off.
enum Need { NOTHING, PLACE, OUTLINE }
const HOLD := 2
const STILL := 0.003 # pixels
class Mine: # one map's light node
	var node: Node
	var held := 0 # frames since a tile broke
	func _init(n: Node) -> void: node = n
var on := OS.get_environment("DK_LIGHTS") != "0":
	set(value):
		on = value
		for m in _mines: if is_instance_valid(m.node): m.node.set_physics_process(not on)
var _mines: Array[Mine] = []
var _circles := {} # number of rays -> directions all around
var _ray := PhysicsRayQueryParameters2D.new()
var _into_rock := -1.0 # how far light reaches into rock; learned from the first outline that the game makes

func _ready() -> void:
	process_priority = 900 # after everything has moved, before PortBake
	_ray.collision_mask = 1
	_ray.collide_with_areas = false
	get_tree().node_added.connect(func(n): if n.name == &"ViewportLights" and n.has_method("_process_light") and not _mines.any(func(m): return m.node == n): _mines.append(Mine.new(n)))

func _process(_delta: float) -> void:
	_mines = _mines.filter(func(m): return is_instance_valid(m.node))
	if not on: return
	for m in _mines:
		if not m.node.is_inside_tree(): continue
		if m.node.is_physics_processing(): m.node.set_physics_process(false) # Godot turns it on when the map becomes ready
		if m.node.can_process(): _light_up(m)

func _light_up(m: Mine) -> void:
	var g := m.node
	m.held = m.held + 1 if not g._tiles_destroyed_since_last_frame.is_empty() else 0
	var holding := m.held > 0 and m.held <= HOLD
	var rays := clampi(g.MAX_RAY_PRECISSION_POOL / maxi(g.previous_frame_active_lights, 1), g.MIN_RAY_PRECISSION, g.BASE_RAY_LIGHT_PRECISSION)
	var outlines := 0
	for light in get_tree().get_nodes_in_group("LightLineOfSight"):
		match _need(g, light, holding):
			Need.PLACE: g._update_only_transform(light)
			Need.OUTLINE:
				g._update_light_poly(light, _outline(g, light, rays))
				outlines += 1
	if holding: return
	g.previous_frame_active_lights = outlines
	g._tiles_destroyed_since_last_frame.clear()
	m.held = 0

func _need(g: Node, light: Node2D, holding: bool) -> Need:
	if not light.light_active or not light.isOnScreen(): return Need.NOTHING
	var at := light.global_position
	var moved: bool = at.distance_to(light.previous_position) > STILL
	if holding: return Need.PLACE if moved else Need.NOTHING
	var hurt: bool = g._need_to_force_update_tile(light) # a tile broke near it
	if not moved and not hurt: return Need.NOTHING
	light.previous_position = at
	if hurt or light.collision_previous_frame or g._is_circle_collision(light, light.get_world_2d().direct_space_state): return Need.OUTLINE
	return Need.PLACE

func _outline(g: Node, light: Node2D, rays: int) -> PackedVector2Array:
	var size := light.global_scale
	if size.x <= 0.0 or not is_equal_approx(size.x, size.y) or not is_zero_approx(light.global_skew): return g._calculate_light_polygon(light, rays, true) # not a plain circle any more
	if not _circles.has(rays): _circles[rays] = PackedVector2Array(range(rays).map(func(i): return Vector2.from_angle(TAU * i / rays - PI / 2.0)))
	var circle: PackedVector2Array = _circles[rays].duplicate() # a changed copy is the outline
	var space := light.get_world_2d().direct_space_state
	var middle := light.global_position
	var free: float = light.light_size
	var units := 1.0 / size.x # an outline is in the light's own units
	_ray.from = middle
	if _into_rock < 0.0:
		var first: Vector2 = g._calculate_light_polygon(light, rays, true)[0]
		_ray.to = middle + circle[0] * free
		var end := space.intersect_ray(_ray)
		_into_rock = first.length() - light.light_expansion - (middle.distance_to(end.position) if end else free) * units
	var beyond: float = light.light_expansion + _into_rock
	var open := free * units + beyond
	var rock := false
	for i in rays:
		var way := circle[i]
		_ray.to = middle + way * free
		var end := space.intersect_ray(_ray)
		if end.is_empty(): circle[i] = way * open
		else:
			rock = true
			circle[i] = way * (middle.distance_to(end.position) * units + beyond)
	light.collision_previous_frame = rock
	return circle
