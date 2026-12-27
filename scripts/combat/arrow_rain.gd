class_name ArrowRain
extends Node3D
## A marked circle, then a volley from above. Called by elite archers.

const DELAY := 0.85 ## warning time before the first volley
const VOLLEYS := 3 ## how many times arrows fall
const GAP := 0.28 ## seconds between volleys

var radius := 2.7 ## size of the circle
var damage := 10.0 ## per volley

var _t := 0.0 ## seconds since it appeared
var _fired := 0 ## volleys fallen so far
var _mark: MeshInstance3D ## the warning circle


## Draws the warning circle on the ground.
func _ready() -> void:
	_mark = Game.fx.make_telegraph(0, radius, Color("ff6a5a"))
	add_child(_mark)
	_mark.position.y = 0.06


## Fills the circle, then drops each volley and hurts the dragon if it is still inside.
func _physics_process(delta: float) -> void:
	_t += delta
	_mark.material_override.set_shader_parameter("progress", minf(_t / DELAY, 1.0))
	if _fired < VOLLEYS and _t >= DELAY + _fired * GAP:
		_fired += 1
		# Seven arrows land at random spots in the circle
		for i in 7:
			var a := randf() * TAU
			var at := global_position + Vector3(cos(a), 0, sin(a)) * sqrt(randf()) * radius
			Game.fx.beam(at + Vector3(0.5, 4.5, -0.6), at, Color("f6e9d2"), 0.14, 0.07)
			Game.fx.burst(at + Vector3.UP * 0.1, [Color("a87447"), Color("8f8791")], 2, 2.0, 0.08, 0.8, 14.0, 0.4, 0.05)
		Sfx.play("arrow_hit", -3.0, 0.2)
		if Game.player.gap_to(global_position) < radius - 0.2:
			Game.player.hurt(damage, global_position, 2.0)
	if _fired >= VOLLEYS and _t > DELAY + VOLLEYS * GAP:
		queue_free()
