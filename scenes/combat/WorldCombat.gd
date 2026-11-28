extends Node2D

signal player_damaged(amount: int, direction: Vector2)
signal structure_damaged(structure: Node2D, amount: int)
signal enemy_defeated(kind: String, is_raid: bool)
signal loot_collected(items: Dictionary)
signal swing_hit

const ENEMY := preload("res://scenes/combat/Enemy.tscn")
const PATROLS := {
	"wild_boar": [Vector2i(7, 7), Vector2i(15, 8), Vector2i(10, 13)],
	"skeleton": [Vector2i(48, 12), Vector2i(52, 26)],
	"orc_scout": [Vector2i(56, 14)],
}

class Pouch:
	var position: Vector2
	var items: Dictionary

class Fireball:
	var position: Vector2
	var direction: Vector2
	var age := 0.0

var player: CharacterBody2D
var entities: Node2D
var core: Node2D
var pouches: Array[Pouch] = []
var projectiles: Array[Fireball] = []
var cooldown := 0.0
var hurt_timer := 0.0
var knock_velocity := Vector2.ZERO
var swing_timer := 0.0
var swing_direction := Vector2.DOWN
var swing_half_angle := 0.0
var swing_range := 0.0
var elapsed := 0.0

func setup(actor: CharacterBody2D, entity_layer: Node2D, camp_core: Node2D) -> void:
	player = actor
	entities = entity_layer
	core = camp_core
	z_index = 10

func spawn_enemy(kind: String, at: Vector2, is_raid: bool, route := PackedVector2Array()) -> Node2D:
	var foe := ENEMY.instantiate() as CharacterBody2D
	entities.add_child(foe)
	foe.global_position = at
	foe.call("setup", self, kind, is_raid, route)
	return foe

func spawn_patrols() -> void:
	for kind: String in PATROLS:
		for cell: Vector2i in PATROLS[kind]:
			spawn_enemy(kind, (Vector2(cell) + Vector2(0.5, 0.5)) * 32.0, false)

func clear_enemies(raid_only := false) -> void:
	for foe in get_tree().get_nodes_in_group("frontier_enemies"):
		if foe.get("combat") == self and (not raid_only or foe.get("is_raid")):
			foe.remove_from_group("frontier_enemies")
			foe.set_physics_process(false)
			foe.queue_free()
	projectiles.clear()
	hurt_timer = 0.0
	knock_velocity = Vector2.ZERO
	swing_timer = 0.0
	cooldown = 0.0
	queue_redraw()

func attack(weapon: String, direction: Vector2) -> bool:
	if not is_instance_valid(player) or cooldown > 0.0 or weapon not in ["short_sword", "wood_club"]:
		return false
	var sword := weapon == "short_sword"
	cooldown = 0.5 if sword else 0.6
	swing_timer = 0.18
	swing_direction = direction.normalized() if not direction.is_zero_approx() else Vector2.DOWN
	swing_range = 55.0 if sword else 42.0
	swing_half_angle = deg_to_rad(69 if sword else 55)
	var origin := player.global_position
	var hit := false
	for foe: Node2D in get_tree().get_nodes_in_group("frontier_enemies"):
		var offset := foe.global_position - origin
		if offset.length() <= swing_range and (offset.is_zero_approx() or absf(swing_direction.angle_to(offset)) <= swing_half_angle):
			foe.call("take_hit", 20 if sword else 10, player, 145.0 if sword else 90.0)
			hit = true
	if hit:
		swing_hit.emit()
	queue_redraw()
	return true

func barrier_ahead(origin: Vector2, direction: Vector2) -> Node2D:
	var next := origin + direction * 9.0
	for barrier: Node2D in get_tree().get_nodes_in_group("frontier_barriers"):
		if not barrier.is_queued_for_deletion():
			var bounds := Rect2(barrier.global_position - Vector2(17, 17), Vector2(34, 34))
			if bounds.has_point(next):
				return barrier
	return null

func enemy_fell(foe: Node2D) -> void:
	var pouch := Pouch.new()
	pouch.position = foe.global_position
	pouch.items = foe.call("drops")
	pouches.append(pouch)
	enemy_defeated.emit(foe.get("kind"), foe.get("is_raid"))

func hit_player(amount: int, direction: Vector2) -> void:
	if hurt_timer > 0.0 or not is_instance_valid(player):
		return
	hurt_timer = 0.55
	knock_velocity = direction * 95.0
	player_damaged.emit(amount, direction)

func launch_fireball(origin: Vector2, target: Vector2) -> void:
	var fireball := Fireball.new()
	fireball.position = origin
	fireball.direction = origin.direction_to(target)
	projectiles.append(fireball)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player):
		return
	elapsed += delta
	cooldown = maxf(0.0, cooldown - delta)
	swing_timer = maxf(0.0, swing_timer - delta)
	hurt_timer = maxf(0.0, hurt_timer - delta)
	if knock_velocity.length_squared() > 1.0:
		player.move_and_collide(knock_velocity * delta)
		knock_velocity = knock_velocity.move_toward(Vector2.ZERO, delta * 720.0)
	for i in range(pouches.size() - 1, -1, -1):
		var pouch := pouches[i]
		if pouch.position.distance_to(player.global_position) <= 32.0:
			pouches.remove_at(i)
			loot_collected.emit(pouch.items)
	for i in range(projectiles.size() - 1, -1, -1):
		var shot := projectiles[i]
		shot.age += delta
		shot.position += shot.direction * (115.0 * delta)
		if shot.position.distance_to(player.global_position) <= 14.0:
			projectiles.remove_at(i)
			hit_player(22, shot.direction)
			# Defeat handlers may remove the remaining projectiles immediately.
			if projectiles.is_empty():
				break
		elif shot.age >= 3.0 or barrier_ahead(shot.position, shot.direction) != null:
			projectiles.remove_at(i)
	queue_redraw()

func _draw() -> void:
	for pouch in pouches:
		var p := to_local(pouch.position)
		p.y += roundf(sin(elapsed * 3.5))
		draw_rect(Rect2(p - Vector2(5, 4), Vector2(10, 8)), Color("663e35"))
		draw_rect(Rect2(p - Vector2(4, 3), Vector2(8, 6)), Color("de9b56"))
		draw_rect(Rect2(p - Vector2(2, 6), Vector2(4, 3)), Color("f9d893"))
	for shot in projectiles:
		var p := to_local(shot.position)
		draw_line(p - shot.direction * 12, p, Color("d25732"), 5)
		draw_circle(p, 6.0, Color("ff9041"))
		draw_circle(p, 3.0, Color("ffe699"))
	if not is_instance_valid(player):
		return
	var origin := to_local(player.global_position)
	if swing_timer > 0.0:
		var a := swing_direction.angle() - swing_half_angle
		var b := swing_direction.angle() + swing_half_angle
		var polygon := PackedVector2Array([origin])
		for i in 15:
			polygon.append(origin + Vector2.from_angle(lerpf(a, b, i / 14.0)) * swing_range)
		draw_colored_polygon(polygon, Color(1.0, 0.90, 0.55, swing_timer * 1.45))
		draw_arc(origin, swing_range, a, b, 16, Color(1.0, 0.95, 0.75, swing_timer * 5.0), 2.0)
	if hurt_timer > 0.0 and fmod(hurt_timer, 0.14) > 0.07:
		draw_rect(Rect2(origin - Vector2(8, 15), Vector2(16, 21)), Color(1, 1, 1, 0.7))
