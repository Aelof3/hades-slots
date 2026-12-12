shader_type canvas_item;
// Cutscene transition: the incoming snapshot burns in through drifting smoke.
// A noise field decides which pixels appear first; a thin glowing ember edge
// runs along the burn front, and the reveal sweeps loosely upward like
// rising smoke. progress 0 = hidden, 1 = fully shown. Also grades the image
// (tint, contrast) so placeholder backgrounds can look like distinct shots.

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 edge_color : source_color = vec4(1.0, 0.5, 0.22, 1.0);
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float contrast = 1.0;
uniform float seed = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += noise(p) * a;
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	c.rgb = (c.rgb - 0.5) * contrast + 0.5;
	c.rgb *= tint.rgb;
	// Burn order: smoke noise, biased so the bottom clears first (rising).
	float n = fbm(UV * vec2(5.0, 3.0) + vec2(seed, seed * 0.37) + vec2(0.0, TIME * 0.05));
	// Stretch the (flat) fbm so the burn front is a thin wandering line, not
	// broad areas crossing the threshold together.
	n = smoothstep(0.28, 0.72, n);
	n = n * 0.8 + (1.0 - UV.y) * 0.2;
	float p = progress * 1.16 - 0.08;
	float shown = smoothstep(n - 0.015, n + 0.015, p);
	// A thin ember line just ahead of the front, fading as the burn ends.
	float front = (smoothstep(n - 0.045, n - 0.012, p) - shown) * (1.0 - smoothstep(0.85, 1.0, progress));
	front = clamp(front, 0.0, 1.0);
	vec3 rgb = mix(c.rgb, edge_color.rgb * 1.3, front * 0.85);
	COLOR = vec4(rgb, max(shown, front * 0.7) * c.a);
}
