extends Node2D

const ART_LIBRARY: GDScript = preload("res://art/ArtLibrary.gd")

## Visual/interaction adapter for a state entry held by ProductionSystem.
## The state remains in the autoload so it survives scene changes.
signal interaction_requested(building: Dictionary)

var building_id: String = ""
var production_id: int = -1
var building_state: Dictionary = {}
var _art_sprite: Sprite2D

func setup(state: Dictionary) -> void:
	add_to_group("interactable")
	building_state = state.duplicate(true)
	production_id = int(building_state.get("id", -1))
	building_id = String(building_state.get("building_id", ""))
	position = building_state.get("position", Vector2.ZERO)
	_ensure_collision()
	_build_art_sprite()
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
	if ART_LIBRARY.external_art_enabled() and is_instance_valid(_art_sprite):
		draw_rect(local_rect.grow(3), Color(0.05, 0.08, 0.08, 0.35), true)
		_draw_health_bar(rect)
		return
	draw_rect(local_rect.grow(3), Color(0.05, 0.08, 0.08, 0.35), true)
	var color := Color("9d6b48")
	match building_id:
		"workbench":
			color = Color("b88958")
			draw_rect(Rect2(4, 7, rect.size.x - 8, 10), Color("e1b46e"), true)
			draw_rect(Rect2(8, 19, rect.size.x - 16, rect.size.y - 25), color, true)
			draw_line(Vector2(12, 22), Vector2(rect.size.x - 12, 22), Color("64442f"), 2.0)
			draw_circle(Vector2(rect.size.x * 0.5, rect.size.y * 0.65), 5.0, Color("5b3b30"))
		"storage":
			color = Color("8060a4")
			draw_rect(local_rect, color, true)
			draw_rect(Rect2(6, 6, rect.size.x - 12, rect.size.y - 12), Color("a983c4"), false, 3.0)
			draw_line(Vector2(8, rect.size.y * 0.5), Vector2(rect.size.x - 8, rect.size.y * 0.5), Color("5c4779"), 3.0)
			draw_circle(Vector2(rect.size.x * 0.5, rect.size.y * 0.5), 4.0, Color("efcf80"))
		"wood_gate":
			color = Color("b26d45") if not bool(building_state.get("open", false)) else Color("6b9467")
			draw_rect(local_rect, Color("4d3b34"), true)
			if bool(building_state.get("open", false)):
				draw_rect(Rect2(5, 5, rect.size.x - 10, rect.size.y - 10), color, false, 4.0)
			else:
				draw_rect(Rect2(5, 5, rect.size.x - 10, rect.size.y - 10), color, true)
				for x in range(9, int(rect.size.x) - 7, 10):
					draw_line(Vector2(x, 6), Vector2(x, rect.size.y - 6), Color("e1a261"), 2.0)
		"watchtower":
			color = Color("8d8f97")
			draw_rect(local_rect, Color("4b505b"), true)
			draw_rect(Rect2(7, 7, rect.size.x - 14, rect.size.y - 14), color, true)
			draw_line(Vector2(8, 8), Vector2(rect.size.x - 8, rect.size.y - 8), Color("d5c78f"), 2.0)
			draw_line(Vector2(rect.size.x - 8, 8), Vector2(8, rect.size.y - 8), Color("d5c78f"), 2.0)
		"farm_plot":
			color = Color("70503a")
			draw_rect(local_rect, color, true)
			for y in range(8, int(rect.size.y) - 4, 8):
				draw_line(Vector2(4, y), Vector2(rect.size.x - 4, y), Color("a77a4d"), 2.0)
		_:
			draw_rect(local_rect, color, true)
	draw_rect(local_rect, Color("f4d59a"), false, 2.0)
	var max_hp := int(building_state.get("max_hp", 0))
	if max_hp > 0:
		var hp := clampf(float(building_state.get("hp", max_hp)) / float(max_hp), 0.0, 1.0)
		draw_rect(Rect2(0, -7, rect.size.x, 4), Color("3b2730"), true)
		draw_rect(Rect2(0, -7, rect.size.x * hp, 4), Color("73d277"), true)

func _build_art_sprite() -> void:
	if not ART_LIBRARY.external_art_enabled() or building_id != "watchtower" or is_instance_valid(_art_sprite):
		return
	var art_texture: Texture2D = ART_LIBRARY.tiny_texture("watchtower.png")
	if art_texture == null:
		return
	_art_sprite = ART_LIBRARY.make_sprite(self, art_texture, Vector2(32, 0), Vector2(0.5, 0.5))
	_art_sprite.name = "PixelArt"
	_art_sprite.z_index = 1

func _draw_health_bar(rect: Rect2) -> void:
	var max_hp := int(building_state.get("max_hp", 0))
	if max_hp <= 0:
		return
	var hp := clampf(float(building_state.get("hp", max_hp)) / float(max_hp), 0.0, 1.0)
	draw_rect(Rect2(0, -7, rect.size.x, 4), Color("3b2730"), true)
	draw_rect(Rect2(0, -7, rect.size.x * hp, 4), Color("73d277"), true)
