extends "res://content/techtree/TechTreePopup.gd"
## The upgrades menu, built once and kept. Between two openings it stays below the picture: not drawn, not processed and not reachable with the buttons.
## Each opening brings it up to date first. See PortTree.gd.
const SLIDE := 0.3
const READ: Array[String] = ["shadowing", "shadowing-desc", "overwriteTitleKey", "overwriteDescKey", "type", "tier", "locks", "requires", "predecessors"]
var built := {} # first upgrade of a track -> what its panels were built from
var seen := {} # first upgrade of a track -> what the state of its panels was shown from
var asleep := false
@onready var tree: Control = find_child("TechTree")
@onready var tracks: Node = tree.get_node("Tracks")
@onready var slider: Node = $Tween

func _ready() -> void:
	super()
	tree.calculateTracks() # building has sorted the list
	for t in tracks.get_children():
		built[t.rootTechId] = _made_from(_ids(t.rootTechId))
		seen[t.rootTechId] = _state(t)
	_show(false)
	visible = true # so that it is laid out and its letters are made, although nothing of it is drawn yet

func _show(yes: bool) -> void: RenderingServer.canvas_item_set_visible(get_canvas_item(), yes)

## Too faint and too small to be seen, but the graphics driver does all its work for it. Faint alone is not enough: the lines' shader ignores it.
## Not smaller than this: the engine leaves out a clipping part, such as the scroll area, that is less than half a pixel high.
## The next change of the position gives the menu its size back.
func show_faintly() -> void:
	RenderingServer.canvas_item_set_modulate(get_canvas_item(), Color(1, 1, 1, 0.01))
	position.y = 0.0
	RenderingServer.canvas_item_set_transform(get_canvas_item(), Transform2D(0.0, Vector2.ONE / 128.0, 0.0, Vector2.ZERO))
	_show(true)

func _ids(root: String) -> Array:
	for t in tree.trackIds: if t[0][0] == root: return t
	return []

func _made_from(ids: Array) -> int: # everything that a panel only reads while it is built
	var all := [TranslationServer.get_locale(), ids]
	for tier in ids:
		for id in tier:
			var u: Dictionary = GameWorld.upgrades[id]
			for k in READ: all.append(u.get(k))
			all.append(u.get("cost", {}).keys())
	return all.hash()

func _state(track: Node) -> int: # everything that decides how its panels look now
	var all := []
	for id in track.techPanels:
		var u: Dictionary = GameWorld.upgrades[id]
		all.append([GameWorld.boughtUpgrades.has(id), GameWorld.boughtUpgrades.has(playerId + "." + id.get_slice(".", id.get_slice_count(".") - 1)), GameWorld.lockedUpgrades.has(id), GameWorld.isUpgradeAddable(id), u.get("cost"), u.get("repeatable")])
	return all.hash()

## Builds only the tracks that are new or have changed, in the game's order, and updates those whose prices or states have changed.
## With "one", returns after the first track that needed work, and tells whether there was one.
func refresh(one := false) -> bool:
	tree.calculateTracks()
	var old := {}
	for t in tracks.get_children(): if not t.is_queued_for_deletion(): old[t.rootTechId] = t
	var place := 0
	for ids in tree.trackIds:
		var root: String = ids[0][0]
		var from := _made_from(ids)
		var track = old.get(root)
		var worked: bool = track == null or built.get(root) != from
		if worked:
			if track: track.queue_free()
			track = load("res://content/techtree/techtrack/TechTrack.tscn").instantiate()
			track.playerId = playerId
			track.build(ids, tree)
			tracks.add_child(track)
			if asleep: _reachable(track, false)
			built[root] = from
			seen[root] = _state(track)
		elif seen.get(root) != _state(track):
			worked = true
			seen[root] = _state(track)
			track.updateState()
			track.updateLineColors()
			for id in track.techPanels: track.techPanels[id].propertyChanges = GameWorld.upgrades[id].get("propertychanges", [])
		old.erase(root)
		tracks.move_child(track, place)
		place += 1
		if worked and one: return true
	for root in old: old[root].queue_free() # the game took it away
	return false

func _reachable(track: Node, yes: bool) -> void:
	for c in track.techPanels.values(): c.focus_mode = Control.FOCUS_ALL if yes else Control.FOCUS_NONE

func sleep() -> void:
	asleep = true
	position.y = get_parent().size.y
	for t in tracks.get_children(): _reachable(t, false)
	_show(false) # not through "visible": that would lay out and draw everything again at the next opening
	process_mode = Node.PROCESS_MODE_DISABLED

func _wake() -> void:
	asleep = false
	RenderingServer.canvas_item_set_modulate(get_canvas_item(), modulate)
	process_mode = Node.PROCESS_MODE_INHERIT
	RenderingServer.canvas_item_set_visible(get_canvas_item(), true)
	for t in tracks.get_children(): _reachable(t, true)

## As a menu that was just made: first upgrade, scrolled to the start, neighbours as laid out.
func open() -> void:
	slider.stop_all()
	slider.remove_all()
	refresh()
	_wake()
	for kept in [[tree.tempLeftNeighborOverrides, "focus_neighbor_left"], [tree.tempRightNeighborOverrides, "focus_neighbor_right"]]:
		for p in kept[0]: if is_instance_valid(p): p.set(kept[1], kept[0][p])
		kept[0].clear()
	tree.focussedTechPanel = null
	tree.get_parent().scroll_horizontal = 0
	tree.get_parent().scroll_vertical = 0
	position.y = get_parent().size.y
	_show(true)
	for what in ["iron", "water", "sand"]:
		var id: String = teamId + ".inventory." + what
		if not self in Data.listeners.get(id, []): Data.listen(self, id)
		propertyChanged(id, 0, Data.getInventory(what, teamId))
	moveIn()

## The game's own closing, except for its last step, which would throw this menu away: that one waits for ever, and the menu goes to sleep instead.
func moveOut() -> void:
	var was_open: bool = isIn
	super()
	if not was_open: return
	slider.idToTweenRef[slider.tweenCounter].get_ref().pause() # the step that was started last
	slider.interpolate_callback(self, SLIDE + 0.1, "sleep")
	slider.start()
