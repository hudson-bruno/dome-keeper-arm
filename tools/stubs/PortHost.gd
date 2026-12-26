extends Node
## Whether this game is the host, looked up once a step and once a frame, before anything else runs. Monsters ask several times a step each (patches/monster_edits.py).
var is_host := true

func _ready() -> void:
	process_priority = -100000; process_physics_priority = -100000
	process_mode = Node.PROCESS_MODE_ALWAYS

func _process(_delta: float) -> void: is_host = multiplayer.has_multiplayer_peer() and multiplayer.is_server()
func _physics_process(_delta: float) -> void: is_host = multiplayer.has_multiplayer_peer() and multiplayer.is_server()
