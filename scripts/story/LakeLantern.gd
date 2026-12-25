extends Node2D
## 漂在湖面上的一盞記憶燈（結局用）：程式畫的小紙燈，會輕輕晃，晚上才亮。

const PX := 2.0
var phase := 0.0
var standalone := false   # 標題畫面自己打光，不跟 Atmosphere 登記
var lit := 1.0          # 0–1，結局演出時慢慢亮起來
var _t := 0.0

func _ready() -> void:
	z_index = 3
	phase = randf() * TAU
	if standalone:
		return
	Atmosphere.add_light(self, 54.0, "warm", Vector2(0, -6))
	Atmosphere.add_halo(self, 26.0, "warm", Vector2(0, -6))

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()

func _px(x: float, y: float, w: float, h: float, c: Color) -> void:
	draw_rect(Rect2(Vector2(x, y) * PX, Vector2(w, h) * PX), c)

func _draw() -> void:
	var bob := roundf(sin(_t * 1.4 + phase)) * PX * 0.5
	var glow: float = clampf(lit, 0.0, 1.0) * (0.85 + 0.15 * sin(_t * 6.0 + phase))
	draw_set_transform(Vector2(0, bob), 0.0, Vector2.ONE)
	# 水面倒影
	for i in range(4):
		_px(-2 + (i % 2), 2 + i, 3, 1, Color(1.0, 0.82, 0.45, 0.30 * glow * (1.0 - i * 0.2)))
	# 底座
	_px(-4, 0, 8, 2, Color("5a4632"))
	_px(-3, 2, 6, 1, Color(0.16, 0.2, 0.2, 0.5))
	# 紙燈
	var paper := Color("b98f5a").lerp(Color("ffd98a"), glow)
	var core := Color("d8b070").lerp(Color("fff6d0"), glow)
	_px(-3, -7, 6, 7, paper)
	_px(-2, -6, 4, 5, core)
	_px(-3, -8, 6, 1, Color("6b4a2f"))
	_px(-1, -4, 2, 3, Color("fffbe6").lerp(Color("ffffff"), glow) if glow > 0.3 else Color("c9a56a"))
