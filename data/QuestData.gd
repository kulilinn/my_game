extends Resource
class_name QuestData

## One objective in the eight-step main quest chain.
@export var quest_id: String = ""
@export var order: int = 0
@export var title: String = ""
@export_multiline var description: String = ""
@export var objective_type: String = "collect"
@export var target_id: String = ""
@export var target_amount: int = 1
@export var reward_items: Dictionary = {}
@export var unlocks: Array[String] = []

func _init(p_quest_id: String = "", p_order: int = 0, p_title: String = "", p_description: String = "", p_objective_type: String = "collect", p_target_id: String = "", p_target_amount: int = 1, p_reward_items: Dictionary = {}, p_unlocks: Array[String] = []) -> void:
	quest_id = p_quest_id
	order = maxi(0, p_order)
	title = p_title
	description = p_description
	objective_type = p_objective_type
	target_id = p_target_id
	target_amount = maxi(1, p_target_amount)
	reward_items = p_reward_items.duplicate(true)
	unlocks = p_unlocks.duplicate()

