extends "res://tests/playtest_driver.gd"

var bag: Node
var prod: Node
var overlay: CanvasLayer
var actor: CharacterBody2D
var defense: Node

func _initialize() -> void:
	call_deferred("_run")

func place_actor(at: Vector2) -> void:
	actor.position = at
	actor.get_node("Camera2D").reset_smoothing()
	await frames(4)

func choose_building(caption: String) -> bool:
	if not overlay.panel.visible:
		key(KEY_B)
	var choice := button(overlay.panel, caption + " ")
	if choice == null:
		check(false, "missing menu button " + caption)
		return false
	(choice.get_parent().get_parent() as ScrollContainer).ensure_control_visible(choice)
	await frames(2)
	click(choice.get_global_rect().get_center())
	return true

# Compare pixels with just one sprite hidden for a frame. This checks the
# composed framebuffer, including camera, ground layer and foreground occlusion.
func contributed_pixels(sprite: CanvasItem, region: Rect2i) -> int:
	await RenderingServer.frame_post_draw
	var with_sprite := root.get_texture().get_image().get_region(region)
	sprite.hide()
	await RenderingServer.frame_post_draw
	var without := root.get_texture().get_image().get_region(region)
	sprite.show()
	var changed := 0
	for y in region.size.y:
		for x in region.size.x:
			if with_sprite.get_pixel(x, y) != without.get_pixel(x, y):
				changed += 1
	return changed

func sprite_region(node: Node2D, local_rect: Rect2) -> Rect2i:
	return Rect2i(node.get_global_transform_with_canvas() * local_rect)

func _visibility() -> void:
	await place_actor(Vector2(852, 803))
	var grin := current_scene.get_node("Entities/Grin")
	var npc_pixels := await contributed_pixels(grin.get_node("Blacksmith"), sprite_region(grin, Rect2(-18,-33,36,36)))
	check(npc_pixels > 80, "V02 blacksmith sprite visible above terrain (" + str(npc_pixels) + " pixels)")
	var tree := current_scene.get_node("Entities/tree_0")
	var hero := actor.get_node("PixelArt")
	hero.pause()
	var body := Rect2(-15, -26, 30, 27)
	await place_actor(tree.position + Vector2(0, -24))
	var hidden_pixels := await contributed_pixels(hero, sprite_region(actor, body))
	await capture("06-behind-tree")
	await place_actor(tree.position + Vector2(0, 22))
	var front_pixels := await contributed_pixels(hero, sprite_region(actor, body))
	await capture("07-in-front-of-tree")
	check(front_pixels > 80 and hidden_pixels < front_pixels * 0.6, "V03 canopy occludes player behind but not in front (%d vs %d pixels)" % [hidden_pixels, front_pixels])
	var grounded := true
	for resource in get_nodes_in_group("interactable"):
		if resource is ResourceNode:
			var sprite: Sprite2D = resource.get_node("PixelArt")
			var visible_source := sprite.texture.get_image().get_used_rect()
			var feet: Vector2 = sprite.transform * (sprite.offset + Vector2(0, visible_source.end.y))
			if absf(feet.y) > 3.0:
				grounded = false
	check(grounded, "V04 opaque art meets world interaction point for every resource")

func _run() -> void:
	change_scene_to_file("res://scenes/main/MainLobby.tscn")
	await scene_changed
	await frames(3)
	click(button(current_scene, "开始新游戏").get_global_rect().get_center())
	await scene_changed
	await frames(8)
	bag = root.get_node("SurvivalSystem")
	prod = root.get_node("ProductionSystem")
	overlay = root.get_node("ProductionOverlay")
	actor = current_scene._local_player()
	defense = current_scene.get_node("FrontierDefense")
	await _placement()
	await _combat()
	await _raid()
	await _finish_raids()
	await _new_run_and_economy()
	if DisplayServer.get_name() != "headless":
		await _visibility()
	print("Build combat and recovery failures: ", failures)
	quit(1 if failures else 0)

func _placement() -> void:
	await place_actor(Vector2(797, 866))
	var stock: Dictionary = bag.inventory.duplicate(true)
	if not await choose_building("木门"):
		return
	var gate := Vector2(800, 896)
	var occupied_cell := (actor.position / 32.0).floor() * 32.0
	click(root.canvas_transform * occupied_cell)
	if prod.get_placed_buildings().size() > 0:
		check(false, "B01 placement overlapped the actor")
		return
	check(bag.inventory == stock and overlay.active_building == "wood_gate", "B01 underfoot rejected without charging or leaving preview")
	click(root.canvas_transform * gate)
	click(root.canvas_transform * gate)
	check(prod.get_placed_buildings().size() == 1 and bag.inventory.wood == stock.wood - 6, "B02 double click places and charges once")
	if prod.get_placed_buildings().is_empty():
		return
	if not await choose_building("木门"):
		return
	click(root.canvas_transform * gate)
	check(prod.get_placed_buildings().size() == 1 and bag.inventory.wood == stock.wood - 6, "B03 overlap cannot charge again")
	key(KEY_ESCAPE)
	if not await choose_building("仓库"):
		return
	var wood := int(bag.inventory.wood)
	bag.remove_item("wood", wood)
	var poor: Dictionary = bag.inventory.duplicate(true)
	click(root.canvas_transform * Vector2(832, 928))
	check(bag.inventory == poor and prod.get_placed_buildings().size() == 1 and not prod.build_preview.ok, "B04 materials rechecked at click; no partial charge")
	key(KEY_B)
	check(overlay.panel.visible and overlay.active_building.is_empty() and prod.build_preview.is_empty(), "B05 B while placing cancels preview and opens menu")
	key(KEY_ESCAPE)
	bag.add_item("wood", wood)
	await place_actor(Vector2(816, 865))
	await hold(KEY_S, 28)
	check(actor.position.y < 896 and actor.position.y > 875, "B06 closed gate stops physics body")
	key(KEY_E)
	await hold(KEY_S, 38)
	check(prod.get_placed_buildings()[0].open and actor.position.y > 930, "B07 E opens gate and it becomes passable")

func _combat() -> void:
	await place_actor(Vector2(875, 810))
	key(KEY_1)
	await hold(KEY_D, 2)
	var combat = defense.combat
	var foe: Node = combat.spawn_enemy("wild_boar", actor.position + Vector2(30, 0), false)
	var behind: Node = combat.spawn_enemy("wild_boar", actor.position - Vector2(31, 0), false)
	foe.set_physics_process(false)
	behind.set_physics_process(false)
	var initial := int(foe.hp)
	key(KEY_SPACE)
	key(KEY_SPACE)
	check(foe.hp == initial - 10 and behind.hp == initial, "C01 facing arc and cooldown limit damage")
	var meat := int(bag.inventory.get("meat", 0))
	for hit in 4:
		await create_timer(0.65).timeout
		key(KEY_SPACE)
	await frames(4)
	check(not is_instance_valid(foe) and defense.journal.counts.get("kill/wild_boar", 0) == 1, "C02 real enemy defeat gives one quest credit")
	check(bag.inventory.get("meat", 0) == meat + 2 and combat.pouches.is_empty(), "C03 nearby drops are collected exactly once")
	behind.queue_free()
	var health := int(bag.health)
	combat.hit_player(10, Vector2.ZERO)
	combat.hit_player(10, Vector2.ZERO)
	check(bag.health == health - 10, "C04 invulnerability window blocks a second immediate hit")

func _raid() -> void:
	var core: Vector2 = defense.core.position
	await place_actor(core + Vector2(0, 44))
	key(KEY_F)
	check(not defense.director.active, "R01 unrepaired beacon cannot skip to night")
	var stock: Dictionary = bag.inventory.duplicate(true)
	key(KEY_R)
	key(KEY_R)
	check(defense.repaired and defense.core_hp == 500 and bag.inventory.wood == stock.wood - 10 and bag.inventory.stone == stock.stone - 8 and bag.inventory.essence == stock.essence - 2, "R02 repair charges once and upgrades the core")
	key(KEY_F)
	await frames(3)
	check(current_scene.phase == "night" and defense.director.active and defense.director.remaining == 4, "R03 F starts the actual first wave")
	var before: Dictionary = bag.inventory.duplicate(true)
	var buildings: Array = prod.get_placed_buildings()
	defense.combat.structure_damaged.emit(defense.core, 500)
	await frames(3)
	check(paused and defense.hud.shade.visible and not defense.director.active and not defense.hud.raid_banner.visible and not defense.hud.calendar.text.contains("防守中"), "R04 destruction opens retry dialog and clears the raid warning")
	var position_before := actor.position
	key(KEY_E)
	key(KEY_B)
	await hold(KEY_D, 10)
	check(actor.position.is_equal_approx(position_before) and bag.inventory == before and not overlay.panel.visible, "R05 modal blocks movement, production and interactions")
	await capture("04-retry")
	click(defense.hud.modal_button.get_global_rect().get_center())
	await frames(4)
	check(not paused and not defense.hud.shade.visible and current_scene.day == 1 and current_scene.phase == "morning", "R06 retry button returns to same morning")
	check(bag.health == bag.max_health and bag.stamina == bag.max_stamina and defense.core_hp == 500 and bag.inventory == before and prod.get_placed_buildings() == buildings, "R07 retry restores vitals and preserves structures/stock")
	key(KEY_F)
	await frames(4)
	check(defense.director.active and defense.director.remaining == 4, "R08 first wave can restart without duplicated enemies or rewards")

func _finish_raids() -> void:
	# Combat and damage are exercised in C01–C04. Fast-forward enemy HP here
	# to verify three complete scene/HUD transitions with the real wave spawner.
	var wood := int(bag.inventory.wood)
	var ore := int(bag.inventory.get("ore", 0))
	for night in range(1, 4):
		if night > 1:
			key(KEY_F)
		for tick in 1600:
			if not defense.director.active:
				break
			for foe in get_nodes_in_group("frontier_enemies"):
				if foe.is_raid:
					foe.take_hit(foe.hp)
			await physics_frame
		check(defense.director.cleared_nights == night and defense.journal.counts.get("night/%d" % night, 0) == 1, "R09 day %d clears and grants one quest credit" % night)
		if night < 3:
			check(current_scene.day == night + 1 and current_scene.phase == "morning" and bag.inventory.wood == wood + 6 * night and bag.inventory.ore == ore + 2 * night, "R10 dawn %d pays the scheduled reward once" % night)
	check(paused and defense.hud.shade.visible and defense.hud.won and defense.finished and not defense.hud.raid_banner.visible and not defense.hud.calendar.text.contains("防守中"), "R11 victory opens the win screen and clears the raid warning")
	await capture("08-victory")
	click(defense.hud.modal_button.get_global_rect().get_center())
	await frames(4)
	key(KEY_F)
	check(not paused and current_scene.day == 4 and current_scene.phase == "morning" and not defense.director.active, "R12 continue after victory resumes free play without restarting raids")

func _new_run_and_economy() -> void:
	# Return to the lobby in-process, so stale autoload state is observable.
	key(KEY_7)
	change_scene_to_file("res://scenes/main/MainLobby.tscn")
	await scene_changed
	await frames(4)
	click(button(current_scene, "开始新游戏").get_global_rect().get_center())
	await scene_changed
	await frames(8)
	actor = current_scene._local_player()
	defense = current_scene.get_node("FrontierDefense")
	check(prod.placed_buildings.is_empty() and prod.build_preview.is_empty() and bag.inventory.wood == 24 and current_scene.day == 1 and not defense.repaired, "E01 new game clears old buildings, supplies and day")
	check(bag.selected_item() == "wood_club", "E02 new game selects starting weapon after previous hotbar use")
	key(KEY_B)
	var initial: Dictionary = bag.inventory.duplicate(true)
	await menu_click("铁短剑")
	check(bag.inventory == initial and overlay.status_label.text.contains("材料不足"), "E03 rejected recipe leaves all slots unchanged (" + overlay.status_label.text + ")")
	await menu_click("生鱼换小麦种子")
	check(bag.inventory == initial and overlay.status_label.text.contains("材料不足"), "E04 rejected exchange has no effect")
	await menu_click("木材换矿石")
	await menu_click("木材换矿石")
	check(bag.inventory.wood == 12 and bag.inventory.ore == 4, "E05 two trades pay exactly their own price")
	await menu_click("铁短剑")
	check(bag.inventory.wood == 10 and bag.inventory.ore == 1 and bag.inventory.short_sword == 1 and bag.quickbar[0] == "short_sword", "E06 craft upgrade consumes recipe and equips new weapon")
	key(KEY_ESCAPE)
	await place_actor(defense.core.position + Vector2(0, 15))
	bag.add_item("fish", 1)
	bag.set_stamina(45)
	bag.apply_damage(20)
	key(KEY_E)
	check(bag.inventory.fish == 0 and bag.inventory.cooked_fish == 0 and bag.stamina == 85 and bag.health == 95 and defense.journal.counts.get("eat/cooked_fish", 0) == 1, "E07 campfire cooks and consumes one fish and restores vitals")
	key(KEY_E)
	check(bag.stamina == 85 and bag.health == 95, "E08 repeated E with no food does not heal again")
