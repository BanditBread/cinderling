class_name Bowman
extends Enemy
## The shared brain of archers and rangers. Never stands still: circles the dragon, draws the bow while
## walking, leads its shots and looses as soon as the line is clear.
##
## Two or three times a second it looks over the ground nearby and picks the best place to be:
## the right distance, a clear shot, out of the fire, not crowding other bowmen, and with stone at hand.

@export var keep_distance := 8.0 ## favourite distance from the dragon
@export var danger_distance := 3.6 ## closer than this, it backs off
@export var arrow_speed := 15.0 ## metres per second
@export var shot_pause := 0.8 ## between loosing one arrow and drawing the next
@export_range(0, 1) var lead := 0.5 ## how well it predicts where you will be
@export var draw_speed := 0.62 ## share of walking speed while the bow is drawn
@export var likes_cover := 1.0 ## how much it values stone nearby
@export var dash_every := 4.5 ## seconds to regain a dash
@export var dash_distance := 2.4 ## metres per dash
@export var swift_arrows := false ## fast arrows with a trail

const DASH_TIME := 0.24 ## seconds a dash lasts
const RANGE := 14.0 ## farthest shot
const LINE := 10.0 ## length of the aiming line on the ground

var _goal := Vector3.ZERO ## where it is walking to
var _rethink := 0.0 ## time until it picks a new spot
var _draw := -1.0 ## 0..1 while drawing, -1 when the bow is down
var _rest := 0.6 ## time until it may draw again
var _blind := 0.0 ## seconds without a clear shot
var _side := 1.0 ## which way it circles
var _dashes := 1.0 ## dashes ready
var _max_dashes := 1.0 ## most dashes it can hold
var _dash_t := 0.0 ## time left in the current dash
var _dash_dir := Vector3.ZERO ## direction of the dash
var _warning: MeshInstance3D ## aiming line on the ground


## Starts with a random circling direction and a short wait.
func _ready() -> void:
	super()
	_side = [-1.0, 1.0].pick_random()
	_rest = randf_range(0.2, 0.8)
	_goal = entry_point


## Regains dashes over time.
func _physics_process(delta: float) -> void:
	_dashes = minf(_dashes + delta / dash_every, _max_dashes)
	super(delta)


## Dodges, aims, draws and walks, all at once.
func _think(delta: float) -> Vector3:
	var to := to_player()
	var dist := Game.player.gap_to(global_position)
	if _dash_t > 0.0:
		return _keep_dashing(delta)
	_rest -= delta
	_rethink -= delta
	if _in_danger(dist) and _try_dash(to):
		return Vector3.ZERO
	var aimed := _aim_dir()
	_face(aimed, delta, 13.0)
	var clear := _clear_shot()
	_blind = 0.0 if clear else _blind + delta
	if _draw >= 0.0:
		_pull(delta, clear)
	elif _rest <= 0.0 and clear and dist < RANGE and facing.dot(aimed.normalized()) > 0.85:
		# Start drawing and show the aiming line
		_draw = 0.0
		_warning = Game.fx.make_telegraph(2, 1.0, _line_color())
		_warning.scale = Vector3(0.05, 1, LINE)
		_warning.material_override.set_shader_parameter("world_radius", LINE)
		Game.fx.add_child(_warning)
		Sfx.play("draw", -12.0, 0.08, 1.0 if not swift_arrows else 1.3)
	var go := _goal - global_position
	go.y = 0.0
	# Arrived, or time to look for a better spot
	if _rethink <= 0.0 or go.length() < 0.45:
		_choose_ground()
		go = _goal - global_position
		go.y = 0.0
	if _blind > 1.0:
		go = to # Lost sight of you: walk round the stone, do not wait behind it
	var hurry := 1.25 if dist < danger_distance else 1.0
	return steer(go) * move_speed * (draw_speed if _draw >= 0.0 else hurry) * clampf(go.length() * 1.5, 0.35, 1.0)


# --- shooting ----------------------------------------------------------------------------------

## Colour of the aiming line.
func _line_color() -> Color:
	return Color("ff6a5a")


## Where to shoot so the arrow and the dragon arrive together.
func _aim_dir() -> Vector3:
	var p := Game.player
	var at := p.body_point(global_position)
	var travel := at.distance_to(global_position) / arrow_speed
	var ahead := at + Vector3(p.velocity.x, 0, p.velocity.z).limit_length(8.0) * travel * lead
	var d := ahead - global_position
	d.y = 0.0
	return d


## Is there really a free line for an arrow, as wide as an arrow, from the bow to the dragon?
func _clear_shot() -> bool:
	var to := to_player()
	if to.length() < 0.1:
		return true
	var side := to.normalized().cross(Vector3.UP) * 0.16
	var space := get_world_3d().direct_space_state
	for off: Vector3 in [side, -side]:
		var a := global_position + Vector3.UP * 0.75 + off
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(a, a + to, 1)):
			return false
	return true


## Draws the bow. Lets go of the arrow when it is fully drawn.
func _pull(delta: float, clear: bool) -> void:
	_draw += delta / maxf(windup_time, 0.1)
	model.drawing = clampf(_draw, 0.0, 1.0)
	# Lost the shot: lower the bow and move
	if not clear and _blind > 0.2:
		_cancel_attack()
		_rest = 0.15
		_rethink = 0.0
		return
	_warning.global_position = Vector3(global_position.x, 0.05, global_position.z) + facing * 0.6
	_warning.rotation.y = rotation.y
	_warning.material_override.set_shader_parameter("progress", clampf(_draw, 0.0, 1.0))
	if _draw >= 1.0:
		_cancel_attack()
		_rest = shot_pause * randf_range(0.75, 1.25)
		_rethink = minf(_rethink, 0.1)
		_loose()


## Fires one arrow, or three for elites.
func _loose() -> void:
	Sfx.play("arrow", -6.0, 0.08, 1.0 if not swift_arrows else 1.25)
	model.loose()
	var shots := 3 if elite else 1
	for i in shots:
		var dir := facing.rotated(Vector3.UP, (i - (shots - 1) * 0.5) * 0.17)
		Game.world.spawn_arrow(global_position + Vector3.UP * 0.75 + dir * 0.6, dir * arrow_speed, attack_damage(), swift_arrows)


## Lowers the bow and removes the aiming line.
func _cancel_attack() -> void:
	_draw = -1.0
	model.drawing = 0.0
	if _warning:
		_warning.queue_free()
		_warning = null


# --- choosing where to stand -------------------------------------------------------------------

## Collects spots nearby, scores them, and walks to the best one.
func _choose_ground() -> void:
	_rethink = randf_range(0.35, 0.6)
	if randf() < 0.18:
		_side = -_side
	var p := Game.player
	var here := global_position
	var spots: Array[Vector3] = []
	var turn := randf() * TAU
	# Eight directions, near and far
	for i in 8:
		var a := turn + i * TAU / 8.0
		spots.append(here + Vector3(cos(a), 0, sin(a)) * (2.2 if i % 2 else 4.0))
	# Either side of nearby stone, where one step gives a shot and one step back hides
	for s in Arena.stones:
		if s.global_position.distance_to(here) > 8.0:
			continue
		var away := s.global_position - p.body_point(s.global_position)
		away.y = 0.0
		away = away.normalized()
		var across := away.cross(Vector3.UP) * (s.radius + 0.75)
		spots.append(s.global_position + away * 0.7 + across)
		spots.append(s.global_position + away * 0.7 - across)
	var best := here
	var top := -INF
	for spot in spots:
		var score := _judge(spot, here)
		if score > top:
			top = score
			best = spot
	_goal = Vector3(best.x, 0, best.z)


## Scores a spot. Higher is better.
func _judge(spot: Vector3, here: Vector3) -> float:
	if not Arena.contains(spot, 1.1) or not Arena.is_open(spot, body_radius + 0.2):
		return -INF
	var p := Game.player
	var gap := p.gap_to(spot)
	# Close to the favourite distance
	var score := -absf(gap - keep_distance) * 0.45
	if gap < danger_distance + 0.8:
		score -= 5.0
	var to := p.body_point(spot) - spot
	to.y = 0.0
	var up := Vector3.UP * 0.7
	var space := get_world_3d().direct_space_state
	# A clear shot from there
	if space.intersect_ray(PhysicsRayQueryParameters3D.create(spot + up, spot + to + up, 1)).is_empty():
		score += 2.6
	if not _clear_line(spot):
		score -= 2.0 # cannot walk there in a straight line
	# Lava or fire in the way
	if Arena.lava_between(here, spot) or FlameWall.between(here, spot):
		score -= 5.0
	# Stone at hand
	for s in Arena.stones:
		if s.gap_to(spot) < 1.3:
			score += 0.7 * likes_cover
			break
	# Too close to another bowman
	for e in Game.world.living_enemies():
		if e != self and e is Bowman and (e.global_position.distance_to(spot) < 2.2 or (e as Bowman)._goal.distance_to(spot) < 1.6):
			score -= 1.4
	# Out of the way of the fire, or where the fire is pointing
	var off := -to.normalized()
	if p.look().dot(off) > 0.9 and gap < p.fire_reach():
		score -= 3.5 if p.breathing else 0.8
	# Keep circling rather than going back and forth
	var step := (spot - here).normalized()
	score += 0.8 * step.dot(off.cross(Vector3.UP) * _side)
	return score + randf() * 0.5


# --- getting out of the way --------------------------------------------------------------------

## True when it should dash away.
func _in_danger(dist: float) -> bool:
	return dist < danger_distance * 0.75


## Starts a dash if one is ready and there is room. True if it did.
func _try_dash(to: Vector3) -> bool:
	if _dashes < 1.0 or state != State.MOVE:
		return false
	# Sideways and back, whichever way has room.
	var away := -to.normalized()
	var best := Vector3.ZERO
	var score := -INF
	for a: float in [0.0, 0.7, -0.7, 1.3, -1.3]:
		var d := away.rotated(Vector3.UP, a)
		var end := global_position + d * dash_distance
		if not Arena.contains(end, 0.8) or not _clear_line(end) or Arena.lava_between(global_position, end) or FlameWall.between(global_position, end):
			continue
		var s := Game.player.gap_to(end) + randf() * 1.5
		if s > score:
			score = s
			best = d
	if best == Vector3.ZERO:
		return false
	_cancel_attack()
	_dashes -= 1.0
	_dash_dir = best
	_dash_t = DASH_TIME
	Sfx.play("dash", -7.0 if dash_distance > 3.0 else -13.0)
	Game.fx.burst(global_position + Vector3.UP * 0.2, [Color("b8aea6"), Color("6b5d63")], 8, 2.6, 0.1, 0.5, 8.0, 0.4)
	return true


## Moves the dash along.
func _keep_dashing(delta: float) -> Vector3:
	_dash_t -= delta
	model.crouch = 0.6
	velocity = _dash_dir * dash_distance / DASH_TIME
	if _dash_t <= 0.0:
		model.crouch = 0.0
		velocity = Vector3.ZERO
		_rest = minf(_rest, 0.05) # an arrow the moment the feet touch the ground
		_rethink = 0.0
	return _dash_dir * dash_distance / DASH_TIME / speed_mult()
