extends "res://game/SaveGame.gd"
## Takes the place of the game's SaveGame, which empties the old save before it writes the new one: a game that is closed or
## loses power at that moment leaves an empty file. Here the game writes to a slot of its own, and only a complete save takes
## the place of the old one. DK_SAVE=0 switches it off.
## The save at the start and at the end of a wave stopped the game for 0.12 seconds on the HY320, nearly all of it for turning the values into text, packing the
## two maps, encrypting and writing. The storage can be busy for half a second (seen on the HY320), and even making a file waits for that. While somebody plays, a copy of all values is made in the frame of the save, and the rest is done by a thread. Until that
## has written and checked everything, the save before it stays where it is, as always. Whatever reads, moves or deletes saves waits for the thread, and so does the
## end of the game. From the pause menu the game saves as before. DK_SAVE_LATER=0 switches this off.

const NEW := 90 # the slot that is written to; the player never sees it
const FOLDERS: Array[String] = ["singleplayer", "multiplayer"]
var on := OS.get_environment("DK_SAVE") != "0"
var later := OS.get_environment("DK_SAVE_LATER") != "0"
var _later := false # for the save that is being made now
var _where := [] # its folder and slot
var _older := false # the first save after a start: keep the one before it in the next slot
var _done := false # the values were taken over, _write does the rest
var _thread: Thread
var _records := {} # the game's record of a change by an upgrade -> our copy
var _tiles := {} # what stays the same in the packed map, see _pack
var _first := {} # the map as it was at the start of the run, packed

func _init() -> void:
	if not on: return
	for folder in FOLDERS:
		var new := _files(folder, NEW)
		if FileAccess.file_exists(new[0]): # closed while writing: the save before it is still in its place
			for f in new: if FileAccess.file_exists(f): DirAccess.remove_absolute(f)
			print("PortSave: an unfinished save was left out, the one before it is used")
		elif FileAccess.file_exists(new[1]) or FileAccess.file_exists(new[2]): # closed while a complete one was moved
			_move(folder, 0)
			print("PortSave: finished moving the last save")

func _files(folder: String, slot: int) -> Array[String]:
	return [SAVE_SLOT_FILE_TEMPLATE % [folder, slot], SAVE_TILE_FILE_TEMPLATE % [folder, slot], SAVE_TILE_FILE_REPLAY_TEMPLATE % [folder, slot]]

## The main file goes first: as long as it is in the new slot, that save counts as unfinished.
func _move(folder: String, slot: int) -> void:
	if _older and slot == 0:
		_older = false
		if _whole(folder, 0): _keep_older(folder)
	var from := _files(folder, NEW)
	var to := _files(folder, slot)
	for i in 3: if FileAccess.file_exists(from[i]): DirAccess.rename_absolute(from[i], to[i])

func _saveGame(save_folder: String, slot: int = 0):
	if not on: return super(save_folder, slot)
	_wait()
	_later = later and StageManager.isInLevel() and not GameWorld.paused and not GameWorld.gameover and not currentLoadingSavegame and Level.map != null and Level.map.getTileData() != null and is_instance_valid(Recorder.initialMapData)
	_done = false
	_where = [save_folder, slot]
	var result = super(save_folder, NEW)
	if _done: return result # _write moves it
	if result is int and result == OK and _whole(save_folder, NEW): _move(save_folder, slot)
	return result

func persistMetaState(slot: int = 0):
	super(NEW if on else slot)
	if not on: return
	var kind: String = CONST.BUILD_TYPE.find_key(GameWorld.buildType) # the game's file names begin with it
	var name := kind.to_lower()
	var new: String = SAVE_META4_FILE_TEMPLATE % (name + str(NEW))
	if _encrypted_whole(new): DirAccess.rename_absolute(new, SAVE_META4_FILE_TEMPLATE % (name + str(slot)))

## The game's _saveGame asks for these three (tools/save_edits.py). It wants an open file; for a save beside the game the thread makes the real one.
func port_open(path: String) -> FileAccess:
	if _later:
		var any := FileAccess.open("res://project.binary", FileAccess.READ)
		if any: return any
		_later = false
	return FileAccess.open_encrypted_with_pass(path, FileAccess.WRITE, SAVE_FILE_PASSWORD)

func port_upgrades() -> Variant:
	return GameWorld.upgrades if _later else var_to_str(GameWorld.upgrades.duplicate())

func port_later(_file: FileAccess, values: Dictionary) -> bool:
	if not _later: return false
	_later = false
	var map: MapData = Level.map.getTileData()
	var first: MapData = Recorder.initialMapData
	_pack_first(first)
	var copy := values.duplicate(true)
	_own_records(copy["Upgrades"])
	_done = true
	_thread = Thread.new()
	var work := _write.bind(copy, _pack(map), _first.scene, _where[0], _where[1])
	if _thread.start(work) != OK:
		_thread = null
		work.call()
	return true

func _pack_first(first: MapData) -> void:
	if _first.get("of") == first.get_instance_id(): return # nothing changes it during a run
	_first = {"of": first.get_instance_id(), "scene": first.pack()}
	_records.clear()

## Packs what stays the same as soon as a level is there, so that the first wave does not wait for it either.
func _prepare() -> void:
	if not later or not on or currentLoadingSavegame or not is_instance_valid(Recorder.initialMapData): return
	if _first.get("of") == Recorder.initialMapData.get_instance_id() or not StageManager.isInLevel() or Level.map == null: return
	var map: MapData = Level.map.getTileData()
	if map == null: return
	_pack_first(Recorder.initialMapData)
	_pack(map)

## The records are objects, and buying an upgrade changes some of them.
func _own_records(upgrades: Dictionary) -> void:
	for id in upgrades:
		var upgrade: Dictionary = upgrades[id]
		for k in upgrade:
			var list = upgrade[k]
			if not list is Array: continue
			for i in list.size():
				var r = list[i]
				if not r is PropertyChange: continue
				var c: PropertyChange = _records.get(r)
				if c == null or c.key != r.key or typeof(c.value) != typeof(r.value) or c.value != r.value:
					c = r.duplicate()
					c.key = r.key
					if r.value is Array: c.value = r.value.duplicate(true)
					_records[r] = c
				list[i] = c

## The same as the game's MapData.pack(), but only the cells are read again; everything else is taken from the first time. Gives a scene, or the parts for one.
func _pack(map: MapData) -> Variant:
	var cells := []
	for i in map.get_layers_count(): cells.append(map.get("layer_%d/tile_data" % i))
	var same := [map.get_instance_id(), cells.size(), map.position, map.tile_set, map.z_index, map.get_child_count()]
	var plain: bool = cells.all(func(c): return not c.is_empty()) and map.get_child_count() == 0
	if plain and _tiles.get("same") == same: return {"bundle": _tiles.bundle, "places": _tiles.places, "cells": cells}
	var scene: PackedScene = map.pack()
	_tiles = {}
	if plain:
		var bundle: Dictionary = scene._bundled
		var places := cells.map(func(c): return bundle.variants.find(c))
		if not -1 in places and places.all(func(p): return places.count(p) == 1): _tiles = {"same": same, "bundle": bundle, "places": places}
	return scene

## In the thread. Only its own copies are used here.
func _write(values: Dictionary, map: Variant, first: PackedScene, folder: String, slot: int) -> void:
	var start := Time.get_ticks_usec()
	values["Upgrades"] = var_to_str(values["Upgrades"])
	var files := _files(folder, NEW)
	var file := FileAccess.open_encrypted_with_pass(files[0], FileAccess.WRITE, SAVE_FILE_PASSWORD)
	var good := file != null
	if good:
		file.store_string(JSON.stringify(values))
		good = file.get_error() == OK
		file.close()
	var scene: PackedScene = map if map is PackedScene else PackedScene.new()
	if map is Dictionary:
		var bundle: Dictionary = map.bundle.duplicate()
		var variants: Array = bundle.variants.duplicate()
		for i in map.cells.size(): variants[map.places[i]] = map.cells[i]
		bundle.variants = variants
		scene._bundled = bundle
	good = good and ResourceSaver.save(scene, files[1]) == OK and ResourceSaver.save(first, files[2]) == OK and _whole(folder, NEW)
	if good: _move(folder, slot)
	print("PortSave: ", "saved" if good else "NOT saved, the save before it stays", " in slot ", slot, ", %d ms beside the game" % ((Time.get_ticks_usec() - start) / 1000))

func _wait() -> void:
	if _thread == null: return
	_thread.wait_to_finish()
	_thread = null

func _process(delta: float) -> void:
	if _thread and not _thread.is_alive(): _wait()
	_prepare()
	super(delta)

func _exit_tree() -> void: _wait()
func _notification(what: int) -> void: if what == NOTIFICATION_WM_CLOSE_REQUEST: _wait()

func saveRollingSavegame(immediate: bool = false):
	_wait()
	if on and not saveSlotBackup:
		_older = true # done in _move, when the new save is complete
		saveSlotBackup = true # super does not do it
	super(immediate)

## At the first save after a start the game gives every save the next number, and the newest place is empty until the new save is there. Here the newest is
## copied instead, right before the new one takes its place, so a complete one is in its place all the time. The main file is copied last: without it the game does not see a save.
func _keep_older(folder: String) -> void:
	for i in range(MAX_SLOTS - 1, 0, -1):
		for f in _files(folder, i): if FileAccess.file_exists(f): DirAccess.remove_absolute(f)
		if i == 1: continue
		var from := _files(folder, i - 1)
		for k in 3: if FileAccess.file_exists(from[k]): DirAccess.rename_absolute(from[k], _files(folder, i)[k])
	var newest := _files(folder, 0)
	var copy := _files(folder, 1)
	for k in [2, 1, 0]: DirAccess.copy_absolute(newest[k], copy[k])

func readAndParseSaveFile(folder: String, slot: int = 0) -> Dictionary:
	_wait()
	return super(folder, slot)

func loadRollingSavegame(baseFolder: String):
	_wait()
	await super(baseFolder)

func has_autosave(singleplayer: bool) -> bool:
	_wait()
	return super(singleplayer)

func delete_autosave(baseFolder: String = get_run_folder()) -> void:
	_wait()
	super(baseFolder)

func create_autosave_backup():
	_wait()
	super()

## A damaged save is passed over here, before the game marks it as being loaded: that mark would keep it from trying the older ones.
func loadGame(baseFolder: String, slot: int = 0):
	_wait()
	if not on or currentLoadingSavegame: return await super(baseFolder, slot)
	if not _whole(baseFolder, slot):
		print("PortSave: the save in slot ", slot, " is damaged")
		return FAILED
	var result = await super(baseFolder, slot)
	if result is int and result == FAILED: currentLoadingSavegame = false
	return result

func _whole(folder: String, slot: int) -> bool:
	var files := _files(folder, slot)
	return _encrypted_whole(files[0]) and _scene_whole(files[1]) and _scene_whole(files[2])

## Godot's encrypted file: "GDEC", 16 bytes checksum, 8 bytes length, 16 bytes start value, then the text in blocks of 16.
func _encrypted_whole(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 60: return false
	if f.get_buffer(4) != "GDEC".to_ascii_buffer(): return f.get_length() > 0 # a plain one, which the game reads too
	f.seek(20)
	return f.get_length() == 44 + ceili(f.get_64() / 16.0) * 16

## Godot's scene file has the same four letters at both ends.
func _scene_whole(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 16: return false
	var first := f.get_buffer(4)
	f.seek_end(-4)
	return first == f.get_buffer(4) and first[0] == 0x52
