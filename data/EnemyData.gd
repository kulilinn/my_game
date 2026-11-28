extends Resource
class_name EnemyData

## Enemy combat and raid tuning. Loot quantities use item_id -> amount or [min, max].
@export var enemy_id: String = ""
@export var display_name: String = ""
@export var max_health: int = 1
@export var attack_damage: int = 0
@export var building_attack_damage: int = 0
@export var move_speed: float = 0.0
@export var aggro_range: float = 90.0
@export var leash_range: float = 180.0
@export var attack_range: float = 28.0
@export var attack_cooldown: float = 1.0
@export var knockback_resistance: float = 0.0
@export var loot_table: Dictionary = {}
@export var is_boss: bool = false
@export var spawn_nights: Array[int] = []

func _init(p_enemy_id: String = "", p_display_name: String = "", p_max_health: int = 1, p_attack_damage: int = 0, p_building_attack_damage: int = 0, p_move_speed: float = 0.0, p_aggro_range: float = 90.0, p_leash_range: float = 180.0, p_attack_range: float = 28.0, p_attack_cooldown: float = 1.0, p_knockback_resistance: float = 0.0, p_loot_table: Dictionary = {}, p_is_boss: bool = false, p_spawn_nights: Array[int] = []) -> void:
	enemy_id = p_enemy_id
	display_name = p_display_name
	max_health = maxi(1, p_max_health)
	attack_damage = maxi(0, p_attack_damage)
	building_attack_damage = maxi(0, p_building_attack_damage)
	move_speed = maxf(0.0, p_move_speed)
	aggro_range = maxf(0.0, p_aggro_range)
	leash_range = maxf(aggro_range, p_leash_range)
	attack_range = maxf(0.0, p_attack_range)
	attack_cooldown = maxf(0.05, p_attack_cooldown)
	knockback_resistance = clampf(p_knockback_resistance, 0.0, 1.0)
	loot_table = p_loot_table.duplicate(true)
	is_boss = p_is_boss
	spawn_nights = p_spawn_nights.duplicate()

