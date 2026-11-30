extends "res://tests/playtest_driver.gd"

var player: CharacterBody2D
var bag: Node
var hud: CanvasLayer
var rendered := false
var samples: Array[Image] = []
var seen: Array[Image] = []

func _initialize() -> void:
	if "--fallback-art" in OS.get_cmdline_user_args():
		ProjectSettings.set_setting("art/use_external_assets", false)
	call_deferred("_run")

func _run() -> void:
	change_scene_to_file("res://scenes/main/MainLobby.tscn")
	await scene_changed
	await frames(3)
	click(button(current_scene, "开始新游戏").get_global_rect().get_center())
	await scene_changed
	await frames(15)
	player = current_scene._local_player()
	bag = root.get_node("SurvivalSystem")
	hud = current_scene.get_node("FrontierDefense").hud
	rendered = DisplayServer.get_name() != "headless"
	# A stationary, unobstructed patch. Compare the character, excluding the HUD.
	player.position = Vector2(1090, 812)
	player.get_node("Camera2D").reset_smoothing()
	await frames(20)
	key(KEY_6)
	var body_sprite := player.get_node_or_null("PixelArt") as AnimatedSprite2D
	if body_sprite != null:
		body_sprite.pause()
		body_sprite.frame = 0
	var empty := await hero_crop()
	for slot in 5:
		key(KEY_1 + slot)
		await sample_slot(slot, empty)
	key(KEY_1)
	bag.add_item("short_sword", 1)
	await sample_slot(0, empty)
	if rendered and samples.size() == 6:
		save_comparison()
	var held := player.get_node_or_null("HeldItem") as Sprite2D
	check(held != null and held.is_visible_in_tree(), "T02 crafted sword is held immediately when its slot upgrades")
	if held != null:
		await check_actions(held)
		if rendered:
			await check_walking(held)
	await check_backpack()
	if rendered:
		await wait_for_sounds(hud.channels)
	print("Equipment playtest failures: ", failures)
	quit(1 if failures else 0)

func click_pack_item(caption: String) -> bool:
	var pack: InventoryPanel = hud.inventory_panel
	await frames(2)
	var item := button(pack, caption + "\n")
	if item == null or not item.is_visible_in_tree() or item.disabled:
		check(false, "backpack offers a clickable " + caption)
		return false
	var viewport_rect := pack.scroll.get_global_rect()
	for step in 24:
		var cell_rect := item.get_global_rect()
		if cell_rect.position.y >= viewport_rect.position.y and cell_rect.end.y <= viewport_rect.end.y:
			break
		var event := InputEventMouseButton.new()
		event.position = viewport_rect.get_center()
		event.button_index = MOUSE_BUTTON_WHEEL_DOWN if cell_rect.end.y > viewport_rect.end.y else MOUSE_BUTTON_WHEEL_UP
		event.pressed = true
		root.push_input(event, true)
		event.pressed = false
		root.push_input(event, true)
		await frames(1)
	if not viewport_rect.has_point(item.get_global_rect().get_center()):
		check(false, "I09 mouse wheel reaches " + caption)
		return false
	click(item.get_global_rect().get_center())
	await frames(2)
	return true

func check_backpack() -> void:
	click(hud.action_buttons[1].get_global_rect().get_center())
	await frames(3)
	check(hud.inventory_panel.is_visible_in_tree(), "I01 backpack opens by mouse")
	var names := ["石斧", "石镐", "木棒", "铁短剑", "木棒"]
	var ids := ["stone_axe", "stone_pickaxe", "wood_club", "short_sword", "wood_club"]
	for index in names.size():
		if await click_pack_item(names[index]):
			check(player.held_item_id == ids[index] and bag.selected_item() == ids[index],
					"I02 backpack click equips " + names[index])
			if index == 0:
				await capture("15-backpack")
				var tree := current_scene.get_node("Entities/tree_0")
				player.position = tree.position + Vector2(-28, 0)
				await frames(3)
				var hits: int = tree.hits_done
				key(KEY_SPACE)
				check(tree.hits_done == hits + 1, "I05 Space uses the axe after clicking it in the backpack")
	bag.add_item("wood", 1)
	check(bag.selected_item() == "wood_club", "I03 an inventory update preserves the explicitly selected club after a sword upgrade")
	for food in [["herb", "草药", 15, 0], ["heal_potion", "止血药水", 50, 0],
			["cooked_fish", "烤鱼", 15, 40], ["cooked_meat", "烤肉", 25, 50], ["bread", "麦面包", 20, 80]]:
		bag.add_item(food[0], 1)
		bag.apply_damage(bag.health - 10)
		bag.set_stamina(10)
		var stock := int(bag.inventory[food[0]])
		if await click_pack_item(food[1]):
			check(bag.inventory[food[0]] == stock - 1 and bag.health == 10 + food[2]
					and bag.stamina == 10 + food[3] and player.held_item_id == "wood_club",
					"I04 use one " + str(food[1]) + " in the backpack and keep the weapon equipped")
			var cell := button(hud.inventory_panel, str(food[1]) + "\n")
			check(cell.text.ends_with("×%d" % (stock - 1)), "I04 backpack shows the remaining stack")
			check(hud.health.value == bag.health and hud.energy.value == bag.stamina,
					"I04 vitals match the recovery message when the item is used")
			if stock == 1:
				click(cell.get_global_rect().get_center())
				check(cell.disabled and bag.health == 10 + food[2] and bag.stamina == 10 + food[3],
						"I04 clicking the exhausted stack again has no effect")
			if food[0] == "bread":
				check(hud.inventory_panel.scroll.scroll_vertical > 0 and hud.notice.text.contains("生命 +20，体力 +80"),
						"I09 wheel reaches bottom rows and the HUD shows actual recovery")
				await capture("16-backpack-food")
	bag.add_item("herb", 1)
	bag.heal(bag.max_health)
	bag.apply_damage(3)
	if await click_pack_item("草药"):
		check(bag.health == bag.max_health and hud.notice.text.contains("生命 +3"),
				"I10 recovery caps at maximum health and reports the actual gain")
	bag.add_item("fish", 1)
	await frames(2)
	var raw := button(hud.inventory_panel, "生鱼")
	check(raw != null and raw.disabled and raw.visible, "I06 raw fish is shown as an ingredient")
	key(KEY_3)
	var pick := button(hud.inventory_panel, "石镐")
	check(pick != null and pick.button_pressed, "I07 backpack follows keyboard equipment selection")
	click(hud.action_buttons[1].get_global_rect().get_center())
	check(not hud.inventory_panel.visible, "I08 backpack closes by mouse")

func hero_crop() -> Image:
	if not rendered:
		return null
	await RenderingServer.frame_post_draw
	var pos := Vector2i(player.get_global_transform_with_canvas().origin)
	return root.get_texture().get_image().get_region(Rect2i(pos - Vector2i(74, 78), Vector2i(148, 94)))

func pixel_difference(a: Image, b: Image) -> int:
	var changed := 0
	for y in a.get_height():
		for x in a.get_width():
			if a.get_pixel(x, y) != b.get_pixel(x, y):
				changed += 1
	return changed

func sample_slot(slot: int, empty: Image) -> void:
	await frames(12)
	var id: String = bag.selected_item()
	if not rendered:
		var held := player.get_node_or_null("HeldItem") as Sprite2D
		check(held != null and held.visible and held.texture != null, "T01 equipment appears on selection: " + id)
		return
	var body := await hero_crop()
	var distinct := pixel_difference(body, empty)
	for prior in seen:
		distinct = mini(distinct, pixel_difference(body, prior))
	check(distinct > 85, "T01 distinct visible held silhouette for %s (%d screen pixels)" % [id, distinct])
	var icon: Array[Node] = hud.slots.get_child(slot).find_children("*", "TextureRect", true, false)
	check(hud.selected_slot == slot and icon.size() == 1 and icon[0].texture == ArtLibrary.icon_texture(id), "T08 active quickbar icon matches " + id)
	seen.append(body)
	var tile := Image.create_empty(156, 144, false, body.get_format())
	tile.fill(Color("20282b"))
	tile.blit_rect(body, Rect2i(Vector2i.ZERO, body.get_size()), Vector2i(4, 4))
	var cell: Rect2i = Rect2i(hud.slots.get_child(slot).get_global_rect())
	tile.blit_rect(root.get_texture().get_image(), cell, Vector2i((156 - cell.size.x) / 2, 100))
	samples.append(tile)

func save_comparison() -> void:
	var directory := OS.get_environment("FRONTIER_SCREENSHOTS")
	if directory.is_empty():
		return
	var sheet := Image.create_empty(468, 288, false, samples[0].get_format())
	for i in samples.size():
		sheet.blit_rect(samples[i], Rect2i(0, 0, 156, 144), Vector2i(i % 3 * 156, i / 3 * 144))
	check(sheet.save_png(directory.path_join("11-equipped-items.png")) == OK, "saved side-by-side equipment frames")

func check_walking(held: Sprite2D) -> void:
	player.position = Vector2(1090, 812)
	player.get_node("Camera2D").reset_smoothing()
	for pair in [["move_left", KEY_2], ["move_up", KEY_5], ["move_right", KEY_3], ["move_down", KEY_4]]:
		Input.action_press(pair[0])
		await physics_frame
		await physics_frame
		key(pair[1])
		await physics_frame
		paused = true
		var equipped := await hero_crop()
		held.hide()
		var hidden := await hero_crop()
		held.show()
		check(player.velocity.length() > 0.0 and held.texture == ArtLibrary.icon_texture(bag.selected_item()) and pixel_difference(equipped, hidden) > 85,
				"T10 equipped item is visible when switching mid-stride, " + pair[0])
		paused = false
		Input.action_release(pair[0])
		await physics_frame

func check_actions(held: Sprite2D) -> void:
	key(KEY_SPACE)
	check(not held.visible, "T03 accepted melee shows one striking weapon")
	await frames(18)
	check(held.visible, "T03 held weapon returns after the sweep")
	key(KEY_2)
	await hold(KEY_A, 5)
	var left := held.position.x
	await hold(KEY_D, 5)
	check(left < 0.0 and held.position.x > 0.0 and held.visible, "T04 held tool follows the player's facing hand")
	var tree := current_scene.get_node("Entities/tree_0")
	player.position = tree.position + Vector2(-28, 0)
	await frames(3)
	var idle := held.transform
	key(KEY_SPACE)
	await frames(4)
	check(tree.hits_done == 1 and held.visible and not held.transform.is_equal_approx(idle), "T05 equipped axe moves on a real gathering hit")
	key(KEY_3)
	await frames(1)
	check(held.visible and held.texture == ArtLibrary.icon_texture("stone_pickaxe"), "T06 switching mid-chop shows the pickaxe")
	var rock := current_scene.get_node("Entities/stone_0")
	player.position = rock.position + Vector2(-25, 0)
	await frames(3)
	idle = held.transform
	key(KEY_E)
	await frames(4)
	check(rock.hits_done == 1 and not held.transform.is_equal_approx(idle), "T09 the pickaxe moves on a successful mining hit")
	player.position = Vector2(760, 900)
	player.facing_direction = Vector2.LEFT
	key(KEY_4)
	await frames(3)
	idle = held.transform
	key(KEY_E)
	var plot := current_scene.get_node("Entities/FarmPlot_0")
	await frames(3)
	check(plot.farm_system.get_plot(0).state == "tilled" and not held.transform.is_equal_approx(idle), "T09 the hoe moves on free-ground tilling")
	player.position = Vector2(688, 1127)
	key(KEY_5)
	await frames(3)
	idle = held.transform
	key(KEY_E)
	await frames(4)
	check(current_scene.get_node("FrontierInteractions").fishing_system.state == FishingSystem.State.WAITING and not held.transform.is_equal_approx(idle), "T09 the fishing rod moves on casting")
	key(KEY_6)
	await frames(1)
	check(not held.visible, "T07 selecting an empty stack leaves the hand empty")
	bag.add_item("heal_potion", 1)
	await frames(1)
	check(held.visible, "T07 replenishing the selected slot equips its item")
	bag.remove_item("heal_potion", 1)
	await frames(1)
	check(not held.visible, "T07 consuming the last item clears the hand")
