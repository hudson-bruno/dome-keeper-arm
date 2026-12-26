extends Node
## Lets silent sounds sleep. The game has about 90 sound players in a round, and each asks in every frame how far away the keeper is, also
## when it plays nothing (1.6 ms a frame on the HY320). The game wakes a sound by itself in startSound(). DK_SOUNDS=0 turns this off.
const LOOKS := 4 # sounds looked at in one frame
var on := OS.get_environment("DK_SOUNDS") != "0"
var _sounds: Array[Node] = []
var _next := 0

func _ready() -> void: get_tree().node_added.connect(_on_node_added)

func _on_node_added(node: Node) -> void:
	if node is AudioStreamPlayer and node.has_method("startSound"): _sounds.append(node)

func _process(_delta: float) -> void:
	for i in LOOKS:
		if not on or _sounds.is_empty(): return
		_next = (_next + 1) % _sounds.size()
		var s = _sounds[_next]
		if not is_instance_valid(s) or not s.is_inside_tree(): _sounds.remove_at(_next) # it comes back when it is added again
		elif s.is_processing() and s.stream and not s.shouldPlay and not s.playing: s.set_process(false)
