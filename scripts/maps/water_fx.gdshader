shader_type canvas_item;
// 翡翠水庫的水面動態（底色、深淺色帶已經烘在地面圖上，這裡只加會動的東西）：
//   岸邊一進一退的浪花、往岸邊推的水紋、湖面的波光、湖底碧山村上方的水紋光影、溪河的流水線。
// water_mask（半個美術像素解析度）：R = 離岸距離（0..1 對應 96 世界像素）、G = 湖底村子範圍、
//   B = 流動的水（河、溪）、A = 水。

uniform sampler2D water_mask : filter_linear, repeat_disable;
uniform vec2 rect_px = vec2(5120.0, 4480.0);
uniform float pixel = 2.0;            // 世界像素；2 = 一個美術像素
uniform float glint_strength = 0.20;
uniform float caustic_strength = 0.20;
uniform float foam_strength = 0.60;
global uniform float gaia_daylight;   // 1 白天 … 0 夜晚

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 p = floor(UV * rect_px / pixel) * pixel;
	vec2 uv = (p + vec2(pixel * 0.5)) / rect_px;
	vec4 m = texture(water_mask, uv);
	if (m.a < 0.5) {
		discard;
	}
	float d = m.r;
	float t = TIME;

	// 岸邊：亮線一進一退
	float lap = 0.5 + 0.5 * sin(t * 0.85 + p.x * 0.013 + p.y * 0.017);
	float foam = 1.0 - smoothstep(0.0, 0.030 + 0.034 * lap, d);
	// 往岸邊推的水紋，斷成一段一段
	float ring = fract(d * 6.5 + t * 0.10);
	float seg = step(0.15, sin(p.x * 0.071 + sin(p.y * 0.053) * 2.2 + t * 0.21));
	float rings = (1.0 - smoothstep(0.0, 0.085, ring)) * (1.0 - smoothstep(0.06, 0.46, d)) * step(0.045, d) * seg;

	// 湖面慢慢飄的波光
	vec2 q = p / 70.0;
	float w = sin(q.x * 1.3 + t * 0.55 + sin(q.y * 0.9 + t * 0.35) * 1.8) * sin(q.y * 1.7 - t * 0.45 + q.x * 0.3);
	float glint = smoothstep(0.90, 0.985, w) * smoothstep(0.08, 0.30, d);

	// 湖底村子上方的水紋光影
	vec2 c = p / 20.0;
	float kk = abs(sin(c.x + t * 0.8 + sin(c.y * 1.3 + t * 0.6) * 1.6) + sin(c.y * 1.2 - t * 0.7 + sin(c.x * 0.8 - t * 0.4) * 1.4));
	float caustic = (1.0 - smoothstep(0.0, 0.16, kk)) * m.g;

	// 流水：往東漂的短線
	float row = floor(p.y / 4.0);
	float rr = hash(vec2(row, 3.0));
	float dash = fract(p.x / 96.0 - t * (0.10 + 0.07 * rr) + rr * 7.0);
	float flow = step(0.80, rr) * step(dash, 0.22) * smoothstep(0.5, 0.9, m.b) * smoothstep(0.03, 0.12, d);

	float day = 0.35 + 0.65 * gaia_daylight;
	float a = foam * foam_strength + rings * 0.30 + (glint * glint_strength + caustic * caustic_strength) * day + flow * 0.26;
	vec3 tint = mix(vec3(0.70, 0.80, 1.0), vec3(0.88, 1.0, 0.94), gaia_daylight);
	COLOR = vec4(tint, clamp(a, 0.0, 0.85));
}
