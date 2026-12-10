shader_type canvas_item;
render_mode unshaded;

uniform sampler2D fuel_mask : filter_linear, repeat_disable;
uniform vec4 flame_color : source_color = vec4(0.65, 0.43, 0.20, 1.0);
uniform vec4 core_color : source_color = vec4(0.95, 0.78, 0.48, 1.0);
uniform float strength = 0.0;
uniform float clock = 0.0;
uniform float motion = 1.0;
uniform float brightness = 1.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1,311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
float fbm(vec2 p) {
	return noise(p)*0.57 + noise(p*2.03+7.1)*0.28 + noise(p*4.07+13.6)*0.15;
}
void fragment() {
	vec2 uv = UV;
	float time = clock * motion;
	vec2 flow = vec2(uv.x*48.0,uv.y*19.0+time*2.0);
	float broad = fbm(flow);
	float detail = fbm(flow*2.1+vec2(3.4,time*0.4));
	float curl = (fbm(vec2(uv.x*12.0,uv.y*16.0+time*1.3))-0.5);
	float fuel = 0.0;
	// Sample the actual cabinet contours below each fragment. Fire advects
	// upward from those surfaces, rather than sitting on artificial baselines.
	for (int i=0; i<24; i++) {
		float rise = float(i)/23.0;
		vec2 origin = uv + vec2(curl*0.045*rise + sin(rise*5.0+time+uv.y*19.0)*0.008*rise, rise*0.115);
		float source = texture(fuel_mask,clamp(origin,vec2(0.0),vec2(1.0))).r;
		fuel += source*(1.0-rise*0.86)*0.28;
	}
	fuel = min(fuel, 1.0);
	float turbulence = broad*0.68 + detail*0.32;
	float density = fuel * (turbulence*1.05 + 0.08) - 0.28;
	float body = smoothstep(0.0,0.38,density);
	float hot = smoothstep(0.29,0.65,density);
	float smoke = smoothstep(0.01,0.22,fuel*0.55+turbulence*0.18-0.20) * (1.0-body);
	vec3 flame = mix(flame_color.rgb*0.38,flame_color.rgb,body);
	flame = mix(flame,core_color.rgb,hot*0.95);
	vec3 rgb = mix(vec3(0.065,0.047,0.085),flame,body);
	float alpha = (body*0.72+smoke*0.19)*strength*brightness;
	COLOR = vec4(rgb,alpha);
}
