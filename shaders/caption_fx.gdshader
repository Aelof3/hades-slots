shader_type canvas_item;
// A video caption word (pre-rendered carved letters): burns in and out
// through smoky noise with a glowing edge, a light glint sweeps across it,
// and a white flash on impact.

uniform float reveal : hint_range(0.0, 1.0) = 1.0;   // 0 = gone, 1 = whole
uniform vec4 edge_color : source_color = vec4(1.0, 0.62, 0.3, 1.0);
uniform float glint = -1.0;    // sweep position across the word (-0.3..1.3), off outside
uniform float flash = 0.0;     // white-hot on landing, decays
uniform float seed = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return noise(p) * 0.55 + noise(p * 2.1 + 3.1) * 0.3 + noise(p * 4.3 + 7.7) * 0.15; }

void fragment() {
	vec4 c = COLOR;   // texture x modulate
	vec2 asp = vec2(1.0 / TEXTURE_PIXEL_SIZE.x, 1.0 / TEXTURE_PIXEL_SIZE.y) / 90.0;
	// Smoke threshold: low-frequency clouds plus fine grain, leaning so the
	// burn travels left to right.
	float n = fbm(UV * asp * 2.2 + seed * 13.0) * 0.75 + UV.x * 0.25;
	float r = reveal * 1.2 - 0.1;
	float keep = smoothstep(n - 0.04, n, r);
	float edge = (1.0 - smoothstep(0.0, 0.07, abs(r - n))) * step(0.001, reveal) * step(reveal, 0.999);
	vec3 rgb = c.rgb;
	// Glint: a slanted band of light across the metal faces.
	float g = UV.x + (UV.y - 0.5) * 0.35 - glint;
	float band = exp(-g * g * 160.0);
	rgb += vec3(1.0, 0.95, 0.85) * band * 0.75 * smoothstep(0.25, 0.8, dot(c.rgb, vec3(0.33)));
	rgb = mix(rgb, vec3(1.0), clamp(flash, 0.0, 1.0) * 0.7);
	rgb += edge_color.rgb * edge * 0.9;
	COLOR = vec4(rgb, c.a * max(keep, edge * 0.9));
}
