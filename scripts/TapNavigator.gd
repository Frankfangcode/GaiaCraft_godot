extends Node2D
## Incremental, collision-aware routing on the same grid as manual movement.
const Focus = preload("res://scripts/InteractionFocus.gd")
const STEP := 32.0
const DIRECTIONS := [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]
const MAX_VISITS := 24000
var player: CharacterBody2D
var route: Array[Vector2] = []
var target: Node2D
var _has_target := false
var destination := Vector2.ZERO
var active := false
var searching := false
var _pending := false
var _open: Array[Vector2] = []
var _cost := {}
var _parents := {}
var _closed := {}
var _best := Vector2.ZERO
var _best_distance := INF
var _bounds := Rect2()
var _retries := 0
var _touch := -1
var _touch_origin := Vector2.ZERO
var _touch_world := Vector2.ZERO
var _marker_time := 0.0
var _marker_ok := true

func _ready() -> void:
	player = get_parent()
	top_level = true
	z_index = 90
	process_mode = Node.PROCESS_MODE_ALWAYS

func _unhandled_input(event: InputEvent) -> void:
	if blocked() or TouchControls._cinematic:
		_touch = -1
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if _touch == -1 and not TouchControls.is_control_position(event.position):
				_touch = event.index
				_touch_origin = event.position
				_touch_world = get_viewport().get_canvas_transform().affine_inverse() * event.position
		elif event.index == _touch:
			_touch = -1
			if event.position.distance_to(_touch_origin) < 20.0:
				request(_touch_world, pick_target(_touch_world))
				get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == _touch:
		if event.position.distance_to(_touch_origin) >= 20.0:
			_touch = -1
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and event.device != -1:
		if not TouchControls.is_control_position(event.position):
			var point: Vector2 = get_viewport().get_canvas_transform().affine_inverse() * event.position
			request(point, pick_target(point))
			get_viewport().set_input_as_handled()

func blocked() -> bool:
	return get_tree().paused or DialogueManager.is_active or SceneChanger.is_transitioning

func pick_target(point: Vector2) -> Node2D:
	var best: Node2D
	var score := INF
	for candidate in get_tree().get_nodes_in_group("world_interactables"):
		if not candidate.is_visible_in_tree() or candidate.is_queued_for_deletion():
			continue
		for sprite in candidate.find_children("*", "Sprite2D", true, false):
			if not sprite.is_visible_in_tree() or sprite.texture == null:
				continue
			var rect: Rect2 = sprite.get_rect()
			if rect.grow(4.0).has_point(sprite.to_local(point)):
				# Small characters remain selectable in front of large building art.
				var area: float = rect.get_area() * absf(sprite.global_scale.x * sprite.global_scale.y)
				if area < score:
					score = area
					best = candidate
	return best

func request(point: Vector2, object: Node2D = null) -> void:
	cancel()
	if blocked():
		return
	destination = point.snapped(Vector2.ONE * STEP)
	target = object
	_has_target = object != null
	active = true
	_pending = true
	_retries = 0
	global_position = point
	_marker_ok = true
	_marker_time = 1.2
	queue_redraw()

func cancel() -> void:
	active = false
	searching = false
	_pending = false
	route.clear()
	_open.clear()
	_cost.clear()
	_parents.clear()
	_closed.clear()
	target = null
	_has_target = false
	_touch = -1
	_marker_time = 0.0
	queue_redraw()

func _physics_process(delta: float) -> void:
	if blocked():
		cancel()
		return
	if _has_target and (not is_instance_valid(target) or target.is_queued_for_deletion() or not target.is_visible_in_tree()):
		cancel()
		return
	_marker_time = maxf(0.0, _marker_time - delta)
	queue_redraw()
	if not active or player.is_moving:
		return
	if _pending:
		_pending = false
		_begin_search()
	if searching:
		_search_slice()

func _begin_search() -> void:
	route.clear()
	_open.clear()
	_cost.clear()
	_parents.clear()
	_closed.clear()
	var start: Vector2 = player.global_position
	_open.append(start)
	_cost[start] = 0.0
	_best = start
	_best_distance = _distance(start)
	var base := get_tree().current_scene.get_node_or_null("MapLayered/Base") as Sprite2D
	if base:
		_bounds = base.global_transform * base.get_rect()
		_bounds = _bounds.grow(-12.0)
	else:
		_bounds = Rect2(start - Vector2.ONE * 2048, Vector2.ONE * 4096)
	searching = true

func _distance(point: Vector2) -> float:
	if is_instance_valid(target):
		return maxf(0.0, point.distance_to(target.interaction_point(point)) - target.interaction_reach())
	return point.distance_to(destination)

func _arrived(point: Vector2) -> bool:
	if is_instance_valid(target):
		return Focus.reachable_from(player, target, point)
	return point.is_equal_approx(destination)

func _search_slice() -> void:
	var deadline := Time.get_ticks_usec() + 2000
	for iteration in range(64):
		if _open.is_empty() or _closed.size() >= MAX_VISITS:
			# A wall/water tap resolves only to a nearby reachable tile; never
			# march to an unrelated shore or keep retrying an impossible target.
			if not is_instance_valid(target) and _best_distance <= STEP * 2.0:
				_finish_search(_best)
			else:
				_fail()
			return
		var index := 0
		var priority := INF
		for i in range(_open.size()):
			var p: Vector2 = _open[i]
			var value: float = _cost[p] + _distance(p)
			if value < priority:
				priority = value
				index = i
		var current := _open[index]
		_open.remove_at(index)
		_closed[current] = true
		var distance := _distance(current)
		if distance < _best_distance:
			_best_distance = distance
			_best = current
		if _arrived(current):
			_finish_search(current)
			return
		for direction in DIRECTIONS:
			var next: Vector2 = current + direction * STEP
			if not _bounds.has_point(next) or _closed.has(next):
				continue
			var cost: float = _cost[current] + STEP
			if _cost.has(next) and _cost[next] <= cost:
				continue
			if not player.can_step_from(current, direction):
				continue
			_parents[next] = current
			_cost[next] = cost
			if not _open.has(next):
				_open.append(next)
		if Time.get_ticks_usec() >= deadline:
			return

func _finish_search(end: Vector2) -> void:
	searching = false
	var cursor := end
	while _parents.has(cursor):
		route.push_front(cursor)
		cursor = _parents[cursor]
	_open.clear()
	global_position = end
	_marker_time = 1.2

func _fail() -> void:
	cancel()
	global_position = destination
	_marker_ok = false
	_marker_time = 0.9

func next_direction() -> Vector2:
	if not active or searching or _pending:
		return Vector2.ZERO
	while not route.is_empty() and player.global_position.is_equal_approx(route[0]):
		route.pop_front()
	if not route.is_empty():
		return (route[0] - player.global_position).normalized()
	if is_instance_valid(target):
		if Focus.reachable_from(player, target, player.global_position):
			var selected := target
			var offset: Vector2 = selected.interaction_point(player.global_position) - player.global_position
			player.facing = Vector2(signf(offset.x), 0) if absf(offset.x) > absf(offset.y) else Vector2(0, signf(offset.y))
			if player.facing == Vector2.ZERO:
				player.facing = Vector2.DOWN
			cancel()
			selected.request_interaction(player)
		else:
			replan()
	else:
		cancel()
	return Vector2.ZERO

func replan() -> void:
	_retries += 1
	if _retries > 2:
		_fail()
		return
	route.clear()
	_pending = true

func _draw() -> void:
	if _marker_time <= 0.0 and not active:
		return
	var color := Color(0.96, 0.88, 0.53, 0.85) if _marker_ok else Color(0.85, 0.42, 0.30, 0.9)
	draw_arc(Vector2.ZERO, 11.0, 0, TAU, 28, color, 2.0, true)
	if _marker_ok:
		draw_circle(Vector2.ZERO, 3.0, color)
	else:
		draw_line(Vector2(-5, -5), Vector2(5, 5), color, 2.0, true)
		draw_line(Vector2(-5, 5), Vector2(5, -5), color, 2.0, true)
