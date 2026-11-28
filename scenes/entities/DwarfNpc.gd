extends Area2D

## Stationary Grin NPC. Instantiate this scene in Camp/World and call interact()
## from the shared E-key interaction layer.
signal dialogue_opened(dialogue: Dictionary)

@export var npc_id: String = "grin"
@export var display_name: String = "矮人老铁匠·格林"

func _ready() -> void:
	add_to_group("interactable")
	var collision := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collision == null:
		collision = CollisionShape2D.new()
		collision.name = "CollisionShape2D"
		var shape := CircleShape2D.new()
		shape.radius = 24.0
		collision.shape = shape
		add_child(collision)
	queue_redraw()

func interact() -> Dictionary:
	var dialogue := ProductionSystem.dwarf_dialogue()
	dialogue["npc_id"] = npc_id
	dialogue["name"] = display_name
	dialogue_opened.emit(dialogue)
	get_tree().call_group("frontier_quest_trackers", "record", "talk", "dwarf")
	return dialogue

func get_trade_options() -> Array[Dictionary]:
	return ProductionSystem.list_trades()

func trade(trade_id: String) -> Dictionary:
	return ProductionSystem.trade(trade_id)

func _draw() -> void:
	draw_circle(Vector2.ZERO, 20.0, Color("c88754"))
	draw_circle(Vector2(-7, -3), 3.0, Color("2a1d1a"))
	draw_circle(Vector2(7, -3), 3.0, Color("2a1d1a"))
	draw_line(Vector2(-10, 7), Vector2(10, 7), Color("2a1d1a"), 3.0)
	draw_string(ThemeDB.fallback_font, Vector2(-64, 38), display_name, HORIZONTAL_ALIGNMENT_CENTER, 128, 14, Color("ffe0a3"))
