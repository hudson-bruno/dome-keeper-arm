extends Node
## The key hints at the lower edge (weapon seat, station) are built from some 60 nodes each time the keeper sits down, and the game stands still
## for 0.3 s on the HY320, at the start of every wave. Here they are built while the screen is still black before a level, and kept:
## the level asks for them here (patches/hint_edits.py), and moving out only hides them. DK_HINTS=0 makes new ones each time, as the game does.
const SEAT := "res://stages/level/BattlePopup.tscn"
const STATION := "res://stages/level/StationPopup.tscn"
const LAID_OUT := 5 # frames until all letters are made
var on := OS.get_environment("DK_HINTS") != "0"
var _scenes := {}
var _kept := {} # scene and player -> its hints
var _stage: Node # the level they were built for
var _new := [] # just built: [hints, frames]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func battle(keeper: Node, dome: String) -> Control:
	var p := _take(SEAT, keeper)
	if p.has_meta("port_first"):
		if dome == "dome2": # its second button depends on an upgrade
			for a in p.find_children("*", "TextureRect", true, false): if a.name == &"ActionSpecial": a.action = "dome_special"
		p.onInputMethodChanged()
	return p

func station(keeper: Node) -> Control:
	return _take(STATION, keeper)

func _take(scene: String, keeper: Node) -> Control:
	var p = _kept.get(scene + keeper.playerId)
	if not on or not is_instance_valid(p) or p.isIn or not p.is_inside_tree(): return _make(scene)
	for i in range(_new.size() - 1, -1, -1): if _new[i][0] == p: _new.remove_at(i)
	var first: Dictionary = p.get_meta("port_first") # as it was when new
	for n in first: if is_instance_valid(n): n.visible = first[n]
	p.position = p.get_meta("port_at")
	p.get_node("Tween").stop_all(); p.get_node("Tween").remove_all()
	p.tween2.stop_all(); p.tween2.remove_all()
	p.show()
	return p

func _make(scene: String) -> Control:
	if not _scenes.has(scene): _scenes[scene] = load(scene)
	return _scenes[scene].instantiate()

func _process(_delta: float) -> void:
	for i in range(_new.size() - 1, -1, -1):
		_new[i][1] += 1
		if not is_instance_valid(_new[i][0]): _new.remove_at(i)
		elif _new[i][1] > LAID_OUT:
			_new[i][0].hide()
			_new.remove_at(i)
	if not on or not StageManager.isInLevel(): return
	var stage = StageManager.currentStage
	if stage == _stage or not is_instance_valid(stage) or GameWorld.upgrades.is_empty() or Keepers.local.getCount() == 0: return
	for keeper in Keepers.local.getAll():
		if not Level.domesByTeamId.has(keeper.teamId) or stage.get_node("Viewports").getViewportContainer(keeper).getPlayerUICanvas() == null: return
	_stage = stage
	_kept.clear()
	var t := Time.get_ticks_msec()
	for keeper in Keepers.local.getAll():
		for scene in [SEAT, STATION]:
			var p := _make(scene)
			if scene == SEAT: p.init(Level.domesByTeamId[keeper.teamId].techId, keeper.teamId, keeper.deviceId)
			stage.showPopup(p, keeper)
			var first := {}
			for n in p.find_children("*", "CanvasItem", true, false): first[n] = n.visible
			p.set_meta("port_first", first)
			p.set_meta("port_at", p.position)
			p.position.y = -4000.0 # laid out where nobody sees it
			_kept[scene + keeper.playerId] = p
			_new.append([p, 0])
	print("PortHints: built in ", Time.get_ticks_msec() - t, " ms")
