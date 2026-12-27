shader_type spatial;
render_mode specular_disabled;
// The lair's floor: castle flagstones breaking up into cooled lava rock, drawn procedurally
// on a chunky pixel grid so it matches the voxel models. Fire shows through the cracks.
// Chasms are holes seen from above: a rim, the far wall, and molten rock below.

const int MAX_CHASMS = 12; // size of the list below

uniform vec2 half_size = vec2(17.0, 13.0); // the walls
uniform vec2 yard = vec2(17.0, 13.0); // the paved heart of the ruin, which never moves
uniform float px = 10.0; // floor pixels per world unit
uniform float heat = 0.3; // how awake the volcano is, 0..1
uniform vec4 chasms[12]; // x, z, radius, phase
uniform int chasm_count = 0; // how many of them are used
uniform vec3 stone_a : source_color = vec3(0.315, 0.292, 0.330); // Flagstone colours
uniform vec3 stone_b : source_color = vec3(0.262, 0.240, 0.285);
uniform vec3 stone_c : source_color = vec3(0.352, 0.322, 0.350);
uniform vec3 grout : source_color = vec3(0.120, 0.095, 0.120); // gaps between slabs
uniform vec3 ash_a : source_color = vec3(0.172, 0.155, 0.190); // Cooled rock colours
uniform vec3 ash_b : source_color = vec3(0.205, 0.184, 0.215);
uniform vec3 ash_c : source_color = vec3(0.132, 0.116, 0.150);
uniform vec3 crust : source_color = vec3(0.105, 0.070, 0.085); // hardened skin on lava
uniform vec3 lava_deep : source_color = vec3(0.70, 0.13, 0.05); // Lava colours, from cool to hot
uniform vec3 lava_mid : source_color = vec3(1.00, 0.40, 0.08);
uniform vec3 lava_hot : source_color = vec3(1.00, 0.80, 0.30);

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

// Three layers of blobs, for a natural look.
float fbm(vec2 p) {
	return noise(p) * 0.55 + noise(p * 2.1 + 7.0) * 0.3 + noise(p * 4.3 + 19.0) * 0.15;
}

// Distance to the nearest border between cells: the network of cracks in cooled lava.
float cracks(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float a = 8.0;
	float b = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = vec2(hash(i + g), hash(i + g + 71.0));
			float d = length(g + o - f);
			if (d < a) { b = a; a = d; } else if (d < b) { b = d; }
		}
	}
	return b - a;
}

// Must match Arena.chasm_edge(). Negative inside.
float chasm(vec2 p, vec4 c) {
	vec2 d = p - c.xy;
	float a = atan(d.y, d.x);
	return length(d) - c.z * (1.0 + 0.16 * sin(a * 3.0 + c.w) + 0.09 * sin(a * 5.0 + c.w * 2.3));
}

// Slowly flowing lava, in hard colour steps.
vec3 lava(vec2 p, float speck) {
	float t = floor(TIME * 7.0) / 7.0;
	float n = fbm(p * 0.8 + vec2(t * 0.10, t * 0.05)) + 0.18 * sin(t * 0.8 + p.x * 0.7) * noise(p * 1.7 - t * 0.12);
	float skin = cracks(p * 0.75 + vec2(noise(p * 0.6 + t * 0.05), 0.0));
	vec3 c = mix(lava_deep, lava_mid, step(0.44, n + (speck - 0.5) * 0.10));
	c = mix(c, lava_hot, step(0.62, n + (speck - 0.5) * 0.08));
	c = mix(c, crust * 1.5, step(0.30, skin) * step(n, 0.56));
	return c;
}

// Converts colours for the renderer that expects linear values.
vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

// Works out where in the arena each pixel is.
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Paints the floor in layers: rock, flagstones, glowing cracks, outer lake, chasms.
void fragment() {
	vec2 cell = floor(wpos.xz * px);
	vec2 p = cell / px;
	float speck = hash(cell);
	float beat = 0.78 + 0.22 * sin(floor(TIME * 8.0) / 8.0 * 1.3 + noise(p * 0.3) * 9.0);

	// --- cooled lava rock and ash ---
	float g = fbm(p * 0.55 + 3.0);
	vec3 rock = mix(ash_a, ash_b, step(0.52, g + (speck - 0.5) * 0.18));
	rock = mix(rock, ash_c, step(0.60, 1.0 - g + (speck - 0.5) * 0.2));
	rock = mix(rock, ash_b * 1.25, step(0.975, speck));
	float net = cracks(p * 0.42 + fbm(p * 0.7) * 0.35);
	rock = mix(rock, ash_c * 0.72, step(net, 0.055));

	// --- flagstones, in offset rows of uneven slabs ---
	float row_h = 1.5;
	float row = floor(p.y / row_h);
	float shift = hash(vec2(row, 3.0)) * 2.0;
	float slab_w = 1.5 + floor(hash(vec2(row, 9.0)) * 2.0) * 0.5;
	float col = floor((p.x + shift) / slab_w);
	vec2 local = vec2(mod(p.x + shift, slab_w), mod(p.y, row_h));
	float id = hash(vec2(col, row));
	vec3 stone = id < 0.4 ? stone_a : (id < 0.75 ? stone_b : stone_c);
	stone *= 0.96 + 0.08 * step(0.5, speck);
	float e = 1.0 / px;
	float edge = step(local.x, e * 0.9) + step(local.y, e * 0.9);
	float hi = step(local.y, e * 1.9) * (1.0 - step(local.y, e * 0.9));
	stone = mix(stone, stone * 1.20, hi);
	float crack = abs(noise(p * 3.1 + id * 40.0) - 0.5);
	float split = step(crack, 0.024) * step(0.55, id);
	stone = mix(stone, grout, split);
	stone = mix(stone, grout, clamp(edge, 0.0, 1.0));
	// soot
	stone *= 1.0 - 0.38 * step(0.58, fbm(p * 0.8 + 31.0) + (speck - 0.5) * 0.12);

	// --- where paving survives ---
	vec2 q = p / yard;
	float r = length(q * vec2(1.0, 1.05));
	float path = min(abs(p.x) / 2.3, abs(p.y) / 2.1);     // worn paths to the four gates
	float keep = max(1.05 - r * 1.15, 0.92 - path * 0.62 - max(r - 1.15, 0.0) * 0.12);
	float slab_noise = fbm(vec2(col * 1.7 + shift, row * 2.3)) * 0.55 + fbm(p * 0.9) * 0.45;
	float paved = step(0.52, keep * 0.62 + slab_noise * 0.55);
	float rubble = step(0.485, keep * 0.62 + slab_noise * 0.55);
	vec3 base = mix(rock, mix(ash_c, stone_b * 0.8, step(0.6, speck)), rubble * (1.0 - paved));
	base = mix(base, stone, paved);

	// --- fire below: veins glow away from the middle, and more of them as the volcano wakes ---
	float far = clamp((max(abs(p.x) / half_size.x, abs(p.y) / half_size.y) - 0.42) * 1.8, 0.0, 1.0);
	float awake = step(0.74 - 0.16 * heat - 0.24 * far, fbm(p * 0.33 + 60.0));
	float seam = step(net, 0.016 + 0.014 * heat) * awake;
	seam *= 1.0 - paved;
	float slab_seam = split * paved * step(0.90 - 0.25 * heat, hash(vec2(col + 9.0, row)));
	vec3 glow = lava_mid * (seam * (0.42 + 0.38 * far) + slab_seam * 0.35) * beat;
	float halo = (1.0 - paved) * step(net, 0.10) * awake;
	base = mix(base, base + vec3(0.09, 0.02, 0.0), halo * beat * (0.4 + 0.6 * step(0.5, speck)));

	// --- the lake outside the walls ---
	vec2 out_d = max(abs(p) - half_size - vec2(1.4), vec2(0.0));
	float past = max(out_d.x, out_d.y);
	float shore = past > 0.0 ? past + (fbm(p * 0.45) - 0.5) * 4.0 - 1.1 : -9.0;
	float lake = step(0.0, shore);
	vec3 l = lava(p * 0.8, speck);
	float dim = mix(0.95, 0.30, clamp(shore * 0.11, 0.0, 1.0));
	base = mix(base, crust, lake);
	glow = mix(glow, l * dim * 0.85, lake);
	base = mix(base, base + vec3(0.30, 0.07, 0.0), step(-0.55, shore) * (1.0 - lake));

	// --- chasms ---
	for (int i = 0; i < chasm_count && i < MAX_CHASMS; i++) {
		float d = chasm(p, chasms[i]);
		if (d > 2.4) { continue; }
		// The camera looks north and down, so the north side of the hole shows its wall.
		float below = chasm(p - vec2(0.0, 0.62), chasms[i]);
		float warm = clamp(1.0 - d / 1.9, 0.0, 1.0);
		base += vec3(0.26, 0.06, 0.01) * warm * warm * step(0.0, d) * (0.7 + 0.3 * step(0.5, speck));
		if (d < 0.0) {
			if (below < 0.0) {
				base = crust;
				glow = lava(p * 1.5 + chasms[i].xy, speck) * 1.05;
				glow = mix(glow, lava_hot, step(-0.16, below) * 0.8);
			} else {
				float down = clamp(1.0 - below / 0.62, 0.0, 1.0);
				base = mix(ash_c * 0.55, vec3(0.42, 0.13, 0.06), step(0.45, down + (speck - 0.5) * 0.3));
				glow = lava_deep * 0.35 * down;
			}
		} else if (d < 0.22) {
			base = mix(ash_c * 0.55, stone_c * 1.05, step(0.10, d) * step(0.35, speck));
			glow = vec3(0.0);
		}
	}

	ALBEDO = base;
	EMISSION = glow;
	ROUGHNESS = 1.0;
}

// Snaps light to steps, so shadows look like pixel art.
void light() {
	float d = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		d = floor(d * 7.0 + 0.5) / 7.0;
	} else {
		// Torch and fire light falls off in dithered steps, locked to the floor's pixels.
		vec2 c = floor(wpos.xz * px);
		float bayer = mod(c.x * 2.0 + mod(c.y, 2.0) * 3.0, 4.0) / 4.0;
		d = floor(d * 6.0 + bayer) / 6.0;
	}
	DIFFUSE_LIGHT += d * LIGHT_COLOR / PI;
}
