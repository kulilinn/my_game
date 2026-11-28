extends Node2D

## Visual/interaction adapter for a state entry held by ProductionSystem.
## The state remains in the autoload so it survives scene changes.
signal interaction_requested(building: Dictionary)

var building_id: String = ""
var production_id: int = -1
var building_state: Dictionary = {}

func setup(state: Dictionary) -> void:
	add_to_group("interactable")
	building_state = state.duplicate(true)
	production_id = int(building_state.get("id", -1))
	building_id = String(building_state.get("building_id", ""))
	position = building_state.get("position", Vector2.ZERO)
	_ensure_collision()
	queue_redraw()

func refresh(state: Dictionary) -> void:
	setup(state)

func get_building_rect() -> Rect2:
	var definition := ProductionSystem.get_building_definition(building_id)
	var cells: Vector2i = definition.get("size", Vector2i.ONE)
	return Rect2(position, Vector2(cells.x * ProductionSystem.GRID_SIZE, cells.y * ProductionSystem.GRID_SIZE))

func interact() -> Dictionary:
	var result: Dictionary
	if building_id == "wood_gate":
		result = ProductionSystem.toggle_gate(production_id)
	else:
		result = ProductionSystem.repair_building(production_id)
	interaction_requested.emit(result.get("building", building_state))
	return result

func _ensure_collision() -> void:
	var collision := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collision == null:
		collision = CollisionShape2D.new()
		collision.name = "CollisionShape2D"
		add_child(collision)
	var shape := collision.shape as RectangleShape2D
	if shape == null:
		shape = RectangleShape2D.new()
		collision.shape = shape
	var rect := get_building_rect()
	shape.size = rect.size
	collision.position = rect.size * 0.5

func _draw() -> void:
	var rect := get_building_rect()
	var local_rect := Rect2(Vector2.ZERO, rect.size)
	var color := Color("9d6b48")
	match building_id:
		"workbench": color = Color("b88958")
		"storage": color = Color("8060a4")
		"wood_gate": color = Color("b26d45") if not bool(building_state.get("open", false)) else Color("6b9467")
		"watchtower": color = Color("8d8f97")
		"farm_plot": color = Color("70503a")
	draw_rect(local_rect, color, true)
	draw_rect(local_rect, Color("f4d59a"), false, 2.0)
	var max_hp := int(building_state.get("max_hp", 0))
	if max_hp > 0:
		var hp := clampf(float(building_state.get("hp", max_hp)) / float(max_hp), 0.0, 1.0)
		draw_rect(Rect2(0, -7, rect.size.x, 4), Color("3b2730"), true)
		draw_rect(Rect2(0, -7, rect.size.x * hp, 4), Color("73d277"), true)
