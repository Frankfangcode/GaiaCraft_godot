shader_type canvas_item;
render_mode blend_mul, unshaded;
// 時段光影（乘色疊在世界上、介面下）：
//   ambient      整個畫面的色調（白天＝白，黃昏偏暖，夜晚偏藍）
//   雲影          兩層雜訊慢慢飄過地面
//   燈光          把燈附近的顏色「還回來」，並染上燈色；亮度分階加抖色，維持像素感
// 位置都用世界座標算（world_origin / world_scale 由 Atmosphere 每幀更新），所以不會跟著鏡頭滑動。

uniform vec3 ambient = vec3(1.0);
uniform float cloud_strength = 0.12;
uniform vec2 cloud_dir = vec2(1.0, 0.3);
uniform vec2 world_origin = vec2(0.0);
uniform vec2 world_scale = vec2(1.0);
uniform vec2 viewport_px = vec2(640.0, 480.0);
uniform int light_count = 0;
uniform vec3 light_pos[24];
uniform vec3 light_col[24];
uniform float light_power = 0.0;
uniform float vignette = 0.0;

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
	vec3 col = ambient;
	if (cloud_strength > 0.001) {
		vec2 cp = ap / 250.0 + cloud_dir * TIME * 0.011;
		float n = vnoise(cp) * 0.62 + vnoise(cp * 2.3 + vec2(7.3, 1.9)) * 0.38;
		float cl = smoothstep(0.50, 0.68, n);
		cl = floor(cl * 3.0 + b) / 3.0;
		col *= 1.0 - cloud_strength * cl;
	}
	if (light_power > 0.001) {
		vec3 lift = vec3(0.0);
		for (int i = 0; i < light_count; i++) {
			vec2 dv = (ap * 2.0 - light_pos[i].xy) / light_pos[i].z;
			dv.y *= 1.2;
			float a = clamp(1.0 - length(dv), 0.0, 1.0);
			a = a * a * (3.0 - 2.0 * a);
			a = floor(a * 5.0 + b) / 5.0;
			lift += light_col[i] * a;
		}
		lift = min(lift * light_power, vec3(1.0));
		col = col + lift * (vec3(1.06) - col);
	}
	if (vignette > 0.001) {
		vec2 v = UV * 2.0 - 1.0;
		float d = smoothstep(0.62, 1.45, length(v * vec2(1.0, 1.12)));
		col *= 1.0 - vignette * d;
	}
	COLOR = vec4(col, 1.0);
}
