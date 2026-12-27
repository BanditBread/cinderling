class_name Footman
extends Enemy
## Foot soldier: fast, lightly armoured, dangerous in numbers. The spear reaches a long way,
## and the thrust carries the whole body forward, so backing straight up is not enough.
##
## Sergeants (elite) leap onto you from a distance, and rally the soldiers around them.

const LEAP_CROUCH := 0.45 ## seconds crouching before the leap
const LEAP_AIR := 0.5 ## seconds in the air
const LEAP_RADIUS := 1.9 ## size of the landing

var _rallying := false ## true for the rally, false for the leap
var _from := Vector3.ZERO ## where the leap starts
var _land := Vector3.ZERO ## where it ends
var _mark: MeshInstance3D ## landing warning


## Looks like a foot soldier.
func _model_kind() -> StringName:
	return &"footman"


## Thrusts the spear with a step forward.
func _strike() -> void:
	velocity += facing * 7.0
	Sfx.play("swing", -9.0, 0.15, 1.2)
	_melee_hit(attack_range + 0.35, 0.6, attack_damage(), 3.5)


## Rallies with friends nearby, or leaps from mid range.
func _wants_special() -> bool:
	var gap := Game.player.gap_to(global_position)
	_rallying = Game.world.allies_near(global_position, 7.0, self).size() >= 2 and randf() < 0.45
	return _rallying or (gap > 1.4 and gap < 8.0)


## Picks where to land and marks it.
func _begin_special() -> void:
	if _rallying:
		Sfx.play("rally", -3.0)
		return
	_from = global_position
	var p := Game.player
	_land = p.body_point(global_position) + Vector3(p.velocity.x, 0, p.velocity.z) * 0.35
	_land.x = clampf(_land.x, -Arena.half.x + 1.0, Arena.half.x - 1.0)
	_land.z = clampf(_land.z, -Arena.half.y + 1.0, Arena.half.y - 1.0)
	for i in 8: # never plan to come down in lava
		if Arena.lava_gap(_land) > 0.5:
			break
		_land = _land.move_toward(global_position, 0.6)
	_mark = Game.fx.make_telegraph(0, LEAP_RADIUS, Color("ff5a4a"))
	Game.fx.add_child(_mark)
	_mark.global_position = Vector3(_land.x, 0.06, _land.z)


## Plays the rally, or the leap and landing.
func _special(delta: float) -> Vector3:
	if _rallying:
		model.crouch = 0.0
		if state_t >= 0.7:
			for ally in Game.world.allies_near(global_position, 7.5, self):
				ally.rally(6.0)
				Game.fx.beam(global_position + Vector3.UP * 1.8, ally.global_position + Vector3.UP * 1.4, Color("ff6a4a"), 0.3, 0.08)
			rally(6.0)
			Game.fx.ring(global_position, 7.5, Color("ff6a4a"), 0.5)
			Game.pop(global_position + Vector3.UP * 2.6, "Charge!", Color("ffb09a"), true)
			_enter(State.RECOVER)
		return Vector3.ZERO
	# Crouch
	if state_t < LEAP_CROUCH:
		model.crouch = state_t / LEAP_CROUCH
		_face(_land - global_position, delta, 12.0)
		if _mark:
			_mark.material_override.set_shader_parameter("progress", state_t / (LEAP_CROUCH + LEAP_AIR))
		return Vector3.ZERO
	var f := (state_t - LEAP_CROUCH) / LEAP_AIR
	model.crouch = 0.0
	model.hop = sin(clampf(f, 0.0, 1.0) * PI) * 2.4
	if _mark:
		_mark.material_override.set_shader_parameter("progress", (state_t) / (LEAP_CROUCH + LEAP_AIR))
	# In the air
	if f < 1.0:
		return (_land - _from) / LEAP_AIR
	# Landed
	_cancel_attack()
	Game.fx.burst(global_position + Vector3.UP * 0.1, [Color("b8aea6"), Color("8f8791"), Color("6a6480")], 26, 5.5, 0.14, 0.6, 14.0, 0.7)
	Game.fx.ring(global_position, LEAP_RADIUS * 1.2, Color("ffd9a0"), 0.3)
	Game.shake(0.3)
	Sfx.play("slam", -1.0)
	if Game.player.gap_to(global_position) < LEAP_RADIUS:
		Game.player.hurt(attack_damage() * 1.6, global_position, 8.0, self)
	_enter(State.RECOVER)
	return Vector3.ZERO


## Back on the ground, warning removed.
func _cancel_attack() -> void:
	model.hop = 0.0
	if _mark:
		_mark.queue_free()
		_mark = null
