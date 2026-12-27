shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, blend_mix;
// The claw swipe. UV.x runs along the arc (0 = start of the swing), UV.y from inner to outer edge.

uniform vec3 hot : source_color = vec3(1.0, 0.95, 0.75); // colour at the front of the swing
uniform vec3 cool : source_color = vec3(1.0, 0.45, 0.15); // colour of the trail
uniform float t : hint_range(0.0, 1.0) = 0.0; // progress of the swing
uniform float marks = 3.0; // number of claw streaks

// Sweeps the streaks along the arc, then fades them.
void fragment() {
	float head = t * 1.75;
	float behind = head - UV.x;
	float trail = clamp(1.0 - behind / 0.8, 0.0, 1.0) * step(0.0, behind);
	float claw = abs(fract(UV.y * marks) - 0.5) * 2.0;     // separate talon streaks
	float taper = sin(clamp(UV.x, 0.0, 1.0) * PI);
	float body = step(claw, 0.25 + trail * 0.6 * taper);
	float a = body * step(0.22, trail) * step(0.02, taper);
	ALBEDO = mix(cool, hot, step(0.62, trail));
	ALPHA = a * (1.0 - smoothstep(0.7, 1.0, t));
}
