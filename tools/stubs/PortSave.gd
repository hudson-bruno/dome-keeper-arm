extends "res://game/SaveGame.gd"
## Takes the place of the game's SaveGame, which empties the old save before it writes the new one: a game that is closed or
## loses power at that moment leaves an empty file. Here the game writes to a slot of its own, and only a complete save takes
## the place of the old one. DK_SAVE=0 switches it off.

const NEW := 90 # the slot that is written to; the player never sees it
const FOLDERS: Array[String] = ["singleplayer", "multiplayer"]
var on := OS.get_environment("DK_SAVE") != "0"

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
	var from := _files(folder, NEW)
	var to := _files(folder, slot)
	for i in 3: if FileAccess.file_exists(from[i]): DirAccess.rename_absolute(from[i], to[i])

func _saveGame(save_folder: String, slot: int = 0):
	if not on: return super(save_folder, slot)
	var result = super(save_folder, NEW)
	if result is int and result == OK and _whole(save_folder, NEW): _move(save_folder, slot)
	return result

func persistMetaState(slot: int = 0):
	super(NEW if on else slot)
	if not on: return
	var kind: String = CONST.BUILD_TYPE.find_key(GameWorld.buildType) # the game's file names begin with it
	var name := kind.to_lower()
	var new: String = SAVE_META4_FILE_TEMPLATE % (name + str(NEW))
	if _encrypted_whole(new): DirAccess.rename_absolute(new, SAVE_META4_FILE_TEMPLATE % (name + str(slot)))

## A damaged save is passed over here, before the game marks it as being loaded: that mark would keep it from trying the older ones.
func loadGame(baseFolder: String, slot: int = 0):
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
