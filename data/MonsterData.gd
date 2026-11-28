extends Resource
class_name MonsterData

@export var monster_name: String = ""
@export var max_hp: int = 1
@export var armor_class: int = 10
@export var defense: int = 0
@export var base_capture_dc: int = 10
@export var is_boss: bool = false

func _init(p_monster_name: String = "", p_max_hp: int = 1, p_armor_class: int = 10, p_defense: int = 0, p_base_capture_dc: int = 10, p_is_boss: bool = false) -> void:
    monster_name = p_monster_name
    max_hp = p_max_hp
    armor_class = p_armor_class
    defense = p_defense
    base_capture_dc = p_base_capture_dc
    is_boss = p_is_boss
