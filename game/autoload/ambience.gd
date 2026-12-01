extends Node
## Ambient sound only, per the plan's audio rules: soft desert wind, generated
## in code so it costs no download. No music. Players can switch it off.

const MIX_RATE := 22050.0

var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _brown := 0.0
var _t := 0.0


func _ready() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.3
	_player = AudioStreamPlayer.new()
	_player.stream = gen
	_player.volume_db = -14.0
	add_child(_player)
	set_enabled(GameState.settings.get("ambience", true))


func set_enabled(on: bool) -> void:
	GameState.settings["ambience"] = on
	if on and not _player.playing:
		_player.play()
		_playback = _player.get_stream_playback()
	elif not on and _player.playing:
		_player.stop()
		_playback = null


func _process(_delta: float) -> void:
	if _playback == null:
		return
	var frames := _playback.get_frames_available()
	for i in frames:
		_t += 1.0 / MIX_RATE
		# Brown noise, slowly swelling in gusts.
		_brown = clampf(_brown + (randf() * 2.0 - 1.0) * 0.025, -1.0, 1.0) * 0.996
		var gust := 0.35 + 0.65 * absf(sin(_t * 0.31) * sin(_t * 0.117 + 1.3))
		var s := _brown * gust * 0.7
		_playback.push_frame(Vector2(s, s))
