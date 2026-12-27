class_name FrostField
extends Node3D
## Frozen ground left by a mage. Hurts for as long as the dragon stands inside, and slows it.
## The cold stays in the limbs for LINGER seconds after getting out.
## Fire melts it, and the wing blast blows it away.

const LINGER := 1.6 ## seconds the slow lasts after leaving
const TICK := 0.4 ## seconds between hits

var radius := 2.6 ## size of the patch
var seconds := 5.5 ## how long it lasts
var damage := 5.0 ## per second

var _t := 0.0 ## seconds since it appeared
var _tick := 0.0 ## time until it hurts again
var _gone := false ## true once melted
var _disc: MeshInstance3D ## the icy circle on the ground


## Lays the frozen circle and grows the ice shards.
func _ready() -> void:
	add_to_group("frost")
	_disc = Game.fx.make_telegraph(0, radius, Color("a8e6ff"))
	_disc.material_override.set_shader_parameter("progress", 1.0)
	add_child(_disc)
	_disc.position.y = 0.04
	Game.fx.burst(global_position + Vector3.UP * 0.2, [VoxelModel.glow(Color("dff6ff"), 0.7), Color("8fc8e8"), Color("c4ecff")], 34, 4.0, 0.14, 0.9, 12.0, 0.8, radius * 0.5)
	# A few shards of ice standing in the patch
	var m := VoxelModel.new()
	m.jitter = 0.05
	for i in 9:
		var a := i * 2.4
		var r := (0.25 + 0.65 * fmod(i * 0.37, 1.0)) * radius / 0.08
		var at := Vector3(cos(a) * r, 0, sin(a) * r)
		m.spike(at, at + Vector3(sin(a * 3.0) * 1.5, 4.0 + fmod(i * 1.7, 4.0), cos(a * 2.0) * 1.5), 1.2, 0.5, Color("7fbfe6"), VoxelModel.glow(Color("e6faff"), 0.5))
	var mi := MeshInstance3D.new()
	mi.mesh = m.build_smooth(0.08, Vector3.ZERO, 0.25, 1)
	mi.material_override = VoxelModel.new_material()
	add_child(mi)
	mi.scale = Vector3(1, 0.05, 1)
	mi.create_tween().tween_property(mi, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Fades with time, melts faster in dragon fire, and chills and hurts the dragon inside.
func _physics_process(delta: float) -> void:
	if _gone:
		return
	_t += delta
	_disc.material_override.set_shader_parameter("fade", clampf((seconds - _t) * 1.5, 0.0, 1.0))
	if _t >= seconds:
		disperse()
		return
	var p := Game.player
	# Fire ages the patch six times faster
	if p.in_fire(global_position, radius * 0.8):
		_t += delta * 6.0
		if randf() < delta * 20.0:
			Game.fx.ember(global_position + Vector3(randf_range(-1, 1), 0.2, randf_range(-1, 1)) * radius * 0.6, Color("dff6ff"), 1.8, 0.12, 0.6)
	_tick -= delta
	if p.gap_to(global_position) < radius - 0.25:
		p.chill(0.55, LINGER)
		if _tick <= 0.0:
			_tick = TICK
			p.sting(damage * TICK)


## Removes the frost with a puff of ice.
func disperse() -> void:
	if _gone:
		return
	_gone = true
	Game.fx.burst(global_position + Vector3.UP * 0.2, [Color("c4ecff"), Color("8fc8e8")], 16, 2.5, 0.11, 0.6, 12.0, 0.6, radius * 0.5)
	queue_free()
