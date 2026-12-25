shader_type canvas_item;
// 樹冠、灌木隨風擺動：每一列像素左右平移 0–1 px，波浪由下往上傳，維持像素風不會糊。
// 相位取自物件的世界座標，所以整片樹林不會同步搖。

uniform float strength = 1.0;      // 最大位移（美術像素）
uniform float still_px = 10.0;     // 底部多少列不動（樹幹）
uniform float speed = 1.25;
global uniform float gaia_wind;    // 0 無風 … 1 微風 … 2 陣風（由 Atmosphere 控制）

varying float v_h;
varying float v_phase;
varying vec4 v_color;

void vertex() {
	v_h = -VERTEX.y;
	vec2 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xy;
	v_phase = wp.x * 0.011 + wp.y * 0.017;
	v_color = COLOR;
}

void fragment() {
	float h = floor(v_h);
	float k = smoothstep(still_px, still_px + 28.0, h);
	float w = sin(TIME * speed + v_phase + h * 0.10) + 0.5 * sin(TIME * speed * 0.57 + v_phase * 1.7 + h * 0.045);
	float shift = floor(w * strength * gaia_wind * k * 0.72 + 0.5);
	COLOR = texture(TEXTURE, UV + vec2(shift * TEXTURE_PIXEL_SIZE.x, 0.0)) * v_color;
}
