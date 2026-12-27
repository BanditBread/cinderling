shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Full-screen ink pass. This is what makes 3D voxels read as drawn sprites at low resolution.
//  - Silhouettes, where depth jumps a lot, get a heavy line two pixels wide.
//  - Creases and overlaps inside a figure (arm over chest, jaw under snout) get a thin, softer line.

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable; // distance of everything on screen
uniform vec3 ink : source_color = vec3(0.045, 0.022, 0.055); // line colour
uniform float strength = 0.94; // darkness of outer lines
uniform float threshold = 0.42; // depth jump of a silhouette, in world units
uniform float crease = 0.13; // depth step of an inner line
uniform float crease_strength = 0.62; // darkness of inner lines
uniform float thickness = 2.0; // width of outer lines, in pixels

// Stretches the quad over the whole screen.
void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

// How far away a pixel is, in world units.
float view_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec4 v = inv_proj * vec4(vec3(uv, d) * 2.0 - 1.0, 1.0);
	return -v.z / v.w;
}

// Draws a line wherever the distance jumps between neighbouring pixels.
void fragment() {
	vec2 t = 1.0 / VIEWPORT_SIZE;
	// This pixel and its four neighbours
	float c = view_depth(SCREEN_UV, INV_PROJECTION_MATRIX);
	float l = view_depth(SCREEN_UV - vec2(t.x, 0.0), INV_PROJECTION_MATRIX);
	float r = view_depth(SCREEN_UV + vec2(t.x, 0.0), INV_PROJECTION_MATRIX);
	float u = view_depth(SCREEN_UV - vec2(0.0, t.y), INV_PROJECTION_MATRIX);
	float d = view_depth(SCREEN_UV + vec2(0.0, t.y), INV_PROJECTION_MATRIX);
	float near = min(min(l, r), min(u, d));
	// one pixel further out, plus the diagonals, for the heavy outer line
	float wide = near;
	if (thickness > 1.5) {
		wide = min(wide, view_depth(SCREEN_UV + t * vec2(1.0, 1.0), INV_PROJECTION_MATRIX));
		wide = min(wide, view_depth(SCREEN_UV + t * vec2(-1.0, 1.0), INV_PROJECTION_MATRIX));
		wide = min(wide, view_depth(SCREEN_UV + t * vec2(1.0, -1.0), INV_PROJECTION_MATRIX));
		wide = min(wide, view_depth(SCREEN_UV + t * vec2(-1.0, -1.0), INV_PROJECTION_MATRIX));
		wide = min(wide, view_depth(SCREEN_UV + t * vec2(2.0, 0.0), INV_PROJECTION_MATRIX));
		wide = min(wide, view_depth(SCREEN_UV + t * vec2(-2.0, 0.0), INV_PROJECTION_MATRIX));
		wide = min(wide, view_depth(SCREEN_UV + t * vec2(0.0, 2.0), INV_PROJECTION_MATRIX));
		wide = min(wide, view_depth(SCREEN_UV + t * vec2(0.0, -2.0), INV_PROJECTION_MATRIX));
	}
	float outer = step(threshold, c - wide);
	// A slope changes depth evenly on both sides, a crease does not.
	float bend = max(abs(l + r - 2.0 * c), abs(u + d - 2.0 * c));
	float inner = step(crease, c - near) * step(crease, bend);
	ALBEDO = ink;
	ALPHA = max(outer * strength, inner * crease_strength);
}
