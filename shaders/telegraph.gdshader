shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;
// Ground warnings for incoming attacks. The mesh is a unit quad (-1..1) lying flat.
//  shape 0 = circle (mage blast), 1 = forward wedge (melee swing), 2 = dashed line (arrow),
//  3 = broad lane with moving chevrons (charge)

uniform int shape = 0; // see the list above
uniform float progress : hint_range(0.0, 1.0) = 0.0; // how close the attack is
uniform float half_angle = 0.9; // half the width of the wedge
uniform vec4 tint : source_color = vec4(0.8, 0.3, 1.0, 1.0); // warning colour
uniform float fade = 1.0; // 1 is fully visible
uniform float world_radius = 3.0; // size in the world, so lines stay equally thin

varying vec2 p; // position on the quad

// Passes the position on to every pixel.
void vertex() {
	p = VERTEX.xz;
}

// Draws one of the four shapes and fills it as the attack gets closer.
void fragment() {
	float px = 0.07 / world_radius;
	float a = 0.0;
	// Circle with turning runes
	if (shape == 0) {
		float r = length(p);
		float ring = step(1.0 - px * 1.6, r) * step(r, 1.0);
		float fill = step(r, progress) * 0.38;
		float edge = step(progress - px * 1.4, r) * step(r, progress) * 0.8;
		float ang = atan(p.y, p.x) + TIME * 1.4;
		float runes = step(0.80, r) * step(r, 0.88) * step(0.35, fract(ang * 12.0 / TAU)) * 0.7;
		a = max(max(ring, max(fill, edge)), max(runes, step(r, 1.0) * 0.14));
	// Wedge
	} else if (shape == 1) {
		float r = length(p);
		float ang = abs(atan(p.x, p.y));
		float inside = step(r, 1.0) * step(ang, half_angle);
		float border = max(step(1.0 - px * 1.5, r), step(half_angle - px * 1.5 / max(r, 0.05), ang));
		a = inside * max(0.16 + 0.34 * step(r, progress), border * 0.8);
	} else if (shape == 3) {
		// p.y runs 0..1 along the lane, p.x -1..1 across it
		float inside = step(abs(p.x), 1.0) * step(0.0, p.y) * step(p.y, 1.0);
		float border = step(0.90, abs(p.x));
		float chev = step(0.5, fract(p.y * world_radius * 0.55 + abs(p.x) * 0.5 - TIME * 2.2));
		float swept = step(p.y, progress);
		a = inside * max(border * 0.85, 0.16 + 0.22 * swept + 0.22 * chev);
	} else {
		float inside = step(abs(p.x), 1.0) * step(0.0, p.y);
		float dash = step(0.45, fract(p.y * world_radius * 1.2 - TIME * 3.0));
		a = inside * dash * mix(0.25, 0.95, progress);
	}
	ALBEDO = tint.rgb;
	ALPHA = a * tint.a * fade;
}
