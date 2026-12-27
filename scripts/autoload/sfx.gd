extends Node
## Fire-and-forget sound effects, two looping channels, and music.
## Drop a .wav into res://assets/sfx and play it by name: Sfx.play("claw").

const VOICES := 20 ## how many sounds can overlap
const DIR := "res://assets/sfx/" ## folder the sounds live in

var _streams := {} ## sounds already loaded, by name
var _voices: Array[AudioStreamPlayer] = [] ## the players that share all short sounds
var _next := 0 ## which player is used next
var _loops := {} ## players for looping sounds, by name
var _music: AudioStreamPlayer ## the track playing now
var _outgoing: AudioStreamPlayer ## the last track, while it fades
var _dimmed := false ## true while music is quieter, for menus
var _last_played := {} ## when each sound last played, in milliseconds


## Creates the sound players.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_voices.append(p)
	_music = AudioStreamPlayer.new()
	_outgoing = AudioStreamPlayer.new()
	for p: AudioStreamPlayer in [_music, _outgoing]:
		p.bus = "Music"
		add_child(p)


## Loads a sound once and remembers it.
func _stream(sound: String) -> AudioStream:
	if not _streams.has(sound):
		var path := DIR + sound + ".wav"
		_streams[sound] = load(path) if ResourceLoader.exists(path) else null
	return _streams[sound]


## Plays a sound once, with a slightly random pitch so repeats don't sound identical.
func play(sound: String, volume_db := 0.0, pitch_jitter := 0.08, pitch := 1.0) -> void:
	var s := _stream(sound)
	if s == null:
		return
	# The same sound twice in a few milliseconds just gets louder, so skip it.
	var now := Time.get_ticks_msec()
	if now - int(_last_played.get(sound, -1000)) < 35:
		return
	_last_played[sound] = now
	var p := _voices[_next]
	_next = (_next + 1) % VOICES
	p.stream = s
	p.volume_db = volume_db
	p.pitch_scale = maxf(pitch * randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter), 0.05)
	p.play()


## Starts or stops a named loop (e.g. the fire breath roar).
func loop(sound: String, on: bool, volume_db := 0.0) -> void:
	var p: AudioStreamPlayer = _loops.get(sound)
	if p == null:
		if not on:
			return
		p = AudioStreamPlayer.new()
		p.bus = "SFX"
		p.stream = _looped(sound)
		add_child(p)
		_loops[sound] = p
	if on and not p.playing:
		p.volume_db = volume_db
		p.play()
	elif not on and p.playing:
		p.stop()


## Crossfades to another music track.
func music(track: String) -> void:
	var s := _looped(track)
	if _music.stream == s and _music.playing:
		return
	# The old track fades out under the new one.
	var old := _music
	_music = _outgoing
	_outgoing = old
	if old.playing:
		var tw := create_tween()
		tw.tween_property(old, "volume_db", -50.0, 0.9)
		tw.tween_callback(old.stop)
	_music.stream = s
	_music.volume_db = -10.0 if _dimmed else 0.0
	if s:
		_music.play()


## The battle theme for a dragon form, 0 to 5. Each one is faster and heavier than the last.
func battle_music(stage: int) -> void:
	music("music_battle" if stage <= 0 else "music_battle_%d" % (stage + 1))


## Makes the music quieter behind menus, or brings it back.
func music_dim(dim: bool) -> void:
	_dimmed = dim
	create_tween().tween_property(_music, "volume_db", -10.0 if dim else 0.0, 0.4)


## Silences every looping sound.
func stop_loops() -> void:
	for p: AudioStreamPlayer in _loops.values():
		p.stop()


## Returns a sound set to repeat forever.
func _looped(sound: String) -> AudioStream:
	var s := _stream(sound) as AudioStreamWAV
	if s and s.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
	return s
