extends Node
## Shared references and signals, so systems can talk without knowing each other's scene paths.

@warning_ignore_start("unused_signal") # Emitted and heard by other scripts.
signal wave_started(number: int, title: String, hint: String) ## a wave begins, with its banner text
signal wave_cleared(number: int) ## the last soldier of a wave has fallen
signal enemy_killed(enemy: Enemy) ## any soldier dies
signal player_died ## the dragon falls
signal number_popped(at: Vector3, text: String, color: Color, big: bool) ## a floating number should appear
@warning_ignore_restore("unused_signal")

var world: GameWorld ## the arena currently in play
var player: Dragon ## the dragon
var fx: Fx ## sparks, bursts and flashes

var wave := 0 ## current wave, which is also the dragon's level
var kills := 0 ## soldiers killed this run
var run_time := 0.0 ## seconds played this run
var practice := false ## started above level 1, so it does not count as a best run

## Where the mouse points on the arena floor. Main updates this every frame.
var aim_point := Vector3.ZERO

var _hitstop_id := 0 ## newest freeze, so an older one can't end it early


## Clears the counters for a fresh run.
func reset_run() -> void:
	wave = 0
	kills = 0
	run_time = 0.0
	Engine.time_scale = 1.0


## A few frames of near-freeze that make heavy hits land.
func hitstop(seconds: float) -> void:
	_hitstop_id += 1
	var id := _hitstop_id
	Engine.time_scale = 0.06
	# Real-time timer, so the freeze itself doesn't slow it down
	await get_tree().create_timer(seconds, true, false, true).timeout
	if id == _hitstop_id:
		Engine.time_scale = 1.0


## Shakes the camera, unless the player turned that off.
func shake(amount: float) -> void:
	if world and Settings.screen_shake:
		world.camera_rig.add_shake(amount)


## Shows a floating number or word at a point in the arena.
func pop(at: Vector3, text: String, color := Color.WHITE, big := false) -> void:
	number_popped.emit(at, text, color, big)
