extends Node
## NPC 隨機漫步元件：掛在 StaticBody2D / CharacterBody2D 底下即可。
## 在出生點附近隨機挑一個目標慢慢走過去，撞到東西或到達就停下來休息一下再換方向。
## 玩家靠近、進到互動範圍、或對話進行中都會停下來，方便玩家跟他說話。
## 沒有走路動畫格的角色，用左右翻面＋輕微上下彈跳模擬走路。
## 若 Sprite2D 是 2 格 × 3 列的圖表（列：0 正面、1 側面朝左、2 背面；格：0 站、1 跨步），
## 會依走路方向換列、交替兩格，朝右時把側面翻面；玩家靠近時會轉頭面對玩家。

@export var radius := 90.0          # 離出生點最遠多遠（世界座標）
@export var speed := 22.0           # 走路速度（px/s，阿公走得慢）
@export var idle_min := 1.5
@export var idle_max := 3.5
@export var stop_distance := 70.0   # 玩家離這麼近就停下來
@export var bob_height := 2.0       # 彈跳高度（世界座標）
@export var flip_when_left := true

var _body: PhysicsBody2D
var _sprite: Sprite2D
var _home := Vector2.ZERO
var _target := Vector2.ZERO
var _walking := false
var _idle_left := 1.0
var _bob_t := 0.0
var _base_offset := Vector2.ZERO
var _rng := RandomNumberGenerator.new()
var _has_sheet := false
var _row := 0            # 目前面向：0 下 1 側 2 上
var _step_t := 0.0
const STEP_INTERVAL := 0.28


func _ready() -> void:
	_rng.randomize()
	_body = get_parent() as PhysicsBody2D
	if _body == null:
		push_warning("NpcWander: 父節點必須是 PhysicsBody2D")
		set_physics_process(false)
		return
	_sprite = _body.get_node_or_null("Sprite2D") as Sprite2D
	if _sprite:
		_base_offset = _sprite.offset
		_has_sheet = _sprite.hframes == 2 and _sprite.vframes == 3
		if _has_sheet:
			_set_frame(0, 0)
	_home = _body.global_position
	_idle_left = _rng.randf_range(idle_min, idle_max)


func _physics_process(delta: float) -> void:
	if _should_pause():
		_stop()
		_face_player()
		return

	if not _walking:
		_idle_left -= delta
		if _idle_left <= 0.0:
			_pick_target()
		return

	var to_target := _target - _body.global_position
	if to_target.length() < 3.0:
		_stop()
		return
	var dir := to_target.normalized()
	var col := _body.move_and_collide(dir * speed * delta)
	if col:
		_stop()
		return
	_animate(dir, delta)


func _should_pause() -> bool:
	if DialogueManager.is_active:
		return true
	if _body.get("can_interact") == true:
		return true
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player and player.global_position.distance_to(_body.global_position) < stop_distance:
		return true
	return false


func _pick_target() -> void:
	var angle := _rng.randf_range(0.0, TAU)
	var dist := _rng.randf_range(radius * 0.3, radius)
	_target = _home + Vector2.from_angle(angle) * dist
	_walking = true
	_bob_t = 0.0


func _stop() -> void:
	if _walking or (_sprite and _sprite.offset != _base_offset):
		_walking = false
		_idle_left = _rng.randf_range(idle_min, idle_max)
		if _sprite:
			_sprite.offset = _base_offset
			if _has_sheet:
				_set_frame(_row, 0)


## 停下來時面對玩家（只有在玩家靠近時才轉）
func _face_player() -> void:
	if not _has_sheet:
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or player.global_position.distance_to(_body.global_position) > stop_distance:
		return
	_apply_facing((player.global_position - _body.global_position).normalized())
	_set_frame(_row, 0)


func _apply_facing(dir: Vector2) -> void:
	if absf(dir.x) > absf(dir.y):
		_row = 1
		_sprite.flip_h = dir.x > 0.0      # 圖表側面朝左，往右走就翻面
	else:
		_row = 0 if dir.y > 0.0 else 2
		_sprite.flip_h = false


func _set_frame(row: int, col: int) -> void:
	_sprite.frame = row * _sprite.hframes + col


func _animate(dir: Vector2, delta: float) -> void:
	if _sprite == null:
		return
	if _has_sheet:
		_apply_facing(dir)
		_step_t += delta
		# 背面那列的第 2 格在圖表裡已經是翻面版，交替兩格就有走路感
		_set_frame(_row, int(_step_t / STEP_INTERVAL) % 2)
	elif flip_when_left and absf(dir.x) > 0.2:
		_sprite.flip_h = dir.x < 0.0
	_bob_t += delta * 9.0
	# offset 是貼圖像素，要除掉 sprite 的縮放才會是世界座標的高度
	var amp := bob_height / maxf(_sprite.scale.y, 0.001)
	_sprite.offset = _base_offset + Vector2(0, -absf(sin(_bob_t)) * amp)
