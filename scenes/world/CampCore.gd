extends Node2D

const ART_LIBRARY: GDScript = preload("res://art/ArtLibrary.gd")

## Core interaction for cooking and direct consumption during the demo.

var _art_sprite: AnimatedSprite2D

func _ready() -> void:
	add_to_group("interactable")
	_build_art_sprite()
	queue_redraw()

func get_interaction_prompt(_player: Node) -> String:
	return "按 E 烤食并食用" if _has_food() else "营地核心：需要生鱼、生肉或小麦"

func interact(_player: Node = null) -> Dictionary:
	var survival := get_node_or_null("/root/SurvivalSystem")
	var production := get_node_or_null("/root/ProductionSystem")
	if survival == null or production == null:
		return {"ok": false, "message": "营地系统未就绪"}
	for recipe_id in ["cooked_fish", "cooked_meat", "bread"]:
		var recipe: Dictionary = production.get_recipe(recipe_id)
		var cost: Dictionary = recipe.get("cost", {})
		if survival.has_items(cost):
			var crafted: Dictionary = production.craft(recipe_id)
			if bool(crafted.get("ok", false)):
				return survival.consume_food(recipe_id).merged({"message": "已%s并食用" % String(recipe.get("name", recipe_id))})
	var herb_result: Dictionary = survival.consume_food("herb")
	if bool(herb_result.get("ok", false)):
		return herb_result.merged({"message": "食用草药"})
	return {"ok": false, "message": "没有可烤制或食用的食物"}

func _has_food() -> bool:
	var survival := get_node_or_null("/root/SurvivalSystem")
	if survival == null:
		return false
	var inventory: Dictionary = survival.get("inventory")
	return int(inventory.get("fish", 0)) > 0 or int(inventory.get("meat", 0)) > 0 or int(inventory.get("wheat", 0)) >= 3 or int(inventory.get("herb", 0)) > 0

func _draw() -> void:
	if ART_LIBRARY.external_art_enabled() and is_instance_valid(_art_sprite):
		draw_circle(Vector2(0, 8), 28.0, Color(1.0, 0.55, 0.18, 0.12))
		_draw_shadow_ellipse(Vector2(0, 14), Vector2(19, 6), Color(0.06, 0.08, 0.08, 0.42))
		return
	draw_circle(Vector2.ZERO, 24.0, Color("b6563e"))
	draw_circle(Vector2.ZERO, 16.0, Color("f0a34b"))
	draw_circle(Vector2.ZERO, 7.0, Color("ffe0a1"))

func _build_art_sprite() -> void:
	if not ART_LIBRARY.external_art_enabled():
		return
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	var animation := "burn"
	frames.add_animation(animation)
	frames.set_animation_speed(animation, 10.0)
	frames.set_animation_loop(animation, true)
	for index in 10:
		var frame: Texture2D = ART_LIBRARY.tiny_atlas("fire_02.png", Vector2i(64, 64), index)
		if frame != null:
			frames.add_frame(animation, frame)
	if frames.get_frame_count(animation) == 0:
		return
	_art_sprite = AnimatedSprite2D.new()
	_art_sprite.name = "PixelArt"
	_art_sprite.sprite_frames = frames
	_art_sprite.animation = animation
	_art_sprite.autoplay = animation
	_art_sprite.scale = Vector2(0.5, 0.5)
	_art_sprite.position = Vector2(0, -13)
	_art_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_art_sprite.z_index = 0
	add_child(_art_sprite)

func _draw_shadow_ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for index in 24:
		var angle := TAU * float(index) / 24.0
		points.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	draw_colored_polygon(points, color)
