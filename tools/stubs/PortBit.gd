extends Node2D
## Stands in for one spark or piece of dirt of the game: takes the place, push and colour that the game gives it, hands them to PortBits and goes.
@export var kind: StringName
var type := "default"
var _push: Vector2

func apply_central_impulse(impulse: Vector2) -> void: _push += impulse

func _ready() -> void:
	hide()
	_go.call_deferred() # some callers change the size when it is ready

func _go() -> void:
	if not is_inside_tree(): return
	var bits := get_node("/root/PortBits")
	if bits.on: bits.take(kind, get_parent(), global_position, _push, type, modulate, scale.x)
	else:
		var n: RigidBody2D = bits.make(kind)
		n.position = position
		n.modulate = modulate
		if kind != &"spark": n.type = type
		n.apply_central_impulse(_push)
		get_parent().add_child(n)
		if scale.x != 1.0: n.get_node("Sprite2D").scale *= scale.x
	queue_free()
