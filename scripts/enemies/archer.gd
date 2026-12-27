class_name Archer
extends Bowman
## Archer: works in a loose ring around you, uses stone when there is some, and shoots on the move.
## Hops back if you get close. Claws can swat the arrows. See Bowman for how it thinks.
##
## Marksmen (elite) shoot in threes, and call down a rain of arrows on open ground.


## Archers get better as the siege goes on: quicker to shoot again, and better at leading a target.
func _ready() -> void:
	super()
	var skill := clampf(Game.wave / 25.0, 0.0, 1.0)
	lead = lerpf(0.25, 0.75, skill)
	shot_pause = lerpf(1.2, 0.65, skill)


## Looks like an archer.
func _model_kind() -> StringName:
	return &"archer"


# --- arrow rain --------------------------------------------------------------------------------

const RAIN_RADIUS := 2.7 ## size of the marked circle
const RAIN_AIM := 0.7 ## seconds spent aiming at the sky

var _rain_at := Vector3.ZERO ## where the arrows will fall


## Rains arrows whenever the dragon is in range.
func _wants_special() -> bool:
	return Game.player.gap_to(global_position) < 14.0


## Picks a spot slightly ahead of the dragon.
func _begin_special() -> void:
	var p := Game.player
	_rain_at = p.global_position + Vector3(p.velocity.x, 0, p.velocity.z) * 0.4
	Sfx.play("draw", -8.0, 0.05, 0.8)


## Aims upward, then calls down the arrows.
func _special(delta: float) -> Vector3:
	_face(_rain_at - global_position, delta, 9.0)
	if state_t < delta * 1.5:
		model.set_pose(State.WINDUP)
	if state_t >= RAIN_AIM:
		Sfx.play("arrow", -2.0, 0.05, 0.8)
		Game.fx.burst(global_position + Vector3.UP * 1.6, [Color("a87447"), Color("f6e9d2")], 10, 2.0, 0.08, 5.0, 2.0, 0.6, 0.1)
		Game.world.spawn_rain(_rain_at, RAIN_RADIUS, attack_damage() * 0.8)
		_enter(State.RECOVER)
	return Vector3.ZERO
