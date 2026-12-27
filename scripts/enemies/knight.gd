class_name Knight
extends Enemy
## Knight: heavily plated, quicker than he looks, and hits like a gate. Fire cooks him in his armour.
## The wedge on the ground shows exactly where the swing will land.
##
## Sers (elite) lower their shield and charge in a straight line.
## Step aside: if they run into stone, they are stunned and wide open.

const HALF_ANGLE := 0.95 ## half the width of a swing, in radians
const CHARGE_WINDUP := 0.8 ## seconds of warning before a charge
const CHARGE_SPEED := 14.0 ## metres per second
const CHARGE_TIME := 0.95 ## longest charge, in seconds

var _warning: MeshInstance3D ## warning on the ground
var _charge_dir := Vector3.ZERO ## direction of the charge
var _charge_hit := false ## already hit the dragon this charge


## Looks like a knight.
func _model_kind() -> StringName:
	return &"knight"


## Raises the sword and draws the warning wedge.
func _begin_attack() -> void:
	super()
	_warning = Game.fx.make_telegraph(1, attack_range + 0.3, Color("ff5a4a"), HALF_ANGLE)
	Game.fx.add_child(_warning)
	_place_warning()
	Sfx.play("raise", -10.0)


## Keeps the wedge in front of the knight.
func _windup(delta: float) -> void:
	super(delta)
	_place_warning()


## Moves and fills the warning wedge.
func _place_warning() -> void:
	if _warning:
		_warning.global_position = Vector3(global_position.x, 0.05, global_position.z)
		_warning.rotation.y = rotation.y
		_warning.material_override.set_shader_parameter("progress", state_t / windup_time)


## Swings the sword.
func _strike() -> void:
	_cancel_attack()
	velocity += facing * 4.5
	Sfx.play("swing", -3.0, 0.1, 0.75)
	Game.fx.slash(global_position + Vector3.UP * 0.7, rotation.y, attack_range * 0.4, attack_range + 0.3, HALF_ANGLE,
		Color("f4fbff"), Color("8fb0d8"), false, 1.0, 0.18)
	Game.fx.burst(global_position + facing * attack_range * 0.8, [Color("8f8791"), Color("b8aea6")], 8, 3.0, 0.1, 0.6)
	if _melee_hit(attack_range + 0.3, HALF_ANGLE, attack_damage(), 9.0):
		Game.shake(0.2)


# --- the charge --------------------------------------------------------------------------------

## Charges from mid range with a clear path.
func _wants_special() -> bool:
	var gap := Game.player.gap_to(global_position)
	return gap > 2.2 and gap < 13.0 and can_see_player()


## Lowers the shield and draws the charge lane.
func _begin_special() -> void:
	_charge_hit = false
	var length := CHARGE_SPEED * CHARGE_TIME
	_warning = Game.fx.make_telegraph(3, length, Color("ff5a4a"))
	_warning.scale = Vector3(body_radius + 0.55, 1, length)
	Game.fx.add_child(_warning)
	_aim_charge()
	Sfx.play("raise", -4.0, 0.05, 0.7)


## Keeps the charge lane in front of the knight.
func _aim_charge() -> void:
	if _warning:
		_warning.global_position = Vector3(global_position.x, 0.05, global_position.z)
		_warning.rotation.y = rotation.y
		_warning.material_override.set_shader_parameter("progress", state_t / CHARGE_WINDUP)


## Aims, then runs straight ahead until something stops him.
func _special(delta: float) -> Vector3:
	if state_t < CHARGE_WINDUP:
		if state_t < CHARGE_WINDUP * 0.7:
			_face(to_player(), delta, 8.0)
		_charge_dir = facing
		_aim_charge()
		if randf() < delta * 14.0:
			Game.fx.burst(global_position - facing * 0.5, [Color("8f8791")], 2, 2.0, 0.1, 0.5)
		return -facing * 0.6
	if _warning:
		_cancel_attack()
		Sfx.play("charge_run", -1.0)
	model.running = true
	if randf() < delta * 40.0:
		Game.fx.burst(global_position, [Color("8f8791"), Color("b8aea6")], 2, 2.2, 0.13, 0.5)
	# Ran into the dragon
	if not _charge_hit and Game.player.gap_to(global_position + _charge_dir * 0.3) < body_radius + 0.35:
		_charge_hit = true
		if Game.player.hurt(attack_damage() * 1.25, global_position - _charge_dir, 13.0, self):
			Game.shake(0.4)
			Sfx.play("slam", -2.0)
	# Ran into stone: stunned
	if is_on_wall() and state_t > CHARGE_WINDUP + 0.08:
		Game.fx.burst(global_position + _charge_dir * 0.6 + Vector3.UP, [Color("8e8698"), Color("575170"), VoxelModel.glow(Color("ffe27a"))], 26, 5.0, 0.13)
		Game.shake(0.45)
		Sfx.play("slam", 0.0, 0.05, 0.8)
		Game.pop(global_position + Vector3.UP * 2.6, "Stunned", Color("ffe27a"))
		_stun_for = 1.9
		_enter(State.STUNNED)
		return Vector3.ZERO
	if Arena.lava_gap(global_position + _charge_dir * 1.1) < 0.2:
		_enter(State.RECOVER) # digs his heels in at the rim
		return Vector3.ZERO
	if state_t > CHARGE_WINDUP + CHARGE_TIME:
		_enter(State.RECOVER)
		return Vector3.ZERO
	return _charge_dir * CHARGE_SPEED


## Removes the warning.
func _cancel_attack() -> void:
	if _warning:
		_warning.queue_free()
		_warning = null
