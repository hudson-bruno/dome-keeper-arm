extends Node
## The battle ambience counts all monsters and tells its 29 sounds about it in every frame. The sounds only fade towards a goal, so telling them
## every EVERY frames is enough. DK_AMBIENCE=0 turns this off.
const EVERY := 6
var _nodes: Array[Node] = []
var _time := 0.0
var _frame := 0

func _ready() -> void:
	set_process(false)
	if OS.get_environment("DK_AMBIENCE") != "0": get_tree().node_added.connect(_on_node_added)

func _on_node_added(node: Node) -> void:
	if node.name != &"BattleAmbience" or node.get_script() == null: return
	if not node.is_node_ready(): await node.ready
	if not is_instance_valid(node) or not node.is_processing(): return
	node.set_process(false)
	_nodes.append(node)
	set_process(true)

func _process(delta: float) -> void:
	_time += delta
	_frame += 1
	if _frame < EVERY: return
	for i in range(_nodes.size() - 1, -1, -1):
		var node = _nodes[i]
		if not is_instance_valid(node): _nodes.remove_at(i) # by its number: erase() looks into the object that is gone, and the release engine crashes there
		elif node.is_inside_tree() and node.can_process(): node._process(_time)
	_frame = 0
	_time = 0.0
	if _nodes.is_empty(): set_process(false)
