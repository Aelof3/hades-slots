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
	// Hair drifts outward and falls: the flow leans down the further it is
	// from the head, and sways side to side along its length, so wisps curl
	// and hang like smoke-hair instead of bristling out in straight spikes.
	vec2 away = (uv - head_uv) * vec2(1.0, 1.5);
	vec2 radial = normalize(away + 1e-4);
	vec2 dir = normalize(mix(radial, vec2(radial.x * 0.6, 1.0), 0.45));
	vec2 side = vec2(-dir.y, dir.x);
	// Domain warp: a slow, large-scale bend shared by neighbouring pixels.
	vec2 warp = vec2(fbm(uv * 4.0 + vec2(t * 0.12, 0.0)), fbm(uv * 4.0 + vec2(3.7, -t * 0.1))) - 0.5;
	vec2 wuv = uv + warp * 0.035;
	float fuel = 0.0;
	for (int i = 0; i < 16; i++) {
		float k = float(i) / 15.0;
		// Each step back along the flow also sways sideways (a lazy S-curve),
		// widening with distance so the tips spread and soften.
		float sway = sin(k * 3.2 + t * 0.7 + dot(uv, vec2(9.0, 5.0))) * 0.022 * k
			+ (fbm(uv * 6.0 + vec2(k * 2.0, t * 0.2)) - 0.5) * 0.05 * k;
		vec2 o = wuv - dir * k * reach + side * sway;
		fuel += hair_fuel(o) * (1.0 - k * 0.7) * 0.15;
	}
	fuel = min(fuel, 1.0);
	// Soft billows rather than streaks: near-round noise, gently stretched
	// along the (warped) flow and drifting outward.
	vec2 q = vec2(dot(wuv, side) * 14.0, dot(wuv, dir) * 8.0 - t * 0.45) + warp * 3.0;
	float turb = fbm(q) * 0.65 + fbm(q * 1.9 + 7.0) * 0.35;
	float density = fuel * (0.45 + turb * turb * 1.6) - 0.08;
	float smoke = smoothstep(0.0, 0.5, density);
	float rim = smoothstep(0.02, 0.12, density) - smoothstep(0.12, 0.3, density);
	vec3 rgb = mix(smoke_color.rgb, rim_color.rgb, clamp(rim * 0.3, 0.0, 1.0));
	COLOR = vec4(rgb, clamp(smoke * 0.78 + rim * 0.18, 0.0, 1.0) * strength);
}
