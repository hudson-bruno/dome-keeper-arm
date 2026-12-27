extends AudioStream
## Stands in for one of the game's music tracks and loads the real one only when it is played; it is freed again after playing.
## The game holds the tracks of all keepers from the start: 34 MB and several seconds of loading. The converter puts these in place.
@export var track := ""
var loop: bool:
	get: return _real().loop
	set(value): _real().loop = value
var _playing: WeakRef
var _asked := false

func _real() -> AudioStream:
	var real: AudioStream = _playing.get_ref() if _playing else null
	if real == null:
		real = ResourceLoader.load_threaded_get(track) if _asked else load(track)
		_asked = false
		_playing = weakref(real)
	return real

## Godot asks for this when a player gets the stream, a moment before it plays: the time to start loading in the background.
func _get_parameter_list() -> Array[Dictionary]:
	if not _asked and track and (_playing == null or _playing.get_ref() == null): _asked = ResourceLoader.load_threaded_request(track) == OK
	return []

func _instantiate_playback() -> AudioStreamPlayback: return _real().instantiate_playback()
func _get_length() -> float: return _real().get_length()
func _get_stream_name() -> String: return track.get_file()
func _is_monophonic() -> bool: return false
