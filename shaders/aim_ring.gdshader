shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;
// A thin ring under the dragon with a notch toward the mouse.
// It ignores depth, so you can always find yourself in a crowd.

uniform vec4 tint : source_color = vec4(1.0, 0.75, 0.35, 0.7); // ring colour
uniform float world_radius = 1.0; // size in the world, so the line stays equally thin
varying vec2 p; // position on the ring, 0 is the middle

// Passes the position on to every pixel.
void vertex() {
	p = VERTEX.xz;
}

// Draws the ring, leaves a gap at the front, and puts the arrowhead there.
void fragment() {
	float px = 0.05 / world_radius;
	float r = length(p);
	float ring = step(0.70 - px, r) * step(r, 0.70);
	float gap = step(0.30, abs(atan(p.x, p.y)));
	// arrowhead
	vec2 q = vec2(abs(p.x), p.y);
	float head = step(0.74, q.y) * step(q.x, (1.0 - q.y) * 0.75);
	ALBEDO = tint.rgb;
	ALPHA = max(ring * gap * 0.75, head) * tint.a;
}
