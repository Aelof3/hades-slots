shader_type canvas_item;
render_mode unshaded, blend_add;
// Ghost-fire that ENVELOPS a hand: the hand texture's own alpha is the fuel.
// A soft halo hugs the silhouette, and flame mass advects upward out of it,
// broken up by scrolling noise into licking, wispy tongues.

uniform sampler2D hand_tex : filter_linear, repeat_disable;
uniform vec2 inner_pos = vec2(0.15, 0.55);   // where the hand sits inside this rect (UV)
uniform vec2 inner_size = vec2(0.7, 0.38);
uniform vec4 flame_color : source_color = vec4(0.72, 0.61, 0.95, 1.0);
uniform vec4 core_color : source_color = vec4(0.95, 0.9, 1.0, 1.0);
uniform float strength = 0.25;
uniform float clock = 0.0;
uniform float rise = 0.42;     // how far flames climb (fraction of the rect)
uniform float halo_r = 1.0;    // halo radius scale

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return noise(p) * 0.55 + noise(p * 2.07 + 5.3) * 0.3 + noise(p * 4.13 + 11.7) * 0.15; }

float hand(vec2 uv) {
	vec2 h = (uv - inner_pos) / inner_size;
	if (h.x < 0.0 || h.y < 0.0 || h.x > 1.0 || h.y > 1.0) return 0.0;
	return texture(hand_tex, h).a;
}

void fragment() {
	vec2 uv = UV;
	float t = clock;
	// Soft halo around the silhouette (two rings of samples).
	float halo = 0.0;
	for (int i = 0; i < 12; i++) {
		float a = float(i) / 12.0 * 6.2831;
		vec2 d = vec2(cos(a), sin(a) * 1.4);
		halo += hand(uv + d * 0.018 * halo_r) + hand(uv + d * 0.04 * halo_r) * 0.7;
	}
	halo = clamp(halo / 14.0, 0.0, 1.0);
	// Rising fire: look downward for fuel, drifting sideways with curl noise.
	float curl = fbm(vec2(uv.x * 7.0, uv.y * 5.0 + t * 0.9)) - 0.5;
	float fuel = 0.0;
	for (int i = 0; i < 22; i++) {
		float k = float(i) / 21.0;
		vec2 o = uv + vec2(curl * 0.12 * k + sin(k * 6.0 + t * 1.7 + uv.y * 14.0) * 0.012 * k, k * rise);
		fuel += hand(o) * (1.0 - k * 0.85) * 0.2;
	}
	fuel = min(fuel, 1.0);
	float turb = fbm(vec2(uv.x * 14.0, uv.y * 7.0 + t * 2.4)) * 0.7 + fbm(vec2(uv.x * 30.0 + 3.0, uv.y * 13.0 + t * 3.1)) * 0.3;
	float density = fuel * (turb * 1.25 + 0.15) - 0.22;
	float body = smoothstep(0.0, 0.35, density);
	float hot = smoothstep(0.32, 0.75, density);
	vec3 rgb = mix(flame_color.rgb, core_color.rgb, hot);
	float a = (body * 0.85 + halo * 0.55) * strength;
	// Fade at the rect edges so nothing is cut square.
	float edge = smoothstep(0.0, 0.08, uv.x) * (1.0 - smoothstep(0.92, 1.0, uv.x)) * smoothstep(0.0, 0.12, uv.y) * (1.0 - smoothstep(0.95, 1.0, uv.y));
	COLOR = vec4(rgb * a * edge, 1.0);
}
