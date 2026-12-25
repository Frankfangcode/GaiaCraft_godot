extends Node2D
## 場景氛圍：暗角、飄浮粒子（陸地：花粉落葉／水下：氣泡）、水下光束。
@export_enum("land", "water") var mode: String = "land"

const VIGNETTE_SHADER := """
shader_type canvas_item;
uniform float strength : hint_range(0.0, 1.0) = 0.35;
uniform float softness : hint_range(0.1, 2.0) = 0.9;
void fragment() {
	vec2 uv = SCREEN_UV * 2.0 - 1.0;
	float d = length(uv * vec2(1.0, 1.15));
	float v = smoothstep(0.55, 0.55 + softness, d);
	COLOR = vec4(0.0, 0.0, 0.0, v * strength);
}
"""

var _particles: CPUParticles2D
var _rays: Array[Polygon2D] = []

func _ready() -> void:
	# 完整畫質時，暗角和色調由 Atmosphere／UnderwaterLife 一次畫完，這裡少疊兩層全螢幕
	if Atmosphere.quality == 0:
		_build_vignette()
		_build_light()
	_build_particles()
	if mode == "water" and Atmosphere.quality == 0:   # 完整畫質時，光柱由 underwater.gdshader 畫
		_build_rays()

func _build_vignette() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = VIGNETTE_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("strength", 0.30 if mode == "water" else 0.12)
	rect.material = mat
	layer.add_child(rect)

func _build_particles() -> void:
	_particles = CPUParticles2D.new()
	_particles.z_index = 2
	_particles.amount = 24 if mode == "land" else 22
	_particles.lifetime = 7.0
	_particles.preprocess = 7.0
	_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_particles.emission_rect_extents = Vector2(400, 300)
	_particles.spread = 180.0
	_particles.scale_amount_min = 0.6
	_particles.scale_amount_max = 1.4
	if mode == "land":
		_particles.direction = Vector2(0.6, 0.4)
		_particles.gravity = Vector2(6, 10)
		_particles.initial_velocity_min = 6.0
		_particles.initial_velocity_max = 16.0
		_particles.color = Color(1.0, 0.96, 0.76, 0.38)
	else:
		_particles.direction = Vector2(0, -1)
		_particles.gravity = Vector2(0, -12)
		_particles.initial_velocity_min = 4.0
		_particles.initial_velocity_max = 10.0
		_particles.color = Color(0.85, 0.95, 1.0, 0.5)
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0))
	grad.add_point(0.15, Color(1, 1, 1, 1))
	grad.add_point(0.85, Color(1, 1, 1, 1))
	grad.set_color(grad.get_point_count() - 1, Color(1, 1, 1, 0))
	_particles.color_ramp = grad
	add_child(_particles)

func _build_rays() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 3
	add_child(layer)
	for i in range(4):
		var ray := Polygon2D.new()
		var x := 60.0 + i * 150.0
		ray.polygon = PackedVector2Array([Vector2(x, -20), Vector2(x + 46, -20), Vector2(x + 150, 520), Vector2(x + 60, 520)])
		ray.color = Color(0.9, 1.0, 1.0, 0.05)
		layer.add_child(ray)
		_rays.append(ray)
		var tween := create_tween().set_loops()
		tween.tween_property(ray, "color:a", 0.10, 2.5 + i * 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(ray, "color:a", 0.03, 2.5 + i * 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_2d()
	if cam and _particles:
		_particles.global_position = cam.get_screen_center_position()

func _build_light() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	var wash := ColorRect.new()
	wash.set_anchors_preset(Control.PRESET_FULL_RECT)
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform bool underwater = false;
void fragment() {
	vec2 uv = SCREEN_UV;
	float ray = pow(max(0.0, sin(uv.x * 13.0 + uv.y * 5.0 + TIME * 0.045)), 12.0);
	float top = (1.0 - uv.y) * (1.0 - uv.y);
	vec3 tint = underwater ? vec3(0.57, 0.86, 0.83) : vec3(1.0, 0.87, 0.57);
	COLOR = vec4(tint, top * (0.025 + ray * 0.045));
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("underwater", mode == "water")
	wash.material = material
	layer.add_child(wash)
