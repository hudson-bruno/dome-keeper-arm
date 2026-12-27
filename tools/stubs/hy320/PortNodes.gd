extends Node
## Tells the other Port scripts about new nodes, each only about the classes or names it asked for. A broken tile adds and removes some 40
## nodes, and with every script looking at each of them that alone took milliseconds on the HY320. Autoload, before the others.
var _asked := [] # [who, class]
var _by_class := {} # class of a node -> who wants it
var _by_name := {} # name of a node -> who wants it

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_node_added)

func tell(who: Callable, classes: Array, names: Array = []) -> void:
	for c: String in classes: _asked.append([who, c])
	for n: StringName in names: _by_name.get_or_add(n, []).append(who)
	_by_class.clear()

func _on_node_added(node: Node) -> void:
	var c := node.get_class()
	if not _by_class.has(c):
		var found := []
		for a in _asked: if (c == a[1] or ClassDB.is_parent_class(c, a[1])) and not a[0] in found: found.append(a[0])
		_by_class[c] = found
	for who: Callable in _by_class[c]: who.call(node)
	if _by_name.has(node.name): for who: Callable in _by_name[node.name]: who.call(node)
