extends "res://tests/playtest_driver.gd"

# A continuous keyboard route. No teleports, movement mocks or direct harvest calls.
var player: CharacterBody2D
var bag: Node
var hud: CanvasLayer

func _initialize() -> void:
	call_deferred("_run")

func walk_axis(target: float, horizontal: bool) -> void:
	var origin := player.position.x if horizontal else player.position.y
	var distance := target - origin
	var positive := KEY_D if horizontal else KEY_S
	var negative := KEY_A if horizontal else KEY_W
	var ticks := roundi(absf(distance) / player.move_speed * Engine.physics_ticks_per_second)
	if ticks > 0:
		await hold(positive if distance > 0 else negative, ticks)

func _run() -> void:
	change_scene_to_file("res://scenes/main/MainLobby.tscn")
	await scene_changed
	await frames(3)
	click(button(current_scene, "开始新游戏").get_global_rect().get_center())
	await scene_changed
	await frames(8)
	player = current_scene._local_player()
	bag = root.get_node("SurvivalSystem")
	var defense := current_scene.get_node("FrontierDefense")
	hud = defense.hud
	var screen_center := root.get_visible_rect().get_center()
	check(player.get_global_transform_with_canvas().origin.distance_to(screen_center) < 30, "W00 opening camera frames the character at spawn")
	await capture("01-camp")
	await walk_axis(802, true)
	await frames(12)
	check(player.global_position.distance_to(Vector2(800, 768)) < 52, "W01 walk from spawn to blacksmith")
	key(KEY_E)
	check(hud.notice.text.contains("格林") and defense.journal.counts.get("talk/dwarf", 0) == 1, "W02 walking targets the speaking NPC")

	await walk_axis(922, true)
	await frames(15)
	var tree := current_scene.get_node("Entities/tree_0")
	check(player.global_position.distance_to(tree.position) < 48 and hud.hint.text.contains("松树"), "W03 walk to visible pine and get its prompt")
	var before := int(bag.inventory.wood)
	key(KEY_2)
	var stamina := int(bag.stamina)
	bag.set_stamina(0)
	key(KEY_E)
	check(tree.hits_done == 0 and bag.inventory.wood == before and hud.notice.text.contains("体力不足"), "W04 exhaustion does not advance hits or award wood")
	bag.set_stamina(stamina)
	for i in 3:
		key(KEY_SPACE)
	check(tree.is_depleted and bag.inventory.wood == before + 3 and bag.stamina == stamina - 12, "W05 axe harvest costs exactly three swings")
	await capture("02-felled-pine")

	await walk_axis(672, true)
	await walk_axis(832, false)
	key(KEY_4)
	key(KEY_E)
	var plot := current_scene.get_node("Entities/FarmPlot_0")
	var seeds := int(bag.inventory.wheat_seed)
	var wheat := int(bag.inventory.get("wheat", 0))
	for i in 2:
		key(KEY_E)
	key(KEY_E)
	check(bag.inventory.wheat_seed == seeds - 1 and bag.inventory.get("wheat", 0) == wheat, "W06 early harvest does not pay or take another seed")
	player.global_position = Vector2(752, 832)
	player.facing_direction = Vector2.RIGHT
	key(KEY_E)
	var grass_plot := current_scene.get_node("Entities/FarmPlot_1")
	check(plot.farm_system.get_plot(0).state in ["watered", "growing"] and grass_plot.farm_system.get_plot(1).state == "tilled", "W07 only the chosen free ground changes")
	check(grass_plot.get_interaction_prompt(player).contains("播种"), "W17 a new free plot starts untilled")
	await walk_axis(752, true)
	key(KEY_E)
	check(grass_plot.get_interaction_prompt(player).contains("浇水"), "W18 free plot advances through the crop actions")
	await walk_axis(685, true)
	# The real scene advances the crop and resource clocks. Fixed FPS accelerates wall time only.
	while plot.farm_system.get_plot(0).state != "mature" and current_scene.elapsed_in_day < 75:
		await physics_frame
	check(plot.farm_system.get_plot(0).state == "mature", "W08 crop ripens without another interaction")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var pixel := Vector2i(plot.get_global_transform_with_canvas() * Vector2(-9, -9))
		var tint := image.get_pixelv(pixel)
		check(tint.r > tint.g + 0.06 and tint.r > 0.58, "V01 mature bed turns gold on screen before harvest")
		await capture("05-ripe-field")
	check(not tree.is_depleted and tree.hits_done == 0 and not tree._footprint.disabled, "W09 timed regrowth restores tree and trunk collision")
	key(KEY_E)
	check(bag.inventory.wheat == wheat + 3 and bag.inventory.wheat_seed == seeds - 1 and defense.journal.counts.get("harvest", 0) == 1, "W10 mature crop awards grain, returns its seed and records harvest")

	await walk_axis(688, true)
	await walk_axis(1124, false)
	await hold(KEY_S, 45)
	check(player.position.y > 1125 and player.position.y < 1152, "W11 north bank physically blocks entry into water")
	var fishing := current_scene.get_node("FrontierInteractions").fishing_system as FishingSystem
	var fish := int(bag.inventory.get("fish", 0))
	key(KEY_5)
	key(KEY_E)
	key(KEY_E)
	check(fishing.state == FishingSystem.State.WAITING and bag.inventory.get("fish", 0) == fish, "W12 early reel does not award fish")
	var pre_miss := int(bag.stamina)
	await create_timer(6.5).timeout
	check(fishing.state == FishingSystem.State.IDLE and bag.stamina == pre_miss - 1 and bag.inventory.get("fish", 0) == fish, "W13 missed bite pays nothing and costs one stamina")
	key(KEY_E)
	for i in 300:
		if fishing.state == FishingSystem.State.BITE:
			break
		await physics_frame
	key(KEY_E)
	check(bag.inventory.get("fish", 0) == fish + 1 and fishing.state == FishingSystem.State.IDLE and defense.journal.counts.get("catch/fish", 0) == 1, "W14 reel in bite window awards fish and quest credit")
	await walk_axis(1448, true)
	await walk_axis(1312, false)
	check(player.position.distance_to(Vector2(1448, 1312)) < 9, "W15 cross the bridge to the south bank by walking")
	await capture("03-south-bank")
	await walk_axis(1134, false)
	check(player.position.y < 1152, "W16 cross bridge back to camp side")
	await defend_first_night(defense)
	if current_scene.day == 2:
		await wait_for_unattended_raid(defense)
	if DisplayServer.get_name() != "headless":
		check(await wait_for_sounds(hud.channels), "final combat sounds finish before closing the window")
	print("Walk and harvest failures: ", failures)
	quit(1 if failures else 0)

func defend_first_night(defense: Node) -> void:
	await walk_axis(866, true)
	await walk_axis(768, false)
	key(KEY_R)
	key(KEY_B)
	await menu_click("木材换矿石")
	await menu_click("木材换矿石")
	await menu_click("铁短剑")
	key(KEY_ESCAPE)
	key(KEY_1)
	await walk_axis(892, true)
	key(KEY_F)
	await frames(4)
	check(defense.repaired and bag.selected_item() == "short_sword" and defense.director.active, "W19 return on foot, repair the core, craft a sword and light the beacon")
	var enemies_reached_camp := {}
	var saw_first_enemy := false
	for tick in 2400:
		if not defense.director.active:
			break
		# Wait on the east road, face the arriving wave and swing via the player controls.
		for foe in get_nodes_in_group("frontier_enemies"):
			if foe.is_raid and player.position.distance_to(foe.position) <= 55.0:
				enemies_reached_camp[foe.get_instance_id()] = true
				if defense.combat.cooldown <= 0.0:
					key(KEY_SPACE)
					if not saw_first_enemy:
						saw_first_enemy = true
						await capture("09-first-night")
				break
		await physics_frame
	check(enemies_reached_camp.size() == 4, "W20 all four east-road enemies reach a defender at camp (arrived %d)" % enemies_reached_camp.size())
	check(defense.director.cleared_nights == 1 and current_scene.day == 2 and current_scene.phase == "morning" and bag.health > 0 and defense.core_hp > 0, "W21 attacking with the player's sword completes the first night and returns to dawn")

func wait_for_unattended_raid(defense: Node) -> void:
	var phases: Array[String] = []
	current_scene.phase_changed.connect(func(phase: String, _day: int): phases.append(phase))
	# Run the complete second day on the ordinary game clock without lighting the beacon.
	for tick in 26_000:
		if defense.director.active or paused:
			break
		await physics_frame
	check(phases == ["day", "dusk", "night"] and defense.director.wave_night == 2, "W22 natural clock visits day and dusk before launching the second night")
	for tick in 3600:
		if paused:
			break
		await physics_frame
	check(paused and bag.health == 0 and defense.hud.modal_body.text.contains("倒下") and defense.core_hp > 0, "W23 undefended player falls to approaching enemies and receives the player-defeat prompt")
	if paused:
		click(defense.hud.modal_button.get_global_rect().get_center())
		await frames(4)
	check(not paused and current_scene.day == 2 and current_scene.phase == "morning" and bag.health == bag.max_health, "W24 retry after player defeat restores the second morning")
