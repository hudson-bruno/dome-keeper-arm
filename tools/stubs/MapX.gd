extends "res://content/map/Map.gd"
## The game's own map, with the work for one broken tile spread over three frames: the tile goes at once, what lies behind it is
## uncovered in the next frame, and the small map pictures go to the graphics chip once, in the frame after that. The rock behind is there
## before the first physics step of that frame, so nothing can move into it, however slow the frames are, and code that asks for one of its
## tiles earlier gets it. Map.tscn uses this script (patch_pck.py). DK_SPREAD=0 turns it off.
## The small pictures of the map are sent into the textures that are there already; DK_REUSE=0 makes new ones, as in the game.
const PICTURES: Array[String] = ["damage", "hole", "rockFalloff"]
var port_spread := OS.get_environment("DK_SPREAD") != "0"
var port_reuse := OS.get_environment("DK_REUSE") != "0"
var _port_breaking := false
var _port_waiting := false
var _port_flooding := false
var _port_textures := false
var _port_frame := -1

func _init() -> void: process_physics_priority = -1000

func destroyTile(team, by, tile):
	_port_breaking = port_spread and is_inside_tree() and can_process()
	super(team, by, tile)
	_port_breaking = false

func floodRevealTiles(at_once := false):
	if _port_breaking and not at_once:
		_port_waiting = true
		return
	_port_waiting = false
	super(at_once)

func updateDirtyTextures():
	_port_textures = _port_breaking or _port_flooding
	if _port_textures: return
	if port_reuse:
		for picture in PICTURES: # each has an image, a texture and a mark that says it has changed
			if get(picture + "TextureIsDirty") and _port_send(get(picture + "Texture"), get(picture + "Image")): set(picture + "TextureIsDirty", false)
	super() # what could not be sent that way

## New pixels for a small map picture that is already on the graphics chip. The game makes a new one for every hit of the drill.
func _port_send(texture: ImageTexture, image: Image) -> bool:
	if texture.get_width() != image.get_width() or texture.get_height() != image.get_height() or texture.get_format() != image.get_format(): return false
	texture.update(image)
	texture.emit_changed() # PortBake waits for it
	return true

func _port_uncover() -> void:
	_port_flooding = port_spread
	floodRevealTiles()
	_port_flooding = false
	_port_frame = Engine.get_process_frames()

func _physics_process(_delta: float) -> void:
	if _port_waiting: _port_uncover()

func _process(delta):
	if _port_waiting: _port_uncover()
	elif _port_textures and _port_frame != Engine.get_process_frames(): updateDirtyTextures()
	super(delta)

func getTile(at):
	if _port_waiting and not tiles.has(at): _port_uncover()
	return super(at)

func isRevealed(at) -> bool:
	if _port_waiting: _port_uncover()
	return super(at)

func serialize() -> Dictionary:
	if _port_waiting: floodRevealTiles()
	return super()
