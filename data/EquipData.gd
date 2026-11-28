extends Resource
class_name EquipData

@export var equip_name: String = ""
@export var skill_style: String = ""
@export var base_power: int = 1
@export var max_durability: int = 100
@export var is_melee: bool = true

func _init(p_equip_name: String = "", p_skill_style: String = "", p_base_power: int = 1, p_max_durability: int = 100, p_is_melee: bool = true) -> void:
    equip_name = p_equip_name
    skill_style = p_skill_style
    base_power = p_base_power
    max_durability = p_max_durability
    is_melee = p_is_melee
