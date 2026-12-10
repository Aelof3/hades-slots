shader_type canvas_item;
render_mode unshaded, blend_add;
// Focus flare: a very thin line of ghost-fire hugging a control's edge, with
// short spiky wisps billowing OUTWARD (along the edge normal, every side) and
// a few sparks carried away. Nothing is drawn inside the control, so its
// transparent corners never show a box. Works in pixels.

uniform vec2 rect_size = vec2(200.0, 60.0);  // this rect, px
uniform float margin = 30.0;                 // control edge inset from this rect, px
uniform float corner = 8.0;
uniform vec4 flame_color : source_color = vec4(0.5, 0.9, 1.0, 1.0);
uniform vec4 core_color : source_color = vec4(0.9, 0.99, 1.0, 1.0);
uniform float strength = 0.6;
uniform float reach = 12.0;                  // longest wisp, px
uniform float sparks = 0.5;
uniform float clock = 0.0;
// Silhouette mode: the control's own nine-patch texture tells where the art
// is, so the flame hugs chamfers and points instead of the rectangle.
uniform bool use_tex = false;
uniform bool inward = false;   // burn inward from the rect's edge (clipped windows)
uniform sampler2D art : filter_linear, repeat_disable;
uniform vec2 art_size = vec2(1.0);           // texture px
uniform vec4 art_margins = vec4(0.0);        // left, top, right, bottom (texture px)
uniform vec2 ctrl_size = vec2(1.0);          // control px

float axis_map(float x, float full, float m0, float m1, float tex_full) {
	if (x < m0) return x;
	if (x > full - m1) return tex_full - (full - x);
	return m0 + (x - m0) / max(full - m0 - m1, 0.001) * (tex_full - m0 - m1);
}

// Art alpha at a point in control pixels (0 outside the control).
float sil(vec2 q) {
	if (q.x < 0.0 || q.y < 0.0 || q.x > ctrl_size.x || q.y > ctrl_size.y) return 0.0;
	vec2 u = vec2(axis_map(q.x, ctrl_size.x, art_margins.x, art_margins.z, art_size.x),
		axis_map(q.y, ctrl_size.y, art_margins.y, art_margins.w, art_size.y));
	return texture(art, u / art_size).a;
}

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

void fragment() {
	vec2 p = UV * rect_size - rect_size * 0.5;
	float d;
	vec2 n;
	vec2 e;
	if (use_tex) {
		// Distance to the art: search rings outward for the nearest opaque pixel.
		vec2 q = UV * rect_size - vec2(margin);
		if (sil(q) > 0.5) {
			d = -1.0;
			n = vec2(0.0, -1.0);
			e = p;
		} else {
			d = 99.0;
			n = vec2(0.0, -1.0);
			float radii[6] = float[](1.0, 2.0, 3.5, 6.0, 9.0, 13.0);
			for (int ri = 0; ri < 6; ri++) {
				if (d < 90.0) break;
				for (int k = 0; k < 12; k++) {
					float ang = float(k) / 12.0 * 6.2831853;
					vec2 dir = vec2(cos(ang), sin(ang));
					if (sil(q + dir * radii[ri]) > 0.5) {
						d = radii[ri];
						n = -dir;
						break;
					}
				}
			}
			e = p - n * min(d, 20.0);
		}
	} else {
		d = box_sdf(p);
		n = normalize(vec2(box_sdf(p + vec2(1.0, 0.0)) - box_sdf(p - vec2(1.0, 0.0)),
			box_sdf(p + vec2(0.0, 1.0)) - box_sdf(p - vec2(0.0, 1.0))) + 1e-5);
		if (inward) {
			d = -d;
			n = -n;
		}
		e = p - n * d;
	}
	if (d < 0.0 || d > 90.0) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);   // adds nothing on the control itself
	} else {
		float t = clock;
		// Wisp length varies along the edge and over time: spiky tongues.
		float len = reach * (0.15 + 1.1 * pow(fbm(e / 7.0 + vec2(t * 0.6, -t * 0.4)), 2.2));
		// Noise scrolls outward along the normal, so the fire billows away.
		float flow = fbm(e / 3.5 - vec2(d / 4.0 - t * 3.2));
		float tongue = (1.0 - smoothstep(0.0, len, d)) * smoothstep(0.25, 0.75, flow + 0.25 * (1.0 - d / max(len, 0.001)));
		// The thin bright line right on the edge.
		float line = 1.0 - smoothstep(0.5, 2.2, d);
		float a = (line * 0.75 + tongue * 0.85) * strength;
		vec3 rgb = mix(flame_color.rgb, core_color.rgb, clamp(line + tongue * 0.3, 0.0, 1.0));
		// A few sparks drifting outward.
		vec2 g = (e + n * (d - t * 14.0)) / 4.0;
		float h = hash(floor(g));
		vec2 f = fract(g) - 0.5;
		float dot_m = (1.0 - smoothstep(0.0, 0.28, length(f))) * step(0.93, h);
		float spark = dot_m * sparks * (1.0 - smoothstep(reach * 0.4, reach * 1.8, d)) * step(1.5, d);
		rgb = mix(rgb, core_color.rgb, clamp(spark, 0.0, 1.0));
		a = max(a, spark * strength * 1.6);
		COLOR = vec4(rgb * a, 1.0);
	}
}
