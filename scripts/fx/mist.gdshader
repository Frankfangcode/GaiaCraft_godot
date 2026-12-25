shader_type canvas_item;
render_mode unshaded;
// 山嵐／晨霧：幾層慢慢飄的霧帶，世界座標對齊，分階抖色。

uniform float amount = 0.0;
uniform vec3 tint = vec3(0.88, 0.94, 0.93);
uniform vec2 world_origin = vec2(0.0);
uniform vec2 world_scale = vec2(1.0);
uniform vec2 viewport_px = vec2(640.0, 480.0);

const float BAYER[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 wp = world_origin + UV * viewport_px * world_scale;
	vec2 ap = floor(wp / 2.0);
	float b = (BAYER[int(mod(ap.x, 4.0)) + 4 * int(mod(ap.y, 4.0))] + 0.5) / 16.0;
	vec2 p = ap / vec2(210.0, 70.0);
	float n = vnoise(p + vec2(TIME * 0.020, 0.0)) * 0.6 + vnoise(p * 2.1 + vec2(-TIME * 0.013, 3.7)) * 0.4;
	float a = smoothstep(0.46, 0.78, n) * amount;
	a = floor(a * 4.0 + b) / 4.0;
	COLOR = vec4(tint, clamp(a, 0.0, 0.6));
}
