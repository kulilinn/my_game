extends Node2D

const RANGE := 220.0
const INTERVAL := 1.2
const DAMAGE := 12
const PROJECTILE_SPEED := 420.0
var _cooldown := 0.0

func _physics_process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if _cooldown > 0.0:
		return
	var target: Node2D
	var nearest := RANGE * RANGE
	for node in get_tree().get_nodes_in_group("frontier_enemies"):
		var enemy := node as Node2D
		if not is_instance_valid(enemy) or enemy.is_queued_for_deletion() or not enemy.has_method("take_hit"):
			continue
		var distance := global_position.distance_squared_to(enemy.global_position)
		if distance <= nearest:
			target = enemy
			nearest = distance
	if target == null:
		return
	var arrow := Arrow.new()
	arrow.target = weakref(target)
	add_child(arrow)
	arrow.position = Vector2(0, -14)
	_cooldown = INTERVAL

class Arrow extends Node2D:
	var target: WeakRef

	func _physics_process(delta: float) -> void:
		var enemy := target.get_ref() as Node2D
		if enemy == null or enemy.is_queued_for_deletion() or not enemy.is_inside_tree():
			queue_free()
			return
		var destination := enemy.global_position
		rotation = global_position.angle_to_point(destination)
		global_position = global_position.move_toward(destination, PROJECTILE_SPEED * delta)
		if global_position.distance_squared_to(destination) <= 9.0:
			enemy.call("take_hit", DAMAGE)
			queue_free()

	func _draw() -> void:
		draw_line(Vector2(-10, 0), Vector2.ZERO, Color("f4d998"), 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(3, 0), Vector2(-2, -2), Vector2(-2, 2)]), Color("fcf3d0"))
