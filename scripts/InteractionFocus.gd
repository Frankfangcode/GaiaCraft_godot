extends RefCounted
## One visible/actionable target across NPCs, ecological observations and map landmarks.
static func nearest(player: CharacterBody2D) -> Node:
	if not is_instance_valid(player):
		return null
	var best: Node = null
	var best_distance := INF
	var space := player.get_world_2d().direct_space_state
	for target in player.get_tree().get_nodes_in_group("world_interactables"):
		if not target.is_visible_in_tree():
			continue
		var point: Vector2 = target.interaction_point(player.global_position)
		var distance := player.global_position.distance_to(point)
		if distance > target.interaction_reach() or distance >= best_distance:
			continue
		var query := PhysicsRayQueryParameters2D.create(player.global_position, point, 1, [player.get_rid(), target.get_rid()])
		if not space.intersect_ray(query).is_empty():
			continue
		best = target
		best_distance = distance
	return best

static func reachable_from(player: CharacterBody2D, target: Node2D, from: Vector2) -> bool:
	if not is_instance_valid(target) or not target.is_visible_in_tree() or target.is_queued_for_deletion():
		return false
	var point: Vector2 = target.interaction_point(from)
	if from.distance_to(point) > target.interaction_reach():
		return false
	var query := PhysicsRayQueryParameters2D.create(from, point, 1, [player.get_rid(), target.get_rid()])
	return player.get_world_2d().direct_space_state.intersect_ray(query).is_empty()
