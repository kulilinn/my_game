extends "res://tests/playtest_driver.gd"

var actor: CharacterBody2D
var combat: Node2D
var bag: Node
var render_checks := false
var hand_offset := Vector2(0, -8)
var contrast_card := Polygon2D.new()

func _initialize() -> void:
	if "--fallback-art" in OS.get_cmdline_user_args():
		ProjectSettings.set_setting("art/use_external_assets", false)
		hand_offset = Vector2(0, 5)
	call_deferred("_run")

func _run() -> void:
	change_scene_to_file("res://scenes/main/MainLobby.tscn")
	await scene_changed
	await frames(3)
	click(button(current_scene, "开始新游戏").get_global_rect().get_center())
	await scene_changed
	await frames(8)
	actor = current_scene._local_player()
	combat = current_scene.get_node("FrontierDefense").combat
	bag = root.get_node("SurvivalSystem")
	actor.position = Vector2(1090, 812)
	actor.get_node("Camera2D").reset_smoothing()
	render_checks = DisplayServer.get_name() != "headless"
	contrast_card.polygon = PackedVector2Array([Vector2(-70,-70), Vector2(70,-70), Vector2(70,70), Vector2(-70,70)])
	contrast_card.color = Color.BLACK
	contrast_card.z_index = combat.z_index - 1
	contrast_card.hide()
	combat.add_sibling(contrast_card)
	for weapon in ["wood_club", "short_sword"]:
		if weapon == "short_sword":
			bag.add_item(weapon, 1)
		key(KEY_1)
		for octant in 8:
			await check_swing(weapon, octant)
	await check_enemy_bodies()
	key(KEY_5)
	key(KEY_SPACE)
	await frames(2)
	check(combat.swing_timer <= 0.0 and actor._art_attack_left <= 0.0, "M05 pressing attack with a fishing rod does not show a weapon swing")
	if render_checks:
		await wait_for_sounds(current_scene.get_node("FrontierDefense").hud.channels)
	print("Weapon reach failures: ", failures)
	quit(1 if failures else 0)

func face(direction: Vector2) -> void:
	var actions: Array[String] = []
	if absf(direction.x) > 0.1:
		actions.append("move_right" if direction.x > 0 else "move_left")
	if absf(direction.y) > 0.1:
		actions.append("move_down" if direction.y > 0 else "move_up")
	for action in actions:
		Input.action_press(action)
	await physics_frame
	await physics_frame
	for action in actions:
		Input.action_release(action)
	await physics_frame

func target(at: Vector2) -> Node2D:
	var foe: Node2D = combat.spawn_enemy("wild_boar", at, false)
	foe.set_physics_process(false)
	return foe

func check_swing(weapon: String, octant: int) -> void:
	var direction := Vector2.RIGHT.rotated(octant * TAU / 8.0)
	await face(direction)
	var pivot := actor.global_position + hand_offset
	var reach := 42.0 if weapon == "wood_club" else 55.0
	var half_angle := deg_to_rad(55.0 if weapon == "wood_club" else 69.0)
	var tip := pivot + direction * reach
	var graze := target(tip + direction * 3.0)
	var beyond := target(tip + direction * 23.0)
	var flank := target(pivot + direction.rotated(half_angle + 0.07) * (reach - 7))
	var wide := target(pivot + direction.rotated(half_angle + 0.7) * (reach - 7))
	var rear := target(pivot - direction * 27.0)
	var edge_pair: Array[Node2D] = []
	if octant == 0:
		# The boar's visible left flank is 12 units from its origin.
		edge_pair.append(target(tip + Vector2.RIGHT * 12.0))
		edge_pair.append(target(tip + Vector2.RIGHT * 12.75))
	var before: int = graze.hp
	var damage := 10 if weapon == "wood_club" else 20
	key(KEY_SPACE)
	var label := "%s %d°" % [weapon, octant * 45]
	check(graze.hp == before - damage and flank.hp == before - damage, "M01 tip and side graze visible body, " + label)
	check(beyond.hp == before and wide.hp == before and rear.hp == before, "M02 clear of tip, flank and back takes no damage, " + label)
	if not edge_pair.is_empty():
		check(edge_pair[0].hp == before - damage and edge_pair[1].hp == before, "M08 exact tip contact hits; a gap of 0.75 world pixels misses, " + label)
		for foe in edge_pair:
			foe.hide()
			foe.queue_free()
	if render_checks:
		await check_frame(pivot, direction, reach, half_angle, label, weapon if octant == 0 else "")
	if octant == 0:
		await hold(KEY_D, 5)
		key(KEY_SPACE)
		if render_checks:
			await check_frame(pivot, direction, reach, half_angle, label + " after moving during cooldown", "", false)
		check(graze.hp == before - damage, "M04 movement and cooldown do not grant a second hit, " + label)
		await create_timer(0.15).timeout
		key(KEY_SPACE)
		check(combat.cooldown > 0.0 and combat.swing_timer <= 0.0 and actor._art_attack_left <= 0.0, "M09 cooldown cannot restart the finished visual, " + label)
	for foe in [graze, beyond, flank, wide, rear]:
		foe.queue_free()
	await create_timer(0.65).timeout

# Freeze after real input. The only difference between the two images is the combat layer.
func check_frame(pivot: Vector2, direction: Vector2, reach: float, half_angle: float, label: String, screenshot: String, at_impact := true) -> void:
	paused = true
	combat.hide()
	await RenderingServer.frame_post_draw
	var baseline := root.get_texture().get_image()
	combat.show()
	await RenderingServer.frame_post_draw
	var swing := root.get_texture().get_image()
	var view := root.canvas_transform
	var inside := visible_at(pivot + direction * (reach - 1.0), view, baseline, swing)
	var outside := visible_at(pivot + direction * (reach + 3.0), view, baseline, swing)
	var flank := visible_at(pivot + direction.rotated(half_angle - 0.10) * (reach * 0.70), view, baseline, swing)
	var clear := visible_at(pivot + direction.rotated(half_angle + 0.12) * (reach * 0.70), view, baseline, swing)
	check(inside and flank and not outside and not clear, "M03 rendered sweep covers the contact sector at impact, " + label)
	if not screenshot.is_empty():
		await capture("10-reach-" + screenshot)
	if at_impact:
		# Use the same camera and effect over a flat backing to distinguish the
		# weapon from the translucent trail independently of the ground texture.
		contrast_card.global_position = pivot
		contrast_card.show()
		await RenderingServer.frame_post_draw
		var isolated := root.get_texture().get_image()
		contrast_card.hide()
		var solid_sections := 0
		for fraction in [0.55, 0.70, 0.85, 0.93]:
			var axis_point := pivot + direction * reach * float(fraction)
			var trail_pixel := Vector2i(view * (axis_point + direction.orthogonal() * 7))
			for lateral in range(-3, 4):
				var pixel := Vector2i(view * (axis_point + direction.orthogonal() * lateral))
				var delta := isolated.get_pixelv(pixel) - isolated.get_pixelv(trail_pixel)
				if maxf(absf(delta.r), maxf(absf(delta.g), absf(delta.b))) > 0.15:
					solid_sections += 1
					break
		check(solid_sections >= 3, "M06 visible weapon extends along the strike, " + label)
	paused = false

func check_enemy_bodies() -> void:
	await face(Vector2.DOWN)
	var tip := actor.global_position + hand_offset + Vector2.DOWN * 55.0
	var bodies: Array[Node2D] = []
	var expected: Array[int] = []
	var head_offsets := {"wild_boar": 6, "skeleton": 9, "orc_scout": 14, "demon_elite": 19}
	for kind: String in head_offsets:
		var foe: Node2D = combat.spawn_enemy(kind, tip + Vector2.DOWN * float(head_offsets[kind]), false)
		foe.set_physics_process(false)
		foe.face = -1
		bodies.append(foe)
		expected.append(foe.hp - 20)
	key(KEY_SPACE)
	for i in bodies.size():
		check(bodies[i].hp == expected[i], "M07 downward strike meets the visible head, " + bodies[i].kind)
		bodies[i].queue_free()
	await create_timer(0.65).timeout

func visible_at(world_point: Vector2, view: Transform2D, baseline: Image, swing: Image) -> bool:
	var screen := Vector2i(view * world_point)
	return baseline.get_pixelv(screen) != swing.get_pixelv(screen)
