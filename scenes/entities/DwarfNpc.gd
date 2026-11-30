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
	if ArtLibrary.external_art_enabled():
		var sprite := Sprite2D.new()
		sprite.name = "Blacksmith"
		sprite.texture = preload("res://art/frontier/grin_idle.png")
		sprite.hframes = 8
		sprite.position = Vector2(0, -14)
		add_child(sprite)
		var idle := create_tween().set_loops()
		idle.tween_method(func(frame: int): sprite.frame = mini(frame, 7), 0, 8, 1.15)
	queue_redraw()

func get_interaction_prompt(_player: Node) -> String:
	return "E 与铁匠格林交谈"

func interact() -> Dictionary:
	var dialogue := ProductionSystem.dwarf_dialogue()
	dialogue["npc_id"] = npc_id
	dialogue["name"] = display_name
	dialogue["message"] = "格林：%s" % dialogue.text
	dialogue_opened.emit(dialogue)
	get_tree().call_group("frontier_quest_trackers", "record", "talk", "dwarf")
	return dialogue

func get_trade_options() -> Array[Dictionary]:
	return ProductionSystem.list_trades()

func trade(trade_id: String) -> Dictionary:
	return ProductionSystem.trade(trade_id)

func _draw() -> void:
	if ArtLibrary.external_art_enabled():
		_draw_shadow_ellipse(Vector2.ZERO, Vector2(11, 3), Color("25353a75"))
		draw_string(ThemeDB.fallback_font, Vector2(-40, 12), "铁匠·格林", HORIZONTAL_ALIGNMENT_CENTER, 80, 10, Color("ffebbc"))
		return
	_draw_shadow_ellipse(Vector2(0, 18), Vector2(20, 6), Color(0.06, 0.08, 0.08, 0.35))
	draw_rect(Rect2(-14, 1, 28, 22), Color("4b6a70"), true)
	draw_rect(Rect2(-11, -4, 22, 22), Color("c88754"), true)
	draw_rect(Rect2(-14, -13, 28, 7), Color("5b3e31"), true)
	draw_rect(Rect2(-18, -10, 36, 5), Color("85523b"), true)
	draw_circle(Vector2(-7, -2), 3.0, Color("2a1d1a"))
	draw_circle(Vector2(7, -2), 3.0, Color("2a1d1a"))
	draw_line(Vector2(-10, 6), Vector2(10, 6), Color("f0d3a4"), 3.0)
	draw_line(Vector2(-12, 12), Vector2(-19, 22), Color("d6a05e"), 3.0)
	draw_line(Vector2(12, 12), Vector2(19, 22), Color("d6a05e"), 3.0)
	draw_string(ThemeDB.fallback_font, Vector2(-64, 38), display_name, HORIZONTAL_ALIGNMENT_CENTER, 128, 14, Color("ffe0a3"))

func _draw_shadow_ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for index in 24:
		var angle := TAU * float(index) / 24.0
		points.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	draw_colored_polygon(points, color)
