shader_type canvas_item;
// Recolours art onto a two-colour ramp by its brightness: dark pixels take
// `dark`, bright ones `light` (alpha kept). Used to turn the purple card
// frames gold (earned achievements) or grey (locked), and to grey out icons.
uniform vec4 dark : source_color = vec4(0.1, 0.1, 0.1, 1.0);
uniform vec4 light : source_color = vec4(0.9, 0.9, 0.9, 1.0);
uniform float gain = 1.6;
// > 1 keeps the darks dark (a deep background under a bright border).
uniform float curve = 1.0;

void fragment() {
	vec4 c = COLOR;
	float l = pow(clamp(dot(c.rgb, vec3(0.299, 0.587, 0.114)) * gain, 0.0, 1.0), curve);
	COLOR = vec4(mix(dark.rgb, light.rgb, l), c.a);
}
