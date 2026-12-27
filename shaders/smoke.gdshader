shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, blend_mix;
// Smoke drifting over the lair in stepped, dithered banks. Thin over the fight, thick at the edges.

uniform vec3 tint : source_color = vec3(0.16, 0.11, 0.14); // dark smoke
uniform vec3 lit : source_color = vec3(0.46, 0.20, 0.13); // smoke lit by fire
uniform vec2 half_size = vec2(17.0, 13.0); // the walls
uniform float density = 0.5; // overall thickness
uniform float px = 6.0; // smoke pixels per world unit
varying vec3 wpos; // position in the arena

// A fixed random number for a position.
float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// Soft random blobs.
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// Works out where in the arena each pixel is.
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Lets three layers of blobs drift by, thicker toward the walls.
void fragment() {
	vec2 cell = floor(wpos.xz * px);
	vec2 p = cell / px;
	float t = floor(TIME * 10.0) / 10.0;
	vec2 drift = vec2(t * 0.55, -t * 0.22);
	float n = noise(p * 0.16 + drift * 0.16) * 0.55 + noise(p * 0.37 + drift * 0.42 + 9.0) * 0.30 + noise(p * 0.9 + drift + 40.0) * 0.15;
	float edge = max(abs(p.x) / half_size.x, abs(p.y) / half_size.y);
	float thick = mix(0.16, 1.0, smoothstep(0.45, 1.15, edge)) * density;
	float bayer = mod(cell.x * 2.0 + mod(cell.y, 2.0) * 3.0, 4.0) / 4.0;
	float a = smoothstep(0.46, 0.78, n);
	a = floor(a * 4.0 + bayer * 0.6) / 4.0;
	ALBEDO = mix(tint, lit, step(0.62, n) * 0.5);
	ALPHA = clamp(a * thick, 0.0, 0.62);
}
