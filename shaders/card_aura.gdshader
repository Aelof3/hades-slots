shader_type canvas_item;
render_mode unshaded, blend_add;
// Ghost-fire burning along a card's border (same look as Hades' hand fire).
// The fuel is a band around the card's rounded rectangle; flame mass is
// advected upward out of it and broken into licking tongues by scrolling
// noise, over a soft halo hugging the frame. Works in pixels so the flames
// keep their size on any card. The card itself covers the inside.

uniform vec2 rect_size = vec2(400.0, 500.0);   // this rect, px
uniform float margin = 60.0;                  // card edge inset from this rect, px
uniform float corner = 14.0;
uniform vec4 flame_color : source_color = vec4(0.75, 0.45, 1.0, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.92, 1.0, 1.0);
uniform float strength = 0.6;
uniform float rise = 40.0;     // how far flames climb, px
uniform float wild = 1.0;      // turbulence / sideways lick
uniform float clock = 0.0;
uniform vec4 spark_color : source_color = vec4(0.55, 0.95, 1.0, 1.0);
uniform float sparks = 0.0;
uniform bool outside_only = false;
uniform float halo_amt = 1.0;    // even glow hugging the frame (0 = none)
uniform float side_amt = 1.0;    // sideways licks off the left/right edges
uniform float spiky = 0.0;       // 0 = soft even flames, 1 = sparse needle-like wisps
uniform float fuel_inner = 30.0;
uniform float top_only = 0.0;    // 1: flames only rise off the top edge (focus)

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return noise(p) * 0.55 + noise(p * 2.07 + 5.3) * 0.3 + noise(p * 4.13 + 11.7) * 0.15; }

float box_sdf(vec2 p) {
	vec2 h = rect_size * 0.5 - vec2(margin) - vec2(corner);
	vec2 q = abs(p) - h;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - corner;
}

// Fuel: a thick band along the frame (mostly under the card, which hides
// it), so flames climbing off the top edge have plenty to burn.
float fuel_at(vec2 p) {
	float d = box_sdf(p);
	float f = (1.0 - smoothstep(-2.0, 6.0, d)) * smoothstep(-fuel_inner, -fuel_inner * 0.4, d);
	float top_y = -(rect_size.y * 0.5 - margin);
	return f * mix(1.0, (1.0 - smoothstep(top_y + 4.0, top_y + 14.0, p.y)), top_only);
}

void fragment() {
	vec2 p = UV * rect_size - rect_size * 0.5;
	float t = clock;
	float d = box_sdf(p);
	// Halo: soft falloff outside the frame.
	float halo = halo_amt * exp(-max(d, 0.0) / (5.0 + rise * 0.18)) * step(-4.0, d) * (0.6 + 0.4 * fbm(vec2(p.x / 30.0 + t, p.y / 30.0)));
	// Rising fire: look downward for fuel, drifting sideways with curl noise.
	float curl = fbm(vec2(p.x / 45.0, p.y / 60.0 + t * 0.9)) - 0.5;
	float fuel = 0.0;
	for (int i = 0; i < 20; i++) {
		float k = float(i) / 19.0;
		vec2 o = p + vec2(curl * 55.0 * wild * k + sin(k * 6.0 + t * 1.7 + p.y / 12.0) * 5.0 * k * wild, k * rise);
		fuel += fuel_at(o) * (1.0 - k * 0.7) * 0.13;
	}
	// Sideways licks off the left/right edges too.
	float side = 0.0;
	for (int i = 0; i < 8; i++) {
		float k = float(i) / 7.0;
		float dir = sign(p.x);
		side += fuel_at(p - vec2(dir * k * rise * 0.5, -k * rise * 0.35)) * (1.0 - k * 0.85) * 0.22;
	}
	fuel = min(fuel + side * 0.6 * side_amt, 1.0);
	float turb = fbm(vec2(p.x / 22.0, p.y / 40.0 + t * 2.4)) * 0.7 + fbm(vec2(p.x / 10.0 + 3.0, p.y / 20.0 + t * 3.3)) * 0.3;
	// Spiky: narrow columns of noise gate the flames into separate needles
	// that flicker in and out, so the border is never an even band.
	float needles = pow(fbm(vec2(p.x / 6.0 + t * 0.7, p.y / 55.0 + t * 2.8)), 3.0) * 3.2;
	float gate = mix(1.0, smoothstep(0.35, 0.9, fbm(vec2(p.x / 14.0, t * 0.9))), spiky);
	turb = mix(turb, needles, spiky * 0.8) * gate;
	float density = fuel * (turb * turb * (1.6 + 0.8 * wild) + 0.05 * (1.0 - spiky)) - 0.2 - 0.08 * spiky;
	float body = smoothstep(0.0, 0.35, density);
	float hot = smoothstep(0.3, 0.75, density);
	vec3 rgb = mix(flame_color.rgb, core_color.rgb, hot);
	float a = (body * 0.95 + halo * 0.35) * strength;
	// Selected: bright light-blue bits carried up through the flames.
	if (sparks > 0.0) {
		float region = smoothstep(0.0, 0.12, fuel + halo * 0.3) * step(-6.0, d);
		float dotm = 0.0;
		// Two layers of rising specks at different sizes and speeds.
		for (int L = 0; L < 2; L++) {
			float sc = L == 0 ? 6.0 : 3.5;
			vec2 g = p / sc + vec2(sin(p.y / 18.0 + t * 2.0 + float(L)) * 1.5, t * (L == 0 ? 7.0 : 12.0));
			float h = hash(floor(g) + float(L) * 17.0);
			vec2 f = fract(g) - 0.5 - (vec2(hash(floor(g) + 3.1), hash(floor(g) + 7.7)) - 0.5) * 0.5;
			dotm += (1.0 - smoothstep(0.0, 0.3, length(f))) * step(L == 0 ? 0.8 : 0.85, h);
		}
		float h = hash(floor(p / 6.0));
		float tw = 0.55 + 0.45 * sin(t * 9.0 + h * 40.0);
		float spark = dotm * tw * region * sparks;
		rgb = mix(rgb, spark_color.rgb * 1.8, clamp(spark * 2.0, 0.0, 1.0));
		a = max(a, spark * 1.2);
		// A cool blue sheen in the halo too.
		rgb = mix(rgb, spark_color.rgb, clamp(halo * 0.5 + body * 0.25, 0.0, 1.0) * sparks);
		a += halo * 0.25 * sparks;
	}
	// Fade towards this rect's edges so nothing is cut square.
	vec2 e = min(UV, 1.0 - UV) * rect_size;
	float edge = smoothstep(0.0, margin * 0.45, min(e.x, e.y));
	if (top_only > 0.0) {
		float top_y = -(rect_size.y * 0.5 - margin);
		a *= mix(1.0, (1.0 - smoothstep(top_y - 3.0, top_y + 2.0, p.y)), top_only);
	}
	if (outside_only) {
		a *= smoothstep(-1.0, 2.0, d);
	}
	// Additive: clamp so slightly negative colour maths can never darken
	// what is behind (it showed as a faint dark box around the cards).
	COLOR = vec4(max(rgb * a * edge, vec3(0.0)), 1.0);
}
