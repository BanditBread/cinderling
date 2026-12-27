shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;
// Small blood marks on the floor. INSTANCE_CUSTOM: x = when it landed, y = random seed.

uniform float clock = 0.0; // seconds since the start
uniform vec3 wet : source_color = vec3(0.42, 0.05, 0.10); // fresh colour
uniform vec3 dry : source_color = vec3(0.20, 0.06, 0.12); // dried colour
uniform float stay = 7.0; // seconds until it is gone

varying float age; // seconds since it landed
varying float seed; // random shape

// A fixed random number for a position.
float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// Reads when it landed and which shape it has.
void vertex() {
	age = clock - INSTANCE_CUSTOM.x;
	seed = INSTANCE_CUSTOM.y;
}

// Draws a ragged blot that dries and fades.
void fragment() {
	vec2 cell = floor(UV * 9.0);
	vec2 c = (cell - 4.0) / 4.5;
	float edge = 0.62 + 0.35 * (hash(cell + seed) - 0.5) + 0.25 * sin(atan(c.y, c.x) * 3.0 + seed);
	float blot = step(length(c), edge * 0.8);
	float drop = step(0.90, hash(cell * 1.7 + seed)) * step(length(c), 1.05);
	ALBEDO = mix(wet, dry, clamp(age / 3.0, 0.0, 1.0));
	ALPHA = max(blot, drop) * 0.62 * (1.0 - smoothstep(stay * 0.55, stay, age));
}
