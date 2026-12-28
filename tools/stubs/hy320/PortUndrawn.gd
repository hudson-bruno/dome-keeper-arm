extends Node
## Takes things that never show anything out of the drawing. Godot goes through every item of the mine for each picture, also through the
## collision shape of every tile and the tiles whose sprite is hidden (the rock is one picture of its own), some 1200 items in an advanced
## run: 2 ms of 14 on the HY320. A tile comes back as soon as its sprite shows or it gets something on top. DK_UNDRAWN=0 turns it off.
var on := OS.get_environment("DK_UNDRAWN") != "0"

func _ready() -> void:
	if on: get_node("/root/PortNodes").tell(_on_node_added, ["CollisionShape2D", "CollisionPolygon2D", "StaticBody2D"])

func _on_node_added(node: Node) -> void:
	if get_tree().debug_collisions_hint: return
	if node is StaticBody2D:
		if node.has_signal("tile_hit"): _tile(node)
	elif node.get_child_count() == 0 and node.get_script() == null: RenderingServer.canvas_item_set_parent(node.get_canvas_item(), RID())

func _tile(tile: StaticBody2D) -> void:
	if not tile.is_node_ready(): await tile.ready
	if not is_instance_valid(tile) or not tile.is_inside_tree(): return
	if not tile.has_meta("port_undrawn"):
		tile.child_entered_tree.connect(_look.bind(tile).unbind(1))
		var sprite = tile.get("res_sprite")
		if is_instance_valid(sprite): sprite.visibility_changed.connect(_look.bind(tile))
	tile.set_meta("port_undrawn", false)
	_look(tile)

func _look(tile: StaticBody2D) -> void:
	if not tile.is_inside_tree() or tile.is_queued_for_deletion(): return
	var shows := false
	for c in tile.get_children(): if c is CanvasItem and c.visible and not c is CollisionShape2D: shows = true
	if shows != tile.get_meta("port_undrawn"): return # nothing new
	tile.set_meta("port_undrawn", not shows)
	var parent := tile.get_parent() as CanvasItem
	RenderingServer.canvas_item_set_parent(tile.get_canvas_item(), parent.get_canvas_item() if shows and parent else RID())
