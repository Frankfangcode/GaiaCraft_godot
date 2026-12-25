shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float immersion = 0.0;
uniform float reveal = 0.0;
uniform float clock = 0.0;
uniform float strength = 0.0;
uniform vec2 focal_point = vec2(0.5, 0.5);

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 aspect = vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	vec2 delta = (uv - focal_point) * aspect;
	float radius = length(delta);
	float ripple = sin(radius * 42.0 - clock * 4.5) * exp(-radius * 4.0);
	vec2 drift = vec2(sin(uv.y * 17.0 + clock * 1.7), cos(uv.x * 13.0 + clock * 1.1));
	vec2 refract = (drift * 0.0017 + normalize(delta + vec2(0.0001)) * ripple * 0.0014) * strength;
	vec3 scene = texture(screen_texture, clamp(uv + refract, vec2(0.002), vec2(0.998))).rgb;
	float wave = sin(uv.x * 11.0 + clock * 1.9) * 0.015 + sin(uv.x * 23.0 - clock) * 0.007;
	float edge = mix(1.09, -0.12, immersion) + wave;
	float under = smoothstep(edge - 0.018, edge + 0.023, uv.y);
	float cover = under * (1.0 - reveal);
	vec3 water = mix(vec3(0.18, 0.48, 0.48), vec3(0.025, 0.15, 0.21), smoothstep(0.0, 1.0, uv.y));
	float beam_a = pow(max(0.0, sin(uv.x * 8.0 + uv.y * 2.4 + clock * 0.13)), 18.0);
	float beam_b = pow(max(0.0, sin(uv.x * 16.0 + uv.y * 4.6 - clock * 0.1)), 30.0);
	float beams = (beam_a * 0.085 + beam_b * 0.04) * (1.0 - uv.y * 0.75);
	water += vec3(0.56, 0.80, 0.65) * beams;
	vec3 color = mix(scene, water, cover);
	float surface = (1.0 - smoothstep(0.0, 0.008, abs(uv.y - edge))) * (1.0 - reveal);
	color += vec3(0.57, 0.83, 0.72) * surface * 0.36;
	color += vec3(0.25, 0.43, 0.35) * beams * reveal * strength * 0.45;
	COLOR = vec4(color, 1.0);
}
