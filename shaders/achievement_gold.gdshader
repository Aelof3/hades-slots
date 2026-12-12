shader_type canvas_item;
render_mode unshaded;

// Nine-patch UVs stretch at the corners. Use local coordinates so a
// reflection crosses the entire plaque and its carved rim continuously.
varying vec2 local;
uniform vec2 bounds = vec2(600.0, 100.0);
uniform bool animate = true;

void vertex() {
	local = VERTEX;
}

float grain(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	vec2 uv = local / max(bounds, vec2(1.0));
	float luma = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));
	float rim = smoothstep(0.13, 0.53, luma);
	float axis = uv.x + (uv.y - 0.5) * 0.13;
	float reflection = 0.5 + 0.5 * cos(axis * 16.0 - 1.5);
	float brush = grain(floor(local * vec2(0.08, 0.8))) - 0.5;
	float edge = pow(abs(uv.x * 2.0 - 1.0), 5.0);
	float bevel = pow(abs(uv.y * 2.0 - 1.0), 6.0);
	float gleam = 0.0;
	if (animate) {
		// Cross the plaque at constant speed in 0.20 s, starting offscreen.
		float pos = mod(TIME, 7.0) * 5.0 - 0.25;
		// Two angled reflections with a sliver of darker gold between them.
		float offset = axis - pos;
		float band = 1.0 - smoothstep(0.021, 0.045, abs(offset));
		float glint = 1.0 - smoothstep(0.009, 0.018, abs(offset + 0.069));
		float glow = 1.0 - smoothstep(0.0, 0.15, abs(offset));
		gleam = 0.68 * band + 0.62 * glint + 0.32 * glow;
	}
	vec3 base = vec3(0.245, 0.111, 0.018);
	vec3 gold = vec3(1.0, 0.69, 0.18);
	float polish = 0.19 * reflection + 0.35 * edge + 0.41 * bevel + 0.058 * brush;
	vec3 metal = mix(base, gold, polish + gleam * 0.23);
	vec3 trim = mix(vec3(0.61, 0.30, 0.025), vec3(1.0, 0.87, 0.42),
		clamp(rim * 0.68 + reflection * 0.44, 0.0, 1.0));
	trim = mix(trim, vec3(1.0, 0.99, 0.84), min(1.0, gleam * 1.6));
	COLOR.rgb = mix(metal, trim, rim);
}
