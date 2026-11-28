extends Resource
class_name ResourceNodeData

## Static definition for a harvestable node in the world.
@export var node_id: String = ""
@export var display_name: String = ""
@export var node_type: String = "resource"
@export var required_tool_id: String = ""
@export var hits_to_break: int = 1
@export var stamina_cost_per_hit: int = 0
@export var yield_item_id: String = ""
@export var yield_min: int = 1
@export var yield_max: int = 1
@export var respawn_seconds: float = 0.0
@export var is_safe_in_camp: bool = false

func _init(p_node_id: String = "", p_display_name: String = "", p_node_type: String = "resource", p_required_tool_id: String = "", p_hits_to_break: int = 1, p_stamina_cost_per_hit: int = 0, p_yield_item_id: String = "", p_yield_min: int = 1, p_yield_max: int = 1, p_respawn_seconds: float = 0.0, p_is_safe_in_camp: bool = false) -> void:
	node_id = p_node_id
	display_name = p_display_name
	node_type = p_node_type
	required_tool_id = p_required_tool_id
	hits_to_break = maxi(1, p_hits_to_break)
	stamina_cost_per_hit = maxi(0, p_stamina_cost_per_hit)
	yield_item_id = p_yield_item_id
	yield_min = maxi(0, p_yield_min)
	yield_max = maxi(yield_min, p_yield_max)
	respawn_seconds = maxf(0.0, p_respawn_seconds)
	is_safe_in_camp = p_is_safe_in_camp

func roll_yield(rng: RandomNumberGenerator = null) -> int:
	if yield_max <= yield_min:
		return yield_min
	var generator: RandomNumberGenerator = rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		generator.randomize()
	return generator.randi_range(yield_min, yield_max)

