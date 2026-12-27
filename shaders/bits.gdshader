shader_type spatial;
render_mode cull_back, specular_disabled, depth_draw_always;
// The same look as voxel.gdshader for small flying bits. Being drawn with the see-through things,
// after the ink pass, keeps them from turning into little black blobs.
//  - COLOR.rgb is the voxel's paint, with ambient occlusion already multiplied in.
//  - COLOR.a is "how lit": 1 = normal voxel, 0 = fully glowing voxel (eyes, embers, runes).
// Light is snapped to a few bands so 3D shading reads like pixel art.

uniform float flash : hint_range(0.0, 1.0) = 0.0; // white flash
uniform vec3 flash_color : source_color = vec3(1.0, 0.95, 0.85); // colour of that flash
uniform float heat : hint_range(0.0, 1.0) = 0.0; // burning glow
uniform vec3 heat_color : source_color = vec3(1.0, 0.45, 0.1); // colour of that glow
uniform float chill : hint_range(0.0, 1.0) = 0.0; // blue tint
uniform float aura : hint_range(0.0, 1.0) = 0.0; // rim light
uniform vec3 aura_color : source_color = vec3(1.0, 0.85, 0.4); // colour of that rim
uniform float glow_strength = 1.3; // brightness of glowing bits
uniform float bands = 5.0; // number of light steps

varying float v_glow; // how much this bit glows

// Converts colours for the renderer that expects linear values.
vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

// Reads the glow from the bit's colour.
void vertex() {
	v_glow = 1.0 - COLOR.a;
}

// Mixes paint, glow and effects.
void fragment() {
	// The Compatibility renderer works in sRGB here, Forward+ does not.
	vec3 c = OUTPUT_IS_SRGB ? COLOR.rgb : to_linear(COLOR.rgb);
	float flicker = 0.75 + 0.25 * sin(TIME * 13.0) * sin(TIME * 7.3 + 1.0);
	ALBEDO = mix(c, vec3(0.0), v_glow * 0.6);
	EMISSION = c * v_glow * glow_strength;
	EMISSION += heat_color * heat * flicker * 0.4;
	// Frost: drain the colour toward blue while slowed
	ALBEDO = mix(ALBEDO, vec3(0.45, 0.72, 0.95) * (0.35 + dot(ALBEDO, vec3(0.4))), chill * 0.65);
	// Blessings and battle cries: a coloured rim
	float rim = 1.0 - abs(dot(NORMAL, VIEW));
	EMISSION += aura_color * aura * (step(0.62, rim) * 0.75 + 0.10);
	EMISSION = mix(EMISSION, flash_color, flash);
	ROUGHNESS = 1.0;
	ALPHA = 1.0;
}

// Snaps light to a few flat steps.
void light() {
	float d = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	d = floor(d * bands + 0.5) / bands;
	DIFFUSE_LIGHT += d * LIGHT_COLOR / PI;
}
