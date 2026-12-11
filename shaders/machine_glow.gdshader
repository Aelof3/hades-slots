shader_type canvas_item;
// Abyss cosmetic: the machine's own silhouette (rendered off-screen into
// TEXTURE) glows outward in `glow_color`, a soft halo that hugs the towers,
// spires and arch, breathing slowly. Drawn behind the cabinet.

uniform vec4 glow_color : source_color = vec4(0.5, 0.9, 1.0, 1.0);
uniform float radius = 22.0;      // reach of the glow, in texture pixels
uniform float strength = 1.0;

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	float own = texture(TEXTURE, UV).a;
	// Dilate the silhouette: average alpha on rings around this pixel.
	float acc = 0.0;
	float wsum = 0.0;
	for (int ring = 1; ring <= 4; ring++) {
		float r = radius * float(ring) / 4.0;
		float w = 1.0 - float(ring - 1) / 4.0;
		for (int k = 0; k < 12; k++) {
			float ang = 6.2831853 * float(k) / 12.0 + float(ring) * 0.4;
			acc += texture(TEXTURE, UV + vec2(cos(ang), sin(ang)) * r * px).a * w;
			wsum += w;
		}
	}
	float halo = acc / wsum;
	float breathe = 0.78 + 0.22 * sin(TIME * 1.7);
	// Brightest at the edge, fading outward; nothing over the cabinet itself.
	float a = clamp(halo * 1.8, 0.0, 1.0) * (1.0 - own) * breathe * strength;
	COLOR = vec4(glow_color.rgb * 1.2, a);
}
