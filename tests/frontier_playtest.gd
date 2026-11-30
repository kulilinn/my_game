extends "res://tests/playtest_driver.gd"

# Play through the real lobby, GUI, player input dispatcher and world. Positions
# are set only to skip the walk between independent interaction cases.

var actor: CharacterBody2D
var survival: Node
var feedback := {}

func _initialize() -> void:
	call_deferred("_run")



func harvest(kind: String, slot: Key, item: String, hits: int, yield_count: int) -> void:
	var nearest: ResourceNode
	for candidate in get_nodes_in_group("interactable"):
		if candidate is ResourceNode and candidate.node_type == kind:
			if nearest == null or actor.position.distance_to(candidate.position) < actor.position.distance_to(nearest.position):
				nearest = candidate
	check(nearest != null, kind + " exists")
	if nearest == null:
		return
	actor.global_position = nearest.global_position + Vector2(0, 12)
	var initial := int(survival.inventory.get(item, 0))
	if kind == "tree":
		key(KEY_1)
		key(KEY_E)
		check(not feedback.get("ok", true) and str(feedback.get("message")).contains("石斧"), "wrong tool explains how to chop")
	key(slot)
	for i in hits:
		key(KEY_E)
		check(feedback.get("ok", false) and not str(feedback.get("message", "")).is_empty(), kind + " interaction feedback")
	check(nearest.is_depleted and int(survival.inventory.get(item, 0)) == initial + yield_count, kind + " harvest payout")
	key(KEY_E)
	check(int(survival.inventory.get(item, 0)) == initial + yield_count, kind + " no second payout")

func _run() -> void:
	change_scene_to_file("res://scenes/main/MainLobby.tscn")
	await scene_changed
	await frames(3)
	current_scene.race_select.select(2)
	current_scene.name_edit.text = "试玩者"
	var start := button(current_scene, "开始新游戏")
	click(start.get_global_rect().get_center())
	await frames(8)
	check(current_scene != null and current_scene.scene_file_path.ends_with("World.tscn"), "new game opens world")
	if current_scene == null or not current_scene.has_method("_local_player"):
		quit(1)
		return
	actor = current_scene._local_player()
	survival = root.get_node("SurvivalSystem")
	var defense := current_scene.get_node("FrontierDefense")
	var overlay := root.get_node("ProductionOverlay")
	var prod := root.get_node("ProductionSystem")
	check(actor.player_name == "试玩者" and actor.race == "精灵", "identity preserved")
	check(not overlay.panel.visible, "world visible on arrival")
	key(KEY_C)
	check(overlay.panel.visible and overlay.category_mode and button(overlay.panel, "建筑") != null and button(overlay.panel, "装备") != null and button(overlay.panel, "消耗品") != null, "C opens the categorized production menu")
	key(KEY_C)
	check(not overlay.panel.visible, "C closes the production menu")
	check(defense.hud.action_grid.columns == 3 and defense.hud.action_buttons.size() == 9 and defense.hud.action_buttons[0].text.is_empty() and defense.hud.action_buttons[1].text.is_empty() and defense.hud.action_buttons[2].text.is_empty() and defense.hud.action_buttons[0].tooltip_text.contains("建造") and defense.hud.action_buttons[1].tooltip_text.contains("背包") and defense.hud.action_buttons[2].tooltip_text.contains("开垦"), "bottom-left action area is an icon-only 3x3 grid with hover names")
	defense.hud.action_buttons[1].pressed.emit()
	check(defense.hud.inventory_panel.visible and defense.hud.inventory_panel.grid.get_child_count() > 0, "backpack action opens the equipment inventory")
	defense.hud.action_buttons[1].pressed.emit()
	defense.hud.action_buttons[2].pressed.emit()
	check(survival.selected_item() == "hoe", "till action equips the hoe")
	defense.hud.action_buttons[0].pressed.emit()
	check(overlay.panel.visible and overlay.category_mode, "build action opens the categorized menu")
	key(KEY_C)
	for item in ["wood_club", "stone_axe", "stone_pickaxe", "hoe", "fishing_rod"]:
		check(survival.inventory.get(item, 0) > 0, "starter " + item)
	var grin: Node2D = current_scene.find_child("Grin", true, false)
	actor.global_position = grin.global_position + Vector2(0, 12)
	actor.interaction_performed.connect(func(_node: Node, result: Dictionary): feedback = result)
	key(KEY_E)
	check(defense.journal.counts.get("talk/dwarf", 0) == 1 and defense.hud.notice.text.contains("格林"), "NPC speaks and quest advances")
	key(KEY_1)
	key(KEY_SPACE)
	check(defense.combat.swing_timer > 0, "starting weapon swings")
	if DisplayServer.get_name() != "headless":
		var playing_swing := func(channel: AudioStreamPlayer) -> bool:
			return channel.playing and channel.stream == defense.hud.sounds["swing"]
		check(defense.hud.channels.any(playing_swing), "S01 starting weapon triggers its swing sound")
	for args in [["tree", KEY_2, "wood", 3, 3], ["stone", KEY_3, "stone", 3, 3], ["ore", KEY_3, "ore", 4, 2], ["herb", KEY_1, "herb", 1, 1]]:
		harvest.callv(args)
	check(defense.hud.material_labels["wood"].text.contains(str(survival.inventory.wood)), "top material bar follows gathered wood")
	check(defense.hud.material_icon_controls["wood"].tooltip_text == "木材" and defense.hud.material_labels["wood"].text == str(survival.inventory.wood), "material icons use hover names and a separate count row")
	actor.global_position = Vector2(800, 920)
	actor.facing_direction = Vector2.LEFT
	key(KEY_4)
	key(KEY_E)
	var plot: Node2D = current_scene.find_child("FarmPlot_0", true, false)
	check(plot != null, "hoe creates a free farm plot on empty ground")
	if plot == null:
		quit(1)
		return
	actor.global_position = plot.global_position
	var seeds := int(survival.inventory.get("wheat_seed", 0))
	for i in 2:
		key(KEY_E)
	check(plot.farm_system.get_plot(0).state in ["watered", "growing"] and survival.inventory.wheat_seed == seeds - 1, "farm uses seed and water")
	actor.global_position = Vector2(896, 800)
	actor.get_node("Camera2D").reset_smoothing()
	await frames(3)
	if not overlay.panel.visible:
		key(KEY_B)
	var bench := button(overlay.panel, "工作台 ")
	check(bench != null, "build menu offers workbench")
	if bench != null:
		var stock := int(survival.inventory.wood)
		var scroll := bench.get_parent().get_parent() as ScrollContainer
		scroll.ensure_control_visible(bench)
		await frames(2)
		click(bench.get_global_rect().get_center())
		check(overlay.active_building == "workbench", "click selects workbench")
		key(KEY_ESCAPE)
		check(overlay.active_building.is_empty() and survival.inventory.wood == stock, "cancel costs nothing")
		if not overlay.panel.visible:
			key(KEY_B)
		click(bench.get_global_rect().get_center())
		var at := Vector2(800, 896)
		click(root.canvas_transform * at)
		var built: Array = prod.get_placed_buildings()
		check(built.size() == 1 and built[0].position == at and survival.inventory.wood == stock - 8, "click places bench and charges once")
		check(not prod.validate_building("workbench", at, actor.position).ok, "overlap rejected")
		check(not prod.validate_building("wood_wall", actor.position, actor.position).ok, "underfoot rejected")
		check(not prod.validate_building("wood_wall", Vector2(768, 1184), actor.position).ok, "river rejected")
	if DisplayServer.get_name() != "headless":
		check(await wait_for_sounds(defense.hud.channels), "S02 interaction sounds finish and release their channels")
	print("Frontier playtest failures: ", failures)
	quit(1 if failures else 0)
