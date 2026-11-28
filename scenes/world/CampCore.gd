extends Node2D

## Core interaction for cooking and direct consumption during the demo.

func _ready() -> void:
	add_to_group("interactable")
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
	draw_circle(Vector2.ZERO, 24.0, Color("b6563e"))
	draw_circle(Vector2.ZERO, 16.0, Color("f0a34b"))
	draw_circle(Vector2.ZERO, 7.0, Color("ffe0a1"))
