extends CharacterBody2D

const ART_LIBRARY: GDScript = preload("res://art/ArtLibrary.gd")

## Shared player controller for the camp and standalone world demo.
## World objects may join the "interactable" group and implement
## get_interaction_prompt(player) plus interact(player). Damageable enemies may
## join "damageable" and implement take_damage(amount, source).

signal interaction_prompt_changed(prompt: String)
signal interaction_performed(target: Node, result: Variant)
signal health_changed(current: float, maximum: float)
signal stamina_changed(current: float, maximum: float)
signal attack_performed(origin: Vector2, direction: Vector2, damage: float)
signal died

@export var move_speed: float = 120.0
@export var max_health: float = 100.0
@export var max_stamina: float = 100.0
@export var stamina_regen_rate: float = 12.0
@export var interaction_radius: float = 58.0
@export var attack_damage: float = 10.0
@export var attack_range: float = 52.0
@export var attack_arc_degrees: float = 110.0
@export var attack_cooldown: float = 0.6
@export var attack_stamina_cost: float = 6.0

var peer_id: int = 1
var player_name: String = "玩家"
var race: String = "人类"
var is_local_player: bool = true
var health: float = 100.0
var stamina: float = 100.0
var facing_direction: Vector2 = Vector2.DOWN
var selected_tool_index: int = 0
var hotbar: Array[String] = ["wood_club", "stone_axe", "stone_pickaxe", "hoe", "fishing_rod"]
var current_interaction_prompt: String = ""

var _last_sent_position: Vector2 = Vector2.INF
var _interaction_refresh_elapsed: float = 0.0
var _attack_cooldown_remaining: float = 0.0
var _frontier_survival: Node
var _weapon_attack: Callable
var _initialized_stats: bool = false
var _art_sprite: AnimatedSprite2D
var _art_attack_left: float = 0.0
var _melee_direction := Vector2.ZERO
const TOOL_USE_SECONDS := 0.25
@onready var held_item: Sprite2D = $HeldItem
var held_item_id := ""

func _ready() -> void:
	_initialize_stats()
	_build_avatar()
	_build_art_sprite()
	move_child(held_item, -1)
	_refresh_equipment()
	_ensure_camera()
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_signal("position_received"):
		nm.connect("position_received", Callable(self, "_on_position_received"))

func setup(id: int, display_name: String, player_race: String, local: bool) -> void:
	peer_id = id
	player_name = display_name
	race = player_race
	is_local_player = local
	if is_inside_tree():
		_build_avatar()
		_build_art_sprite()
		_ensure_camera()

func _initialize_stats() -> void:
	if _initialized_stats:
		return
	health = max_health
	stamina = max_stamina
	_initialized_stats = true

func _physics_process(delta: float) -> void:
	_art_attack_left = maxf(0.0, _art_attack_left - delta)
	if _art_attack_left == 0.0 and _melee_direction != Vector2.ZERO:
		_melee_direction = Vector2.ZERO
		queue_redraw()
	if _attack_cooldown_remaining > 0.0:
		_attack_cooldown_remaining = maxf(0.0, _attack_cooldown_remaining - delta)
	if is_local_player:
		_process_local_movement()
		stamina = minf(max_stamina, stamina + stamina_regen_rate * delta)
		stamina_changed.emit(stamina, max_stamina)
	else:
		velocity = Vector2.ZERO
	_update_art_animation()
	_update_held_pose()
	_update_interaction_prompt(delta)

func _process_local_movement() -> void:
	var input_axis := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if input_axis.length_squared() > 0.0:
		facing_direction = input_axis.normalized()
	velocity = input_axis * move_speed
	move_and_slide()
	if position.distance_squared_to(_last_sent_position) > 4.0:
		_last_sent_position = position
		var nm := get_node_or_null("/root/NetworkManager")
		if nm != null and nm.has_method("send_position"):
			nm.call("send_position", position)

func bind_frontier_controls(survival: Node, attack: Callable) -> void:
	_frontier_survival = survival
	_weapon_attack = attack
	survival.quickbar_changed.connect(_refresh_equipment.unbind(2))
	survival.inventory_changed.connect(_refresh_equipment.unbind(1))
	_refresh_equipment()

func _unhandled_input(event: InputEvent) -> void:
	if not is_local_player:
		return
	if event.is_action_pressed("interact"):
		if try_interact():
			get_viewport().set_input_as_handled()
		return
	if InputMap.has_action("attack") and event.is_action_pressed("attack"):
		perform_attack()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event := event as InputEventKey
		if key_event.keycode == KEY_SPACE:
			perform_attack()
			get_viewport().set_input_as_handled()
			return
		var index := _hotbar_index_for_key(key_event.keycode)
		if index >= 0:
			select_tool(index)
			get_viewport().set_input_as_handled()

func _hotbar_index_for_key(keycode: Key) -> int:
	if keycode >= KEY_1 and keycode <= KEY_8:
		return keycode - KEY_1
	return -1

func select_tool(index: int) -> void:
	if is_instance_valid(_frontier_survival):
		_frontier_survival.call("select_quickbar", index)
		return
	if index < 0 or index >= hotbar.size():
		return
	selected_tool_index = index
	_refresh_equipment()

func selected_tool() -> String:
	if is_instance_valid(_frontier_survival):
		return _frontier_survival.call("selected_item")
	if selected_tool_index < 0 or selected_tool_index >= hotbar.size():
		return ""
	return hotbar[selected_tool_index]

func _refresh_equipment() -> void:
	var item := selected_tool()
	if is_instance_valid(_frontier_survival) and _frontier_survival.inventory.get(item, 0) <= 0:
		item = ""
	if not ART_LIBRARY.EQUIPMENT.has(item):
		item = ""
	display_equipment(item)
	if is_local_player and is_instance_valid(_frontier_survival):
		NetworkManager.set_held_item(item)

func display_equipment(item: String) -> void:
	if item == held_item_id:
		return
	held_item_id = item
	held_item.texture = ART_LIBRARY.icon_texture(item)
	held_item.offset = Vector2(-14, -20) if item in ["heal_potion", "cooked_fish", "bread"] else Vector2(-6, -25)
	_art_attack_left = 0.0
	_melee_direction = Vector2.ZERO
	_update_held_pose()

func _update_held_pose() -> void:
	held_item.visible = held_item.texture != null and _melee_direction == Vector2.ZERO
	if not held_item.visible:
		return
	var back := facing_direction.y < -0.5
	var side := -1.0 if facing_direction.x < -0.1 or (back and absf(facing_direction.x) < 0.1) else 1.0
	var hand := Vector2(side * 7.0, -6.0 if _art_sprite != null else 6.0)
	if _art_sprite != null and velocity.length_squared() > 4.0:
		hand.y -= _art_sprite.frame % 2
	var angle := 0.0
	if _art_attack_left > 0.0 and held_item_id in ["stone_axe", "stone_pickaxe", "hoe", "fishing_rod"]:
		var progress := clampf(1.0 - _art_attack_left / TOOL_USE_SECONDS, 0.0, 1.0)
		var target_angle := Vector2(absf(facing_direction.x), facing_direction.y).angle() + PI / 4.0
		angle = lerpf(-0.65, target_angle, sin(progress * PI))
		hand += facing_direction * sin(progress * PI) * 3.0
	held_item.show_behind_parent = back
	var grip := Transform2D(Vector2(side, 0), Vector2.DOWN, hand)
	held_item.transform = grip * Transform2D(angle, Vector2.ZERO)

func consume_stamina(amount: float) -> bool:
	if amount <= 0.0:
		return true
	if stamina < amount:
		return false
	stamina -= amount
	stamina_changed.emit(stamina, max_stamina)
	return true

func try_interact() -> bool:
	var target := _find_nearest_node("interactable", interaction_radius)
	if target == null and selected_tool() == "hoe":
		var farmer := get_tree().get_first_node_in_group("free_farmers")
		if farmer != null and farmer.has_method("interact_at"):
			var result: Variant = farmer.call("interact_at", self)
			if result is Dictionary and bool((result as Dictionary).get("ok", false)):
				_art_attack_left = TOOL_USE_SECONDS
				_melee_direction = Vector2.ZERO
				_update_held_pose()
			interaction_performed.emit(farmer, result)
			return true
	return _use_target(target)

func _use_target(target: Node) -> bool:
	if target == null:
		return false
	var result: Variant = true
	if target.has_method("interact_with"):
		result = target.call("interact_with", self)
	elif target.has_method("interact"):
		result = _call_interact(target)
	else:
		return false
	if result is Dictionary and result.get("ok", false):
		var used_tool: bool = target is ResourceNode and not target.required_tool_id.is_empty()
		var tilled: bool = held_item_id == "hoe" and result.get("action") == "tilled"
		if used_tool or tilled:
			var toward := global_position.direction_to((target as Node2D).global_position)
			if toward != Vector2.ZERO:
				facing_direction = toward
			_melee_direction = Vector2.ZERO
			_art_attack_left = TOOL_USE_SECONDS
			_update_held_pose()
	interaction_performed.emit(target, result)
	return true

func _call_interact(target: Node) -> Variant:
	for method_info: Dictionary in target.get_method_list():
		if String(method_info.get("name", "")) != "interact":
			continue
		var args: Array = method_info.get("args", [])
		if args.is_empty():
			return target.call("interact")
		return target.call("interact", self)
	return target.call("interact", self)

func show_fishing_pose(water: Vector2, line_out: bool, flick: bool) -> void:
	if held_item_id != "fishing_rod":
		return
	held_item.texture = ART_LIBRARY.cast_rod_texture() if line_out else ART_LIBRARY.icon_texture(held_item_id)
	if flick:
		facing_direction = global_position.direction_to(water)
		_art_attack_left = TOOL_USE_SECONDS
		_update_held_pose()

func fishing_rod_tip() -> Vector2:
	return held_item.to_global(held_item.offset + Vector2(29, 4))

func show_melee_pose(direction: Vector2, duration: float) -> void:
	_melee_direction = direction.normalized()
	_art_attack_left = duration
	_update_held_pose()
	_update_art_animation()
	queue_redraw()

func weapon_pivot() -> Vector2:
	return to_global(Vector2(0, -8) if is_instance_valid(_art_sprite) else Vector2(0, 5))

func perform_attack() -> bool:
	if selected_tool() == "fishing_rod":
		return _use_target(_find_nearest_node("fishing_spots", interaction_radius))
	if selected_tool() in ["stone_axe", "stone_pickaxe"]:
		var resource := _find_nearest_node("interactable", interaction_radius) as ResourceNode
		if resource != null:
			return try_interact()
	if is_local_player and _weapon_attack.is_valid():
		# Frontier combat draws the equipped weapon on an accepted strike.
		return bool(_weapon_attack.call(facing_direction))
	if not is_local_player or _attack_cooldown_remaining > 0.0:
		return false
	if not consume_stamina(attack_stamina_cost):
		return false
	_art_attack_left = 0.24
	_attack_cooldown_remaining = attack_cooldown
	var direction := facing_direction.normalized()
	var hit_count := 0
	for candidate: Node in get_tree().get_nodes_in_group("damageable"):
		if not is_instance_valid(candidate) or candidate == self or not candidate is Node2D:
			continue
		var offset: Vector2 = (candidate as Node2D).global_position - global_position
		if offset.length() > attack_range or offset.length_squared() <= 0.01:
			continue
		if absf(rad_to_deg(direction.angle_to(offset.normalized()))) > attack_arc_degrees * 0.5:
			continue
		if candidate.has_method("take_damage"):
			candidate.call("take_damage", attack_damage, self)
		elif candidate.has_method("damage"):
			candidate.call("damage", attack_damage)
		else:
			continue
		if candidate.has_method("apply_knockback"):
			candidate.call("apply_knockback", offset.normalized() * 120.0)
		hit_count += 1
	attack_performed.emit(global_position, direction, attack_damage)
	return hit_count > 0

func take_damage(amount: float, knockback: Vector2 = Vector2.ZERO) -> void:
	if amount <= 0.0:
		return
	health = maxf(0.0, health - amount)
	if knockback.length_squared() > 0.0:
		velocity += knockback
	health_changed.emit(health, max_health)
	if health <= 0.0:
		died.emit()

func heal(amount: float) -> void:
	if amount <= 0.0:
		return
	health = minf(max_health, health + amount)
	health_changed.emit(health, max_health)

func restore_stamina(amount: float) -> void:
	if amount <= 0.0:
		return
	stamina = minf(max_stamina, stamina + amount)
	stamina_changed.emit(stamina, max_stamina)

func _update_interaction_prompt(delta: float) -> void:
	_interaction_refresh_elapsed += delta
	if _interaction_refresh_elapsed < 0.1:
		return
	_interaction_refresh_elapsed = 0.0
	var target := _find_nearest_node("interactable", interaction_radius)
	var prompt := ""
	if target == null and selected_tool() == "hoe":
		var farmer := get_tree().get_first_node_in_group("free_farmers")
		if farmer != null and farmer.has_method("get_free_farm_prompt"):
			prompt = str(farmer.call("get_free_farm_prompt", self))
	if target != null:
		if target.has_method("get_interaction_prompt"):
			prompt = str(target.call("get_interaction_prompt", self))
		else:
			var prompt_value: Variant = target.get("interaction_prompt")
			prompt = str(prompt_value) if prompt_value != null else "按 E 交互"
	if prompt == current_interaction_prompt:
		return
	current_interaction_prompt = prompt
	interaction_prompt_changed.emit(prompt)

func _find_nearest_node(group_name: String, radius: float) -> Node:
	var nearest: Node = null
	var nearest_distance := radius
	for candidate: Node in get_tree().get_nodes_in_group(group_name):
		if not is_instance_valid(candidate) or not candidate is Node2D:
			continue
		var distance := global_position.distance_to((candidate as Node2D).global_position)
		if distance <= nearest_distance:
			nearest_distance = distance
			nearest = candidate
	return nearest

func _on_position_received(id: int, remote_position: Vector2) -> void:
	if id == peer_id and not is_local_player:
		if not global_position.is_equal_approx(remote_position):
			facing_direction = global_position.direction_to(remote_position)
		global_position = remote_position

func _build_avatar() -> void:
	var body := get_node_or_null("Body") as ColorRect
	if body == null:
		body = ColorRect.new()
		body.name = "Body"
		body.position = Vector2(-12, -12)
		body.size = Vector2(24, 24)
		body.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(body)
	body.color = Color.TRANSPARENT
	body.visible = false
	var label := get_node_or_null("Name") as Label
	if label == null:
		label = Label.new()
		label.name = "Name"
		label.position = Vector2(-38, 14)
		label.size = Vector2(76, 20)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)
	label.text = player_name
	label.add_theme_font_size_override("font_size", 11)
	queue_redraw()
	var collision := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collision == null:
		collision = CollisionShape2D.new()
		collision.name = "CollisionShape2D"
		var shape := RectangleShape2D.new()
		shape.size = Vector2(20, 20)
		collision.shape = shape
		add_child(collision)

func _build_art_sprite() -> void:
	if not ART_LIBRARY.external_art_enabled() or is_instance_valid(_art_sprite):
		return
	var sheet: Texture2D = ART_LIBRARY.entity_sheet("warrior")
	if sheet == null:
		return
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	_add_sheet_animation(frames, sheet, "idle", 0, 4.0)
	_add_sheet_animation(frames, sheet, "walk_down", 1, 8.0)
	_add_sheet_animation(frames, sheet, "walk_side", 3, 8.0)
	_add_sheet_animation(frames, sheet, "walk_up", 4, 8.0)
	_add_sheet_animation(frames, sheet, "attack", 5, 10.0, false)
	_art_sprite = AnimatedSprite2D.new()
	_art_sprite.name = "PixelArt"
	_art_sprite.sprite_frames = frames
	_art_sprite.animation = "idle"
	_art_sprite.autoplay = "idle"
	# The 16 px sheet is displayed at native world scale; Camera2D supplies the 2x view scale.
	_art_sprite.scale = Vector2(1.65, 1.65)
	_art_sprite.position = Vector2(0, -11)
	_art_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_art_sprite.z_index = 0
	add_child(_art_sprite)

func _add_sheet_animation(frames: SpriteFrames, sheet: Texture2D, animation_name: String, row: int, fps: float, looped := true) -> void:
	frames.add_animation(animation_name)
	frames.set_animation_speed(animation_name, fps)
	frames.set_animation_loop(animation_name, looped)
	for column in 4:
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet
		atlas.region = Rect2(column * 16, row * 16, 16, 16)
		frames.add_frame(animation_name, atlas)

func _update_art_animation() -> void:
	if not is_instance_valid(_art_sprite):
		return
	var direction := facing_direction if _melee_direction == Vector2.ZERO else _melee_direction
	_art_sprite.flip_h = direction.x < 0.0
	var pose := "walk_side"
	if absf(direction.y) > absf(direction.x):
		pose = "walk_up" if direction.y < 0 else "walk_down"
	if velocity.length_squared() > 4.0 or _art_attack_left > 0.0:
		_art_sprite.play(pose)
	elif pose == "walk_down":
		if _art_sprite.animation != "idle":
			_art_sprite.play("idle")
	elif _art_sprite.animation != pose or _art_sprite.is_playing():
		_art_sprite.play(pose)
		_art_sprite.pause()
		_art_sprite.frame = 0

func _ensure_camera() -> void:
	var camera := get_node_or_null("Camera2D") as Camera2D
	if camera == null:
		camera = Camera2D.new()
		camera.name = "Camera2D"
		camera.position_smoothing_enabled = true
		camera.position_smoothing_speed = 8.0
		add_child(camera)
	# Art is authored at 16 px and the world uses a 32 px logical grid.
	camera.zoom = Vector2(2.0, 2.0)
	camera.enabled = is_local_player

func _race_color(player_race: String) -> Color:
	match player_race:
		"Dwarf", "矮人":
			return Color("c88754")
		"Elf", "精灵":
			return Color("70d69a")
		_:
			return Color("63a9e8")

func _draw() -> void:
	if ART_LIBRARY.external_art_enabled():
		_draw_shadow_ellipse(Vector2.ZERO, Vector2(8, 3), Color(0.03, 0.06, 0.08, 0.42))
		return
	var body_color := _race_color(race)
	_draw_shadow_ellipse(Vector2(0, 13), Vector2(13, 5), Color(0.03, 0.06, 0.08, 0.42))
	draw_rect(Rect2(-10, 0, 20, 17), Color("263744"), true)
	draw_rect(Rect2(-8, 2, 16, 14), body_color, true)
	draw_rect(Rect2(-7, -11, 14, 13), Color("e2b485"), true)
	draw_rect(Rect2(-8, -14, 16, 5), Color("4c3543"), true)
	draw_rect(Rect2(-11, -10, 22, 4), Color("6a4a43"), true)
	draw_rect(Rect2(-5, -5, 2, 3), Color("19232b"), true)
	draw_rect(Rect2(3, -5, 2, 3), Color("19232b"), true)
	draw_line(Vector2(-5, 7), Vector2(-11, 14), body_color.lightened(0.22), 3.0)
	draw_line(Vector2(5, 7), Vector2(11, 14), body_color.lightened(0.22), 3.0)


func _draw_shadow_ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for index in 24:
		var angle := TAU * float(index) / 24.0
		points.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	draw_colored_polygon(points, color)
