shader_type canvas_item;
// Heat haze over a cutscene snapshot (fires, eruptions): the picture behind
// is sampled with a small, rising, wavering offset, strongest low in the
// frame where the heat is. `strength` follows the effect layer's fade.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength = 1.0;

void fragment() {
	float t = TIME;
	// Rising ripples (bands moving up), bent sideways by a slower wave.
	float rise = sin(UV.y * 70.0 + t * 5.5 + sin(UV.x * 11.0 + t * 0.9) * 2.4);
	float sway = sin(UV.x * 37.0 - t * 3.1 + UV.y * 23.0);
	float mask = smoothstep(0.05, 0.75, UV.y) * (0.75 + 0.25 * sin(UV.x * 5.0 + t * 0.6));
	vec2 off = vec2(rise * 0.0022 + sway * 0.0009, sway * 0.0016 - 0.0006) * mask * strength;
	COLOR = vec4(texture(screen_tex, SCREEN_UV + off).rgb, 1.0);
}
