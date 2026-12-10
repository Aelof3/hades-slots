shader_type canvas_item;
// Ghost hair: black wisps billowing outward from the edges of Hades' painted
// hair. The body texture's dark hair pixels are the fuel (masked to the hair
// region around the head); smoke mass is advected outward from the head and
// broken into wispy tongues by scrolling noise, with a faint violet rim.
// Drawn behind the body (show_behind_parent), so it only shows past the
// silhouette. This rect covers `region` of the body texture (UV 0..1).

uniform sampler2D body_tex : filter_linear, repeat_disable;
uniform vec4 region = vec4(0.25, 0.0, 0.5, 0.45);   // x, y, w, h in body UV
uniform vec2 head_uv = vec2(0.5, 0.17);
uniform vec4 smoke_color : source_color = vec4(0.03, 0.01, 0.05, 1.0);
uniform vec4 rim_color : source_color = vec4(0.72, 0.6, 0.95, 1.0);
uniform float strength = 1.0;
uniform float reach = 0.12;   // how far wisps billow (body UV)
uniform float clock = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return noise(p) * 0.55 + noise(p * 2.07 + 5.3) * 0.3 + noise(p * 4.13 + 11.7) * 0.15; }

float hair_fuel(vec2 uv) {
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) return 0.0;
	vec4 c = texture(body_tex, uv);
	float lum = max(c.r, max(c.g, c.b));
	float dark = 1.0 - smoothstep(0.1, 0.26, lum);
	// Hair region: the upper body, away from the face's centre line.
	float band = 1.0 - smoothstep(0.30, 0.46, uv.y);
	float side = smoothstep(0.015, 0.06, abs(uv.x - head_uv.x));
	return c.a * dark * band * side;
}

void fragment() {
	vec2 uv = region.xy + UV * region.zw;
	float t = clock;
	// Outward (and a little upward) from the head: the way the hair drifts.
	vec2 away = (uv - head_uv) * vec2(1.0, 1.5);
	vec2 dir = normalize(away + vec2(0.0, -0.08) + 1e-4);
	float curl = fbm(uv * vec2(9.0, 7.0) + vec2(t * 0.25, -t * 0.35)) - 0.5;
	float fuel = 0.0;
	for (int i = 0; i < 18; i++) {
		float k = float(i) / 17.0;
		vec2 o = uv - dir * k * reach + vec2(curl * 0.06 * k, sin(k * 4.0 + t * 1.1 + uv.y * 16.0) * 0.014 * k);
		fuel += hair_fuel(o) * (1.0 - k * 0.6) * 0.13;
	}
	fuel = min(fuel, 1.0);
	// Wispy break-up: streaks stretched along the flow, scrolling outward.
	vec2 q = vec2(dot(uv, vec2(-dir.y, dir.x)) * 34.0 + curl * 2.0, dot(uv, dir) * 10.0 - t * 0.8);
	float turb = fbm(q) * 0.7 + fbm(q * 2.1 + 7.0) * 0.3;
	float density = fuel * (0.35 + turb * turb * 2.0) - 0.08;
	float smoke = smoothstep(0.0, 0.45, density);
	float rim = smoothstep(0.02, 0.12, density) - smoothstep(0.12, 0.3, density);
	vec3 rgb = mix(smoke_color.rgb, rim_color.rgb, clamp(rim * 0.35, 0.0, 1.0));
	COLOR = vec4(rgb, clamp(smoke * 0.8 + rim * 0.2, 0.0, 1.0) * strength);
}
