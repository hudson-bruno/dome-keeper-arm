extends Node
## The game builds its upgrades menu, almost 800 nodes, from nothing at every opening, and the game stands still meanwhile. Here one menu is built while the
## screen is still black before a level, and kept (PortTreeMenu.gd). The level still makes "a menu" at each opening: it gets PortTreeDoor.gd, which only leads to the kept one.
## With several players on one device, or DK_TREE=0, the door leads to a new menu as in the game.
const MENU := "res://port_stubs/TreeMenu.tscn" # the game's own menu; the converter gives its old name to the door
const LAID_OUT := 5 # frames until all letters and lines are made
var on := OS.get_environment("DK_TREE") != "0"
var _menu: Control
var _frames := -1 # since the menu was built
var _behind := 0 # above 0 after something was bought or added

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _process(_delta: float) -> void:
	if not on or not StageManager.isInLevel(): return
	if is_instance_valid(_menu):
		if SaveGame.currentLoadingSavegame: # what was bought in that run comes a little later
			_behind = 3
			return
		if _frames < 0:
			if _behind > 0 and _menu.asleep: # one track a frame, then its lines, so that nothing is left for the next opening
				_behind = 3 if _menu.refresh(true) else _behind - 1
				_menu.tree._process(0.0)
			return
		if not _menu.is_visible_in_tree(): return # the level still hides its menus
		_frames += 1
		if _menu.isIn: _frames = LAID_OUT + 3 # opened already
		if _frames == LAID_OUT: _menu.show_faintly() # so that the graphics driver has everything ready too
		if _frames == LAID_OUT + 3:
			if not _menu.isIn: _menu.sleep()
			_frames = -1
			for signals in [GameWorld.upgradeAdded, GameWorld.upgradeBought]: if not signals.is_connected(_changed): signals.connect(_changed)
		return
	var stage = StageManager.currentStage
	if GameWorld.upgrades.is_empty() or Keepers.isMultiplayer() or Keepers.local.getCount() != 1: return
	_build(stage)

func _changed(_a = null, _b = null, _c = null) -> void: _behind = 3

func _build(stage: Node) -> void:
	var keeper = Keepers.local.getAll()[0]
	var canvas = stage.get_node("Viewports").getViewportContainer(keeper).getPlayerUICanvas()
	if canvas == null: return
	var t := Time.get_ticks_msec()
	_menu = new_menu(keeper.playerId, keeper.teamId, canvas.find_child("TechtreeContainer"), load("res://port_stubs/PortTreeMenu.gd"))
	_frames = 0
	if not _menu.has_method("refresh"): # should never happen: go on with the game's own way
		on = false
		_menu.queue_free()
	print("PortTree: menu built in ", Time.get_ticks_msec() - t, " ms")

func kept_menu(door: Node) -> Control:
	return _menu if on and is_instance_valid(_menu) and _menu.playerId == door.playerId and _menu.teamId == door.teamId and _menu.get_parent() == door.get_parent() else null

func new_menu(player: String, team: String, place: Node, script: Script = null) -> Control:
	var menu = load(MENU).instantiate()
	if script: menu.set_script(script)
	menu.playerId = player
	menu.teamId = team
	place.add_child(menu)
	return menu
