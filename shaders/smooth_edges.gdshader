shader_type canvas_item;
// Softens the hard, stair-stepped alpha edges of downscaled pixel art (the
// machine cabinets and levers) without blurring the art itself: alpha is
// averaged over ~1 screen pixel (`radius` in source texels, set from the
// draw scale) and colour is alpha-weighted, so edges get no dark fringe.

uniform float radius = 2.5;   // source texels per screen pixel

// The node's modulate, taken in vertex(): in fragment() COLOR may already
// include the texture on some GPUs (it did on phones, squaring the art dark).
varying vec4 v_mod;

void vertex() {
	v_mod = COLOR;
}

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE * radius;
	vec4 c = texture(TEXTURE, UV);
	vec4 acc = vec4(c.rgb * c.a, c.a) * 0.36;
	vec2 offs[8] = vec2[](vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0),
		vec2(0.7, 0.7), vec2(-0.7, 0.7), vec2(0.7, -0.7), vec2(-0.7, -0.7));
	for (int i = 0; i < 8; i++) {
		vec4 s = texture(TEXTURE, UV + offs[i] * px * 0.6);
		acc += vec4(s.rgb * s.a, s.a) * 0.08;
	}
	float a = acc.a;
	// Keep the interior crisp: only pixels near an alpha edge change.
	vec3 rgb = a > 0.001 ? acc.rgb / a : c.rgb;
	float edge = 1.0 - step(0.999, a) * step(0.999, c.a);
	vec3 outc = mix(c.rgb, rgb, edge);
	COLOR = vec4(outc, a) * v_mod;
}
