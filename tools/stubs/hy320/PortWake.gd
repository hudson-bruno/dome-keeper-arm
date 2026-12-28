extends Node2D
## Stands in for the game's RigidBodyWakeupCall, which pushes the resources that lie next to a tile when it goes. The game makes an area
## with a shape for that and removes it after two physics steps; one question to the physics at that moment finds the same bodies.
static var _query: PhysicsShapeQueryParameters2D

func _ready() -> void:
	if _query == null:
		var area: Area2D = load("res://port_stubs/GameWake.tscn").instantiate()
		var part: CollisionShape2D = area.get_child(0)
		_query = PhysicsShapeQueryParameters2D.new()
		_query.shape = part.shape
		_query.collision_mask = area.collision_mask
		area.free()
	var tree := get_tree()
	await tree.physics_frame
	await tree.physics_frame
	if not is_inside_tree(): return
	_query.transform = global_transform
	for hit in get_world_2d().direct_space_state.intersect_shape(_query, 128): Utils.wakeUpDrop(hit.collider)
	queue_free()
