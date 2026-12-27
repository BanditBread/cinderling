class_name Cleric
extends Enemy
## Cleric (after level 10): a field healer in mail and a hooded robe. Stays behind the others, heals the
## worst wounded, and blesses the healthy so they take 45% less damage. Kill the cleric first, or the wave
## drags on. Backing away from you, it throws motes of light over its shoulder.
## Staggering one breaks its prayer. Left alone, it loses heart and slows down.
##
## Warpriests (elite) heal and bless everyone around them at once, and throw motes in threes.

@export var fear_distance := 7.5 ## backs away when the dragon is closer than this
@export var cast_reach := 8.5 ## how far heals and blessings reach
@export var heal_share := 0.30 ## of the target's max health
@export var bless_seconds := 6.0 ## how long a blessing lasts
@export var cast_pause := 2.4 ## seconds between prayers
@export var mote_pause := 1.9 ## seconds between motes
@export var mote_speed := 10.0 ## metres per second
@export var mote_range := 9.5 ## farthest throw

var _rest := 1.0 ## time until the next prayer
var _throw := 1.2 ## time until the next mote
var _target: Enemy ## soldier being prayed for
var _healing := true ## true for a heal, false for a blessing


## Looks like a cleric.
func _model_kind() -> StringName:
	return &"cleric"


## Prays for allies, throws motes, and stays behind the others.
func _think(delta: float) -> Vector3:
	_rest -= delta
	var to := to_player()
	var dist := Game.player.gap_to(global_position)
	# Everyone except other clerics
	var flock := Game.world.allies_near(global_position, 40.0, self).filter(func(e: Enemy) -> bool: return not e is Cleric)
	if _rest <= 0.0 and dist > 2.5:
		_choose(flock)
		if _target:
			_begin_attack()
			return Vector3.ZERO
	_throw -= delta
	if _throw <= 0.0 and dist < mote_range and can_see_player():
		_throw = mote_pause * randf_range(0.8, 1.2)
		_throw_mote(to)
	var alone := flock.is_empty()
	var want := Vector3.ZERO
	if not alone:
		# Stand on the far side of the flock from the dragon.
		var middle := Vector3.ZERO
		for e: Enemy in flock:
			middle += e.global_position
		middle /= flock.size()
		var behind := middle + (middle - Game.player.global_position).normalized() * 3.5
		behind.x = clampf(behind.x, -Arena.half.x + 1.5, Arena.half.x - 1.5)
		behind.z = clampf(behind.z, -Arena.half.y + 1.5, Arena.half.y - 1.5)
		var go := behind - global_position
		go.y = 0.0
		want = go.normalized() * clampf(go.length() * 0.5, 0.0, 1.0)
	# Too close: back away while circling
	if dist < fear_distance:
		want -= to.normalized() * (1.0 + (fear_distance - dist) * 0.35)
		want += to.normalized().cross(Vector3.UP) * _orbit * 0.5
	want = want.limit_length(1.0)
	_face(to if dist < mote_range else (want if want.length() > 0.3 else to), delta, 8.0)
	return steer(want) * move_speed * (0.62 if alone else 1.0)


## Thrown without breaking stride.
func _throw_mote(to: Vector3) -> void:
	var p := Game.player
	var ahead := to + Vector3(p.velocity.x, 0, p.velocity.z) * (to.length() / mote_speed) * 0.4
	model.cast()
	Sfx.play("bolt", -14.0, 0.1, 1.7)
	for i in 3 if elite else 1:
		var d := ahead.normalized().rotated(Vector3.UP, (i - 1) * 0.22 if elite else 0.0)
		Game.world.spawn_bolt(global_position + Vector3.UP * 0.95 + d * 0.5, d * mote_speed, attack_damage(), true)


## Picks the worst wounded ally to heal, or the toughest one to bless.
func _choose(flock: Array) -> void:
	_target = null
	var worst := 0.8
	for e: Enemy in flock:
		if e.global_position.distance_to(global_position) > cast_reach:
			continue
		var share := e.health / e.max_health
		if share < worst:
			worst = share
			_target = e
	_healing = _target != null
	if _target:
		return
	var best := 0.0
	for e: Enemy in flock:
		if e.is_blessed() or e.global_position.distance_to(global_position) > cast_reach:
			continue
		if e.max_health > best:
			best = e.max_health
			_target = e


## Starts praying, with a green or golden light.
func _begin_attack() -> void:
	super()
	model.charging = true
	model.spell_color = Color("d8ffb0") if _healing else Color("ffe9a0")
	Sfx.play("pray", -8.0)


## Keeps praying, unless the target dies.
func _windup(delta: float) -> void:
	model.charge = state_t / windup_time
	if not is_instance_valid(_target) or not _target.is_alive():
		_cancel_attack()
		_enter(State.MOVE)
		return
	_face(_target.global_position - global_position, delta, 8.0)
	if randf() < delta * 18.0:
		var f := randf()
		Game.fx.ember(global_position.lerp(_target.global_position, f) + Vector3.UP * 1.3, model.spell_color, 0.6, 0.09, 0.4)


## Finishes the prayer. Elites reach everyone nearby.
func _strike() -> void:
	_cancel_attack()
	_rest = cast_pause * randf_range(0.8, 1.2)
	var who: Array[Enemy] = [_target]
	if elite:
		who = Game.world.allies_near(global_position, cast_reach, self)
		Game.fx.ring(global_position, cast_reach, model.spell_color, 0.5)
	Sfx.play("heal", -4.0, 0.05, 0.85)
	for e in who:
		if not is_instance_valid(e) or not e.is_alive():
			continue
		Game.fx.beam(global_position + Vector3.UP * 2.0, e.global_position + Vector3.UP * 1.0, model.spell_color, 0.45)
		if _healing or elite:
			if e.health < e.max_health:
				e.mend(e.max_health * heal_share * (0.6 if elite else 1.0))
		if not _healing or elite:
			e.bless(bless_seconds)


## Stops praying. An interrupted prayer costs some time.
func _cancel_attack() -> void:
	model.charging = false
	model.charge = 0.0
	if state == State.WINDUP and state_t < windup_time:
		_rest = cast_pause * 0.7
