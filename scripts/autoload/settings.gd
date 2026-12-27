extends Node
## Player preferences and the best run, saved to user://cinderling.cfg.

const PATH := "user://cinderling.cfg" ## where the settings file is saved
## Keys that must exist even if an older project.godot was saved over this one.
const KEYS := {&"bite": KEY_Q, &"gust": KEY_E, &"flame_wall": KEY_F, &"show_hitboxes": KEY_F3}

var music_volume := 0.6 ## 0 to 1
var sfx_volume := 0.8 ## 0 to 1
var screen_shake := true ## camera shake on or off
var blood := true ## blood effects on or off
var fullscreen := true ## fullscreen or window
var best_wave := 0 ## furthest wave reached
var best_kills := 0 ## kills in that run


## Restores any missing keys, then loads the saved settings.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for action: StringName in KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var key := InputEventKey.new()
			key.physical_keycode = KEYS[action]
			InputMap.action_add_event(action, key)
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		music_volume = cfg.get_value("audio", "music", music_volume)
		sfx_volume = cfg.get_value("audio", "sfx", sfx_volume)
		screen_shake = cfg.get_value("video", "shake", screen_shake)
		blood = cfg.get_value("video", "blood", blood)
		fullscreen = cfg.get_value("video", "fullscreen", fullscreen)
		best_wave = cfg.get_value("best", "wave", 0)
		best_kills = cfg.get_value("best", "kills", 0)
	apply()


## F11 switches between fullscreen and window.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_fullscreen"):
		fullscreen = not fullscreen
		apply()
		save()


## Puts the current settings into effect.
func apply() -> void:
	_set_bus("Music", music_volume)
	_set_bus("SFX", sfx_volume)
	# No window to change when running without a screen
	if DisplayServer.get_name() == "headless":
		return
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != want:
		DisplayServer.window_set_mode(want)


## Writes the settings and the best run to disk.
func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("video", "shake", screen_shake)
	cfg.set_value("video", "blood", blood)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("best", "wave", best_wave)
	cfg.set_value("best", "kills", best_kills)
	cfg.save(PATH)


## Records the run and returns true if it is a new best.
func submit_run(wave: int, kills: int) -> bool:
	var record := wave > best_wave or (wave == best_wave and kills > best_kills)
	if record:
		best_wave = wave
		best_kills = kills
		save()
	return record


## Sets the volume of a sound channel, creating it the first time.
func _set_bus(bus: String, volume: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i == -1:
		i = AudioServer.bus_count
		AudioServer.add_bus(i)
		AudioServer.set_bus_name(i, bus)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(i, volume <= 0.001)
