extends Resource
class_name ToolData

## Tool and weapon properties shared by collection, farming, fishing and combat.
@export var tool_id: String = ""
@export var display_name: String = ""
@export var tool_type: String = "weapon"
@export var effective_resource: String = ""
@export var action_count: int = 1
@export var stamina_cost: int = 0
@export var attack_damage: int = 0
@export var attack_cooldown: float = 0.6
@export var attack_arc_degrees: float = 90.0
@export var knockback: float = 0.0
@export var max_durability: int = 100

func _init(p_tool_id: String = "", p_display_name: String = "", p_tool_type: String = "weapon", p_effective_resource: String = "", p_action_count: int = 1, p_stamina_cost: int = 0, p_attack_damage: int = 0, p_attack_cooldown: float = 0.6, p_attack_arc_degrees: float = 90.0, p_knockback: float = 0.0, p_max_durability: int = 100) -> void:
	tool_id = p_tool_id
	display_name = p_display_name
	tool_type = p_tool_type
	effective_resource = p_effective_resource
	action_count = maxi(1, p_action_count)
	stamina_cost = maxi(0, p_stamina_cost)
	attack_damage = maxi(0, p_attack_damage)
	attack_cooldown = maxf(0.05, p_attack_cooldown)
	attack_arc_degrees = clampf(p_attack_arc_degrees, 0.0, 360.0)
	knockback = maxf(0.0, p_knockback)
	max_durability = maxi(1, p_max_durability)

