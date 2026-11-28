extends Resource
class_name RecipeData

## Ingredient quantities use item_id -> amount. Runtime inventory stays in GameState.
@export var recipe_id: String = ""
@export var display_name: String = ""
@export var output_item_id: String = ""
@export var output_amount: int = 1
@export var station: String = "workbench"
@export var ingredients: Dictionary = {}
@export var craft_seconds: float = 0.0

func _init(p_recipe_id: String = "", p_display_name: String = "", p_output_item_id: String = "", p_output_amount: int = 1, p_station: String = "workbench", p_ingredients: Dictionary = {}, p_craft_seconds: float = 0.0) -> void:
	recipe_id = p_recipe_id
	display_name = p_display_name
	output_item_id = p_output_item_id
	output_amount = maxi(1, p_output_amount)
	station = p_station
	ingredients = p_ingredients.duplicate(true)
	craft_seconds = maxf(0.0, p_craft_seconds)

func can_craft(inventory: Dictionary) -> bool:
	for item_id: String in ingredients:
		if int(inventory.get(item_id, 0)) < int(ingredients[item_id]):
			return false
	return true

