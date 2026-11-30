extends Resource
class_name ItemData

## Static definition for an inventory item. Quantities live in GameState.inventory.
@export var item_id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var category: String = "material"
@export var max_stack: int = 99
@export var is_consumable: bool = false
@export var health_restore: int = 0
@export var stamina_restore: int = 0
@export var source: String = ""

func is_equipment() -> bool:
	return category in ["weapon", "tool"]

func _init(p_item_id: String = "", p_display_name: String = "", p_category: String = "material", p_max_stack: int = 99, p_is_consumable: bool = false, p_health_restore: int = 0, p_stamina_restore: int = 0, p_source: String = "") -> void:
	item_id = p_item_id
	display_name = p_display_name
	category = p_category
	max_stack = maxi(1, p_max_stack)
	is_consumable = p_is_consumable
	health_restore = maxi(0, p_health_restore)
	stamina_restore = maxi(0, p_stamina_restore)
	source = p_source

