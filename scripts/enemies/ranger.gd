class_name Ranger
extends Bowman
## Ranger (after level 10): no use for cover. Reads the dragon and dashes out of the way of claws, fire and
## lunges, loosing another fast arrow the moment its feet touch the ground.
## The dash needs a moment to recover: bait it out, then strike.
##
## Pathfinders (elite) hold two dashes and shoot in threes.


## Bowman settings that make a ranger: faster arrows, longer dashes, no cover.
func _init() -> void:
	keep_distance = 9.0
	danger_distance = 3.8
	arrow_speed = 21.0
	shot_pause = 1.2
	lead = 0.85
	draw_speed = 0.75
	likes_cover = 0.0
	dash_every = 2.6
	dash_distance = 4.4
	swift_arrows = true


## Elites hold two dashes.
func _ready() -> void:
	super()
	if elite:
		_max_dashes = 2.0
		_dashes = 2.0


## Looks like a ranger.
func _model_kind() -> StringName:
	return &"ranger"


## Gold aiming line.
func _line_color() -> Color:
	return Color("ffd24a")


## Too close, standing in the line of fire, or about to be run down.
func _in_danger(dist: float) -> bool:
	var p := Game.player
	if dist < danger_distance:
		return true
	if p.in_fire(global_position, 1.6, 2.0):
		return true
	# The dragon is lunging this way
	if p.is_lunging() and dist < 6.5:
		var v := Vector3(p.velocity.x, 0, p.velocity.z).normalized()
		return v.dot((global_position - p.global_position).normalized()) > 0.6
	return false


## Leaves a blur behind while dashing.
func _keep_dashing(delta: float) -> Vector3:
	if randf() < delta * 60.0:
		Game.fx.burst(global_position + Vector3.UP * 0.7, [Color("d8a548"), Color("5b4436")], 1, 0.4, 0.12, 0.2, 0.0, 0.3, 0.2)
	return super(delta)
