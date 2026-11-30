extends "res://tests/playtest_driver.gd"

var actor: CharacterBody2D
var bag: Node
var hud: CanvasLayer
var rules: FishingSystem

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	change_scene_to_file("res://scenes/main/MainLobby.tscn")
	await scene_changed
	await frames(4)
	click(button(current_scene, "开始新游戏").get_global_rect().get_center())
	await scene_changed
	await frames(15)
	actor = current_scene._local_player()
	bag = root.get_node("SurvivalSystem")
	var defense := current_scene.get_node("FrontierDefense")
	hud = defense.hud
	rules = current_scene.get_node("FrontierInteractions").fishing_system
	await hold(KEY_S, 190)
	await hold(KEY_D, 8)
	await frames(12)
	key(KEY_1)
	key(KEY_E)
	check(rules.state == FishingSystem.State.IDLE and hud.notice.text.contains("鱼竿"), "F01 fishing requires the equipped rod at the bank")
	if rules.state != FishingSystem.State.IDLE:
		rules.cancel()
	var stock := int(bag.inventory.get("fish", 0))
	var energy := int(bag.stamina)
	key(KEY_5)
	key(KEY_E)
	await frames(24)
	check(rules.state == FishingSystem.State.WAITING, "F02 cast from the bank starts a wait")
	await check_float("F03 cast puts a visible float in the river")
	await capture("12-fishing-cast")
	key(KEY_E)
	check(rules.state == FishingSystem.State.WAITING and bag.inventory.get("fish", 0) == stock, "F04 reeling early cannot replace the current cast")
	# Play by the cue visible to a player, without reading the hidden bite time.
	for tick in 380:
		if hud.hint.text.contains("咬钩！") and hud.hint.text.contains("E"):
			break
		await physics_frame
	check(rules.state == FishingSystem.State.BITE, "F05 HUD signals when to reel without inspecting the timer")
	if rules.state == FishingSystem.State.BITE:
		await capture("13-fishing-bite")
		key(KEY_SPACE)
		key(KEY_E)
		check(bag.inventory.get("fish", 0) == stock + 1 and bag.stamina == energy - 5 and defense.journal.counts.get("catch/fish", 0) == 1, "F06 rapid reel gives one fish, one quest credit and one stamina cost")
		check(hud.notice.text.contains("生鱼") and hud.notice.text.contains("1"), "F07 successful catch names the reward")
		await frames(12)
		await capture("14-fishing-catch")
	await frames(50)
	if rules.state != FishingSystem.State.IDLE:
		rules.cancel()
	key(KEY_E)
	key(KEY_ESCAPE)
	await frames(2)
	check(rules.state == FishingSystem.State.IDLE, "F08 Escape retrieves the line")
	key(KEY_E)
	key(KEY_2)
	key(KEY_5)
	await frames(2)
	check(rules.state == FishingSystem.State.IDLE, "F09 switching away and back immediately abandons the cast")
	if rules.state != FishingSystem.State.IDLE:
		rules.cancel()
	key(KEY_E)
	await hold(KEY_W, 48)
	var before := int(bag.stamina)
	await frames(385)
	check(rules.state == FishingSystem.State.IDLE and bag.stamina == before, "F10 walking away cancels without a later missed-bite penalty")
	# Independent fixture at the opposite bank. Exercise a miss and reuse the spot.
	actor.position = Vector2(880, 1297)
	actor.get_node("Camera2D").reset_smoothing()
	await frames(12)
	check(hud.hint.text.contains("空格"), "F11 south bank advertises the alternative control")
	key(KEY_SPACE)
	check(rules.state == FishingSystem.State.WAITING, "F11 south bank supports casting with Space")
	await frames(372)
	check(bag.stamina == before - 1 and hud.notice.text.contains("错过"), "F12 waiting through the bite reports the miss and charges only once")
	key(KEY_SPACE)
	check(rules.state == FishingSystem.State.WAITING, "F13 fresh cast succeeds after a missed bite")
	key(KEY_ESCAPE)
	bag.set_stamina(4)
	key(KEY_E)
	check(rules.state == FishingSystem.State.IDLE and hud.notice.text.contains("体力"), "F14 low stamina gives actionable feedback and creates no line")
	actor.position = defense.core.position + Vector2(0, 15)
	bag.apply_damage(20)
	await frames(12)
	var hp_before := int(bag.health)
	key(KEY_E)
	check(bag.inventory.get("fish", 0) == stock and bag.stamina == 44 and bag.health == hp_before + 15 and defense.journal.counts.get("eat/cooked_fish", 0) == 1, "F15 the fish caught on the river can be cooked and eaten at camp")
	var river: Node = current_scene.get_node("FrontierInteractions").river
	var fishable := 0
	for spot: Node2D in river.spots:
		actor.position = spot.position
		await frames(3)
		key(KEY_SPACE)
		var line: Node2D = river.lines.get(river.local_id)
		if rules.state == FishingSystem.State.WAITING and line != null and line.spot_index == spot.index and current_scene.RIVER.has_point(line.water):
			fishable += 1
		key(KEY_ESCAPE)
	check(fishable == 6, "F16 all three shoals are fishable from both banks")
	key(KEY_E)
	bag.remove_item("fishing_rod")
	await frames(3)
	check(rules.state == FishingSystem.State.IDLE and river.lines.is_empty() and bag.stamina == 44, "F17 losing the equipped rod retrieves the line without charging stamina")
	if DisplayServer.get_name() != "headless":
		await wait_for_sounds(hud.channels)
	print("Fishing playtest failures: ", failures)
	quit(1 if failures else 0)

func check_float(description: String) -> void:
	var line := get_first_node_in_group("fishing_lines") as Node2D
	if line == null:
		check(false, description)
		return
	var float_pos: Vector2 = line.bobber_world_position()
	var in_water: bool = current_scene.RIVER.has_point(float_pos)
	if DisplayServer.get_name() == "headless":
		check(in_water, description)
		return
	paused = true
	await RenderingServer.frame_post_draw
	var region := Rect2i(Vector2i(root.canvas_transform * float_pos) - Vector2i(12,12), Vector2i(24,24))
	var with_float := root.get_texture().get_image().get_region(region)
	line.hide()
	await RenderingServer.frame_post_draw
	var background := root.get_texture().get_image().get_region(region)
	line.show()
	paused = false
	var changes := 0
	for y in 24:
		for x in 24:
			if with_float.get_pixel(x,y) != background.get_pixel(x,y):
				changes += 1
	check(in_water and changes > 20, description)
