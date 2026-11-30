extends Node

## Connects the single-player world clock, survival inventory, encounters and HUD.
const Combat := preload("res://scenes/combat/WorldCombat.gd")
const Director := preload("res://scenes/world/RaidDirector.gd")
const Journal := preload("res://scenes/world/QuestTracker.gd")
const HUD := preload("res://ui/FrontierHUD.tscn")
const Structures := preload("res://scenes/world/DefenseStructures.gd")
const REPAIR_COST := {"wood": 10, "stone": 8, "essence": 2}

var world
var player: CharacterBody2D
var core: Marker2D
var survival
var combat := Combat.new()
var director := Director.new()
var journal := Journal.new()
var structures := Structures.new()
var hud
var core_hp := 300
var repaired := false
var finished := false
var showing_result := false
var hud_elapsed := 0.0
var previous_essence := 0
var previous_inventory: Dictionary = {}
var had_short_sword := false

func _ready() -> void:
	world = get_parent()
	# World creates the local player during its own _ready.
	call_deferred("_bind_world")

func _bind_world() -> void:
	player = world._local_player()
	core = world.get_node("Markers/CoreMarker")
	survival = get_node("/root/SurvivalSystem")
	add_child(combat)
	add_child(director)
	add_child(journal)
	journal.add_to_group("frontier_quest_trackers")
	add_child(structures)
	structures.setup(ProductionSystem, world.get_node("Entities"))
	ProductionSystem.watchtower_available = _core_repaired
	ProductionSystem.building_placed.connect(_building_placed)
	ProductionSystem.craft_completed.connect(_crafted)
	hud = HUD.instantiate()
	add_child(hud)
	world.get_node("FrontierInteractions").river.feedback.connect(_fishing_feedback)
	ProductionSystem.build_answer.connect(hud.notify)
	combat.setup(player, world.get_node("Entities"), core)
	player.bind_frontier_controls(survival, _swing_weapon)
	if player.has_signal("interaction_performed"):
		player.interaction_performed.connect(_interaction_feedback)
	survival.inventory_changed.connect(_equip_weapon)
	_equip_weapon(survival.inventory)
	var markers := {}
	for key in ["A", "B", "C"]:
		markers[key] = world.get_node("Markers/SpawnPoint" + key)
	markers.BridgeWaypoint = world.get_node("Markers/BridgeWaypoint")
	director.setup(combat.spawn_enemy, markers, func(): return repaired and core_hp > 0)
	combat.player_damaged.connect(_player_hit)
	combat.structure_damaged.connect(_structure_hit)
	combat.enemy_defeated.connect(func(kind: String, _raid: bool): journal.record("kill", kind))
	combat.loot_collected.connect(_add_items)
	combat.swing_hit.connect(func(): hud.feedback("hit"))
	director.reward_granted.connect(_add_items)
	journal.reward_granted.connect(_add_items)
	director.night_cleared.connect(_night_cleared)
	director.victory.connect(_victory)
	director.attempt_failed.connect(_failed)
	hud.retry_requested.connect(_retry)
	hud.continue_requested.connect(_continue_playing)
	previous_inventory = survival.inventory_snapshot()
	survival.inventory_changed.connect(_inventory_changed)
	survival.food_eaten.connect(func(item: String): journal.record("eat", item))
	survival.food_eaten.connect(_refresh_hud.unbind(1))
	survival.gathering_hit.connect(func(): hud.feedback("gather"))
	world.night_started.connect(_night_started)
	world.hud_layer.hide()
	survival.quickbar_changed.connect(_refresh_hud.unbind(2))
	combat.spawn_patrols()
	_refresh_hud()

func _night_started(_calendar_day: int) -> void:
	if finished:
		return
	combat.clear_enemies()
	director.start_night(director.cleared_nights + 1)
	_refresh_hud()

func _night_cleared(night: int) -> void:
	journal.record("night", str(night))
	if night < 3:
		_dawn(world.day + 1)
		hud.notify("守住第 %d 夜！获得木材 ×6、矿石 ×2" % night)

func _victory() -> void:
	finished = true
	_result(true, "第三夜总攻已击退，核心还剩 %d 点生命。" % core_hp)

func _failed(reason: String) -> void:
	_result(false, reason)

func _result(won: bool, detail: String) -> void:
	if showing_result:
		return
	showing_result = true
	world.get_node("FrontierInteractions").river.cancel_local()
	_refresh_hud()
	get_tree().paused = true
	hud.show_result(won, detail)

func _retry() -> void:
	showing_result = false
	get_tree().paused = false
	core_hp = 500 if repaired else 300
	survival.reset_day()
	player.global_position = core.global_position + Vector2(0, 48)
	_dawn(world.day)

func _continue_playing() -> void:
	showing_result = false
	get_tree().paused = false
	_dawn(world.day + 1)

func _dawn(day_number: int) -> void:
	combat.clear_enemies()
	world.day = day_number
	world.elapsed_in_day = 0.0
	world.beacon_active = false
	world._set_phase("morning")
	survival.restore_stamina(survival.max_stamina)
	combat.spawn_patrols()
	_refresh_hud()

func _player_hit(amount: int, _direction: Vector2) -> void:
	if showing_result:
		return
	survival.apply_damage(amount)
	hud.feedback("hurt")
	if survival.health <= 0:
		director.fail("你在边境倒下了。休整后可从当天清晨重新出发。")

func _structure_hit(target: Node2D, amount: int) -> void:
	if showing_result:
		return
	if target == core:
		core_hp = maxi(0, core_hp - amount)
		if core_hp == 0:
			director.fail("营地核心已失守。返回清晨重新布防。")
	else:
		structures.damage(target, amount)
	_refresh_hud()

func can_ignite() -> bool:
	return repaired and not finished and not showing_result and not director.active

func _core_repaired() -> bool:
	return repaired

func repair_core() -> bool:
	if repaired or not survival.has_items(REPAIR_COST):
		return false
	for item: String in REPAIR_COST:
		survival.remove_item(item, REPAIR_COST[item])
	repaired = true
	core_hp = 500
	journal.record("repair", "camp_core")
	hud.notify("营地核心已修复，已解锁烽火与箭塔。")
	_refresh_hud()
	return true

func _add_items(items: Dictionary) -> void:
	for item: String in items:
		survival.add_item(item, items[item])

func _inventory_changed(items: Dictionary) -> void:
	var essence := int(items.get("essence", 0))
	var gained := essence - previous_essence
	previous_essence = essence
	if gained > 0:
		journal.record("collect", "essence", gained)
	for item_id: String in items.keys():
		var delta := int(items.get(item_id, 0)) - int(previous_inventory.get(item_id, 0))
		if delta > 0 and player != null:
			hud.show_material_gain(item_id, delta, player.global_position)
	previous_inventory = items.duplicate(true)

func _fishing_feedback(message: String, sound: String) -> void:
	if sound == "fish_bite":
		hud.notify("") # The contextual prompt and the float now show the strike window.
	elif not message.is_empty():
		hud.notify(message)
	hud.feedback(sound)

func _interaction_feedback(_target: Node, result: Variant) -> void:
	if hud == null or not result is Dictionary:
		return
	var message := String((result as Dictionary).get("message", ""))
	if not message.is_empty():
		hud.notify(message)

func _building_placed(record: Dictionary) -> void:
	journal.record("build", record.building_id)
	hud.notify("建造完成 · %s" % ProductionSystem.get_building_definition(record.building_id).name)

func _crafted(result: Dictionary) -> void:
	if result.get("ok", false):
		journal.record("craft", result.recipe)

func _process(delta: float) -> void:
	if hud == null:
		return
	hud_elapsed += delta
	if hud_elapsed >= 0.15:
		hud_elapsed = 0.0
		_refresh_hud()

func _refresh_hud() -> void:
	world.get_node("Entities/CoreBeacon").set_state(repaired, director.active)
	var names: Array[String] = []
	for item: String in survival.quickbar:
		names.append("%s ×%d" % [survival.item_name(item), survival.inventory.get(item, 0)])
	var quest := journal.summary().split("\n", true, 1)
	hud.update_state({
		"day": world.day, "phase": world.phase, "finished": finished,
		"time_text": "防守中" if director.active else world._format_time(world._phase_remaining()),
		"hp": survival.health, "max_hp": survival.max_health, "stamina": survival.stamina,
		"max_stamina": survival.max_stamina, "core_hp": core_hp, "core_max_hp": 500 if repaired else 300,
		"hotbar": names, "item_ids": survival.quickbar, "selected_slot": survival.selected_quickbar_index,
		"materials": survival.inventory,
		"quest_title": quest[0], "quest_detail": quest[1] if quest.size() > 1 else "",
		"remaining_enemies": director.remaining, "hint": _hint()
	})

func _hint() -> String:
	if not ProductionOverlay.active_building.is_empty():
		var preview: Dictionary = ProductionSystem.build_preview
		return "%s　·　左键放置　Esc 取消" % preview.get("message", "选择空地")
	var action := str(player.get("current_interaction_prompt"))
	if not action.is_empty() and not action.begins_with("营地核心") and not action.begins_with("按 E 烤食"):
		return action

	if survival.selected_item() == "fishing_rod" and (action.is_empty() or action.begins_with("营地核心")):
		return "钓鱼 · 到营地南边的河岸，靠近鱼群按 E 或空格抛竿"
	if player.global_position.distance_to(core.global_position) <= 72.0:
		if not repaired:
			return "R 修复核心 · 木材 10 / 石材 8 / 精华 2     B 制作与建造"
		if can_ignite():
			return "F 点燃烽火 · 提前迎战第 %d 夜" % (director.cleared_nights + 1)
	return action if not action.is_empty() else "WASD 移动   E 交互   C 建造菜单   1–8 切换   空格 挥砍"

func _unhandled_input(event: InputEvent) -> void:
	if hud == null or showing_result or not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_R:
			if player.global_position.distance_to(core.global_position) <= 72.0 and not repaired:
				if not repair_core():
					hud.notify("修复还需木材 ×10、石材 ×8、魔法精华 ×2")
				get_viewport().set_input_as_handled()
		KEY_F:
			if can_ignite() and world.ignite_beacon():
				get_viewport().set_input_as_handled()

func _equip_weapon(items: Dictionary) -> void:
	var has_sword := int(items.get("short_sword", 0)) > 0
	if has_sword == had_short_sword:
		return
	had_short_sword = has_sword
	var weapon := "short_sword" if has_sword else "wood_club"
	if survival.quickbar[0] in ["wood_club", "short_sword"] and survival.quickbar[0] != weapon:
		survival.set_quickbar_slot(0, weapon)

func _swing_weapon(direction: Vector2) -> bool:
	var weapon: String = survival.selected_item()
	if showing_result or int(survival.inventory.get(weapon, 0)) <= 0:
		return false
	if not combat.attack(weapon, direction):
		return false
	hud.feedback("swing")
	return true
