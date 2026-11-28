extends Resource
class_name BuildingData

## Static definition for buildings placed on the 32 px world grid.
@export var building_id: String = ""
@export var display_name: String = ""
@export var footprint: Vector2i = Vector2i.ONE
@export var material_cost: Dictionary = {}
@export var max_health: int = 1
@export var blocks_movement: bool = true
@export var can_toggle: bool = false
@export var repair_item_id: String = "wood"
@export var repair_amount: int = 50
@export var repair_cost: int = 1
@export var attack_range: float = 0.0
@export var attack_damage: int = 0
@export var attack_interval: float = 1.2

func _init(p_building_id: String = "", p_display_name: String = "", p_footprint: Vector2i = Vector2i.ONE, p_material_cost: Dictionary = {}, p_max_health: int = 1, p_blocks_movement: bool = true, p_can_toggle: bool = false, p_repair_item_id: String = "wood", p_repair_amount: int = 50, p_repair_cost: int = 1, p_attack_range: float = 0.0, p_attack_damage: int = 0, p_attack_interval: float = 1.2) -> void:
	building_id = p_building_id
	display_name = p_display_name
	footprint = Vector2i(maxi(1, p_footprint.x), maxi(1, p_footprint.y))
	material_cost = p_material_cost.duplicate(true)
	max_health = maxi(1, p_max_health)
	blocks_movement = p_blocks_movement
	can_toggle = p_can_toggle
	repair_item_id = p_repair_item_id
	repair_amount = maxi(1, p_repair_amount)
	repair_cost = maxi(1, p_repair_cost)
	attack_range = maxf(0.0, p_attack_range)
	attack_damage = maxi(0, p_attack_damage)
	attack_interval = maxf(0.05, p_attack_interval)

func can_build(inventory: Dictionary) -> bool:
	for item_id: String in material_cost:
		if int(inventory.get(item_id, 0)) < int(material_cost[item_id]):
			return false
	return true

