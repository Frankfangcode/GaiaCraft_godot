shader_type canvas_item;
// 水底的光：整體壓成青綠色，水面的波光一片一片在地上晃，斜斜的光柱用點陣淡入，玩家身邊比較亮。
render_mode blend_mul, unshaded;

uniform vec2 world_origin = vec2(0.0);
uniform vec2 world_scale = vec2(1.0);
uniform vec2 viewport_px = vec2(640.0, 480.0);
uniform vec2 lamp = vec2(0.0);
uniform vec3 deep : source_color = vec3(0.62, 0.81, 0.85);

const float PX = 2.0;

float bayer(vec2 p) {
	ivec2 i = ivec2(mod(p, 4.0));
	int m[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[i.y * 4 + i.x]) + 0.5) / 16.0;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float cell(vec2 p, float t) {
	vec2 g = floor(p), f = fract(p);
	float a = 8.0, b = 8.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 o = vec2(float(x), float(y));
		float h = hash(g + o);
		vec2 q = o + 0.5 + 0.38 * vec2(sin(t + 6.28 * h), cos(t * 0.8 + 9.1 * h)) - f;
		float d = dot(q, q);
		if (d < a) { b = a; a = d; } else if (d < b) { b = d; }
	}
	return sqrt(b) - sqrt(a);
}

void fragment() {
	vec2 world = world_origin + UV * viewport_px * world_scale;
	vec2 px = floor(world / PX);
	vec2 w = px * PX;
	float dither = bayer(px);
	vec3 col = deep;
	// 波光
	float edge = cell(w / vec2(74.0, 54.0) + vec2(TIME * 0.05, 0.0), TIME * 0.55);
	float caustic = step(edge, 0.05 + dither * 0.07);
	// 光柱：跟著世界座標斜著走，慢慢明滅
	float s = (w.x + w.y * 0.42) / 210.0;
	float id = floor(s);
	float inside = 1.0 - abs(fract(s) - 0.5) * 2.0;
	float ray = smoothstep(0.35, 0.9, inside) * (0.35 + 0.35 * sin(TIME * 0.4 + id * 2.1)) * step(0.45, hash(vec2(id, 3.0)));
	float ray_d = floor(ray * 4.0 + dither) / 4.0;
	// 玩家身邊的光
	float d = length((w - lamp) * vec2(1.0, 1.15));
	float lit = clamp(1.0 - d / 250.0, 0.0, 1.0);
	lit = floor(lit * 6.0 + dither) / 6.0;
	col = mix(col, vec3(1.0), clamp(lit * 0.75 + ray_d * 0.5 + caustic * 0.30, 0.0, 1.0));
	COLOR = vec4(col, 1.0);
}
