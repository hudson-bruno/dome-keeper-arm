extends Node
## Shortens the way to the title screen: the title scene lays out its complete patch notes, almost 200 texts, long before anybody opens
## them. They are kept aside, and put back when the panel is opened for the first time. DK_START=0 turns it off.
var on := OS.get_environment("DK_START") != "0"
var _notes := {} # panel -> [where the notes belong, the notes]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_node_added)

## Tells memtrim.so (keepcode.c) when a level runs, so that it keeps the engine's program code in memory. Not before the level has settled: what only loading
## needs may go. The start script sets the variable; without it nothing happens.
const SETTLED := 4.0
var _keep := OS.get_environment("PORT_KEEP_CODE") != ""
var _keeping := false
var _in_level := 0.0

func _process(delta: float) -> void:
	if not _keep: return
	_in_level = _in_level + delta if StageManager.isInLevel() else 0.0
	if _keeping != (_in_level > SETTLED):
		_keeping = not _keeping
		OS.set_environment("PORT_KEEP_CODE", "1" if _keeping else "0")

func _on_node_added(node: Node) -> void:
	if not on or not node is ScrollContainer: return
	var panel := node.get_parent()
	while panel is Control and panel.name != &"PatchNotesPanel": panel = panel.get_parent()
	if not panel is Control or panel.has_meta(&"port_notes"): return
	var notes: Control = null
	for c in node.get_children():
		if c is Container and c.get_child_count() > 20: notes = c
	if notes == null: return
	panel.set_meta(&"port_notes", true)
	node.remove_child(notes) # possible here: the children of a node enter the tree after this signal
	panel.visibility_changed.connect(_put_back.bind(panel, node, notes))
	panel.tree_exiting.connect(func(): if is_instance_valid(notes) and not notes.is_inside_tree(): notes.queue_free())

func _put_back(panel: Control, place: Node, notes: Control) -> void:
	if panel.is_visible_in_tree() and panel.is_node_ready() and is_instance_valid(notes) and notes.get_parent() == null: place.add_child(notes)
