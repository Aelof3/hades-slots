shader_type canvas_item;
// Cutscene post-processing: everything that reworks the picture itself, in
// one full-frame pass over the snapshot (and the particles drawn under it).
// Each effect is a 0..1 amount set per shot by CutsceneFX; `fade` follows the
// shot's fade in / out. Captions sit above this layer and stay crisp.
//   heat       rising heat-haze ripples (fires, eruptions)
//   caustics   underwater wobble and dancing light
//   lens_rain  drops on the lens that refract and slide down
//   rainfall   slanted rain streaks in three depths, refracting the picture
//   shock      an expanding shockwave ring (shock_t = when, shock_c = where)
//   firelight  warm, irregular firelight flicker
//   smoke      smoke creeping in: blurred, darkened edges
//   fever      a pulsing, blurred vignette with a sickly tint
//   ghost      faint drifting double images
//   grief      colour draining away over the shot (grief_t 0..1)
//   film       grain, flicker and gate weave (archival footage)
//   aberr      chromatic split (impacts)
//   bloom      bright areas bleed light
//   rays       light shafts streaming from ray_c (the image's brightest spot)

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float fade = 1.0;
uniform float heat = 0.0;
uniform float caustics = 0.0;
uniform float lens_rain = 0.0;
uniform float rainfall = 0.0;
uniform float shock = 0.0;
uniform float shock_t = -100.0;
uniform vec2 shock_c = vec2(0.5, 0.45);
uniform float firelight = 0.0;
uniform float smoke = 0.0;
uniform float fever = 0.0;
uniform float ghost = 0.0;
uniform float grief = 0.0;
uniform float grief_t = 0.0;
uniform float film = 0.0;
uniform float aberr = 0.0;
uniform float bloom = 0.0;
uniform float rays = 0.0;
uniform vec2 ray_c = vec2(0.5, 0.2);
uniform float ray_r = 0.03;   // light source radius (screen heights): shafts start at its edge
uniform float clock = 0.0;
uniform float aspect = 1.7778;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

vec3 tap(vec2 uv, float lod) {
	return textureLod(screen_tex, uv, lod).rgb;
}

void fragment() {
	float t = clock;
	vec2 lu = UV;
	vec2 uv = SCREEN_UV;
	vec3 orig = tap(uv, 0.0);
	vec2 off = vec2(0.0);
	float hi = 0.0;     // extra highlight (lens drops, caustic light)

	if (heat > 0.0) {
		float rise = sin(lu.y * 70.0 + t * 5.5 + sin(lu.x * 11.0 + t * 0.9) * 2.4);
		float sway = sin(lu.x * 37.0 - t * 3.1 + lu.y * 23.0);
		float m = smoothstep(0.05, 0.75, lu.y) * (0.75 + 0.25 * sin(lu.x * 5.0 + t * 0.6));
		off += vec2(rise * 0.0022 + sway * 0.0009, sway * 0.0016 - 0.0006) * m * heat;
	}
	if (caustics > 0.0) {
		off += vec2(sin(lu.y * 18.0 + t * 1.2), cos(lu.x * 15.0 + t * 1.0)) * 0.0035 * caustics;
		float c = pow(abs(sin(lu.x * 23.0 + t * 0.9 + sin(lu.y * 9.0 + t)) * sin(lu.y * 19.0 - t * 1.3 + sin(lu.x * 7.0))), 10.0);
		hi += c * 0.22 * caustics * (1.0 - lu.y);
	}
	float rim = 0.0;   // darkening at the edge of lens drops
	if (lens_rain > 0.0) {
		// Drops on the glass: each acts as a tiny lens (the picture inside is
		// flipped and magnified), with a faint dark rim and a small glint.
		// Two layers; each cell may hold one drop that slides slowly down.
		for (int layer = 0; layer < 2; layer++) {
			float fl = float(layer);
			vec2 g = vec2(14.0 + fl * 8.0, 8.0 + fl * 4.5);
			vec2 st = lu * g;
			float col_id = floor(st.x);
			st.y -= t * (0.1 + 0.16 * hash(vec2(col_id, fl)));
			vec2 id = floor(st);
			vec2 f = fract(st) - 0.5;
			vec2 dp = vec2(hash(id + fl) - 0.5, hash(id + 3.1 + fl) - 0.5) * 0.45;
			// Radius in cell units: at most ~0.067 (about 12 px across at 720p).
			float rad = 0.03 + 0.037 * hash(id + 11.0 + fl);
			vec2 q = (f - dp) * vec2(1.0, 0.85);
			float d = length(q);
			float present = step(0.55, hash(id + 7.3 + fl));
			float inside = (1.0 - smoothstep(rad * 0.8, rad, d)) * present;
			// Lens: sample from the opposite side of the drop (inverted view).
			off -= q / g * 2.2 * inside * lens_rain;
			rim += (smoothstep(rad * 0.6, rad * 0.93, d) - smoothstep(rad * 0.93, rad * 1.07, d)) * present * lens_rain;
			hi += (1.0 - smoothstep(0.0, rad * 0.25, length(q - vec2(-rad * 0.35, -rad * 0.4)))) * present * 0.18 * lens_rain;
		}
	}
	float streaks = 0.0;   // rain streak light
	if (rainfall > 0.0) {
		// Three layers (far, mid, near): thin slanted streaks falling at
		// different speeds; each cell may hold one streak at its own x.
		for (int layer = 0; layer < 3; layer++) {
			float fl = float(layer);
			float cols = 150.0 - fl * 40.0;
			float rows = 9.0 - fl * 2.0;
			float speed = 7.0 + fl * 3.0;
			float slant = 0.16 + fl * 0.03;
			vec2 st = vec2((lu.x + lu.y * slant) * cols, lu.y * rows - t * speed);
			vec2 id = floor(st);
			vec2 f = fract(st);
			float h = hash(id + vec2(fl * 31.0, 0.0));
			float on = step(0.55, h);
			float cx = 0.2 + 0.6 * hash(id + vec2(7.0, fl));
			float w = 0.07 + fl * 0.05;
			float line = (1.0 - smoothstep(0.0, w, abs(f.x - cx))) * smoothstep(0.0, 0.25, f.y) * (1.0 - smoothstep(0.45 + 0.3 * h, 1.0, f.y)) * on;
			streaks += line * (0.32 + fl * 0.22);
			off += vec2(line * 0.0006 * (1.0 + fl), 0.0);
		}
		streaks *= rainfall;
	}
	if (shock > 0.0) {
		float age = clock - shock_t;
		if (age >= 0.0 && age < 1.4) {
			vec2 dv = (lu - shock_c) * vec2(aspect, 1.0);
			float d = length(dv);
			float r = age * 1.1;
			float ring = exp(-pow((d - r) * 14.0, 2.0)) * (1.0 - age / 1.4);
			// Subtle: a faint ripple through the air, not a bright ring.
			off += normalize(dv + 1e-4) / vec2(aspect, 1.0) * ring * 0.009 * shock;
			hi += ring * 0.03 * shock;
		}
	}
	if (film > 0.0) {
		// Gate weave: the whole frame jitters a little, now and then.
		off += vec2(sin(t * 11.0) * 0.0012, step(0.97, hash(vec2(floor(t * 12.0), 1.0))) * 0.004) * film;
	}

	vec2 suv = uv + off;
	// Smoke and fever soften the frame toward its edges.
	float edge = smoothstep(0.32, 0.72, length((lu - 0.5) * vec2(1.0, 1.25)));
	float pulse = pow(0.5 + 0.5 * sin(t * 2.6), 3.0);
	float lod = smoke * edge * (2.2 + 0.6 * sin(t * 0.4)) + fever * edge * (1.5 + 1.5 * pulse);
	vec3 col;
	if (aberr > 0.0) {
		vec2 dir = (lu - 0.5) * 0.012 * aberr;
		col = vec3(tap(suv + dir, lod).r, tap(suv, lod).g, tap(suv - dir, lod).b);
	} else {
		col = tap(suv, lod);
	}
	if (ghost > 0.0) {
		vec3 g1 = tap(suv + vec2(sin(t * 0.37), cos(t * 0.29)) * 0.014, 1.0);
		vec3 g2 = tap(suv - vec2(cos(t * 0.31), sin(t * 0.41)) * 0.02, 1.5);
		col = mix(col, max(col, (g1 + g2) * 0.5), 0.45 * ghost);
	}
	if (bloom > 0.0) {
		vec3 b = tap(uv, 3.5) + tap(uv, 5.0);
		col += max(b * 0.5 - 0.42, vec3(0.0)) * 1.4 * bloom;
	}
	if (rays > 0.0) {
		// Volumetric light from the picture's own light source (ray_c): a
		// radial blur of its bright areas toward the source, broken into
		// distinct shafts that drift slowly, warm, fading with distance.
		vec2 dvec = ray_c - lu;
		vec2 dir = dvec * vec2(aspect, 1.0);
		float dist = length(dir);
		float ang = atan(dir.y, dir.x);
		float shafts = 0.35 + 0.65 * (0.5 + 0.5 * sin(ang * 11.0 + t * 0.22)) * (0.55 + 0.45 * sin(ang * 23.0 - t * 0.15 + 1.3));
		// Samples along the line to the source; those nearest the source
		// (where the light is) count most.
		vec3 acc = vec3(0.0);
		float wsum = 0.0;
		for (int i = 1; i <= 24; i++) {
			float k = float(i) / 24.0;
			vec2 s = uv + dvec * k;
			float w = 0.4 + 0.6 * k;
			acc += max(tap(s, 2.5) - 0.38, vec3(0.0)) * w;
			wsum += w;
		}
		acc /= wsum;
		vec3 warm = vec3(1.0, 0.86, 0.62);
		// No shafts across the disc itself: they begin at its edge.
		float outside = smoothstep(ray_r * 0.95, ray_r * 1.6, dist);
		col += acc * warm * 3.4 * rays * shafts * outside * (0.25 + 0.75 * exp(-dist * 1.3));
		col += warm * 0.08 * rays * exp(-dist * 7.0);
	}
	if (firelight > 0.0) {
		float f = 0.05 + 0.07 * sin(t * 7.1) + 0.05 * sin(t * 13.7 + 1.3) + 0.03 * sin(t * 23.0);
		col *= 1.0 + f * firelight;
		col = mix(col, col * vec3(1.1, 0.98, 0.84), 0.35 * firelight);
	}
	if (smoke > 0.0) {
		col *= 1.0 - smoke * 0.4 * edge;
	}
	if (fever > 0.0) {
		col = mix(col, col * vec3(0.9, 1.04, 0.72), 0.4 * fever);
		col *= 1.0 - fever * edge * (0.3 + 0.25 * pulse);
	}
	col += hi * vec3(0.85, 0.95, 1.0);
	if (rainfall > 0.0) {
		// Wet, cool air, with the streaks catching a little light.
		col = mix(col, col * vec3(0.9, 0.95, 1.06), 0.3 * rainfall);
		col += streaks * vec3(0.55, 0.6, 0.72) * 0.175;
	}
	col *= 1.0 - rim * 0.2;
	if (grief > 0.0) {
		float l = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, vec3(l) * vec3(0.96, 0.95, 1.02), grief * grief_t);
	}
	if (film > 0.0) {
		float n = hash(lu * vec2(640.0, 360.0) + fract(t * 7.0) * 91.0) - 0.5;
		col += n * 0.09 * film;
		col *= 1.0 + film * (0.035 * sin(t * 23.0) + 0.02 * sin(t * 61.0));
		col *= 1.0 - film * 0.25 * smoothstep(0.45, 0.9, length(lu - 0.5));
	}
	COLOR = vec4(mix(orig, col, clamp(fade, 0.0, 1.0)), 1.0);
}
