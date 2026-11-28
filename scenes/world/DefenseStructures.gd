extends Node

## ProductionSystem owns building records and World renders their appearance.
const WATCHTOWER := preload("res://scenes/world/Watchtower.tscn")
var production: Node
var entities: Node2D
var actors: Dictionary = {}

func setup(buildings: Node, entity_layer: Node2D) -> void:
	production = buildings
	entities = entity_layer
	production.connect("buildings_changed", _sync)
	_sync(production.call("get_placed_buildings"))

func damage(target: Node2D, amount: int) -> void:
	if amount > 0 and is_instance_valid(target) and target.is_in_group("frontier_barriers"):
		production.call("damage_building", target.get_meta("production_id"), amount)

func _sync(records: Array) -> void:
	var current := {}
	for record: Dictionary in records:
		var kind: String = record["building_id"]
		if kind not in ["wood_gate", "wood_wall", "watchtower"]:
			continue
		var id: int = record["id"]
		current[id] = true
		var actor := actors.get(id) as Node2D
		if actor == null:
			var definition: Dictionary = production.call("get_building_definition", kind)
			var cells: Vector2i = definition.get("size", Vector2i.ONE)
			var size := Vector2(cells) * float(production.GRID_SIZE)
			actor = WATCHTOWER.instantiate() as Node2D if kind == "watchtower" else _create_barrier(size)
			entities.add_child(actor)
			actor.global_position = Vector2(record["position"]) + size * 0.5
			actor.set_meta("production_id", id)
			actors[id] = actor
		var standing := int(record["hp"]) > 0
		if kind == "watchtower":
			actor.set_physics_process(standing)
		else:
			_set_blocking(actor, standing and not bool(record.get("open", false)))
	for id: int in actors.keys():
		if not current.has(id):
			var actor: Node2D = actors[id]
			if actor.is_in_group("frontier_barriers"):
				_set_blocking(actor, false)
			actor.queue_free()
			actors.erase(id)

func _create_barrier(size: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_mask = 0
	var collider := CollisionShape2D.new()
	collider.name = "CollisionShape2D"
	var rectangle := RectangleShape2D.new()
	rectangle.size = size
	collider.shape = rectangle
	body.add_child(collider)
	return body

func _set_blocking(actor: Node2D, blocking: bool) -> void:
	var shape := actor.get_node("CollisionShape2D") as CollisionShape2D
	shape.set_deferred("disabled", not blocking)
	if blocking and not actor.is_in_group("frontier_barriers"):
		actor.add_to_group("frontier_barriers")
	elif not blocking and actor.is_in_group("frontier_barriers"):
		actor.remove_from_group("frontier_barriers")
