extends CharacterBody2D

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

func _ready() -> void:
	_initialize_stats()
	_build_avatar()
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
		_ensure_camera()

func _initialize_stats() -> void:
	if _initialized_stats:
		return
	health = max_health
	stamina = max_stamina
	_initialized_stats = true

func _physics_process(delta: float) -> void:
	if _attack_cooldown_remaining > 0.0:
		_attack_cooldown_remaining = maxf(0.0, _attack_cooldown_remaining - delta)
	if is_local_player:
		_process_local_movement()
		stamina = minf(max_stamina, stamina + stamina_regen_rate * delta)
		stamina_changed.emit(stamina, max_stamina)
	else:
		velocity = Vector2.ZERO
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

func selected_tool() -> String:
	if is_instance_valid(_frontier_survival):
		return _frontier_survival.call("selected_item")
	if selected_tool_index < 0 or selected_tool_index >= hotbar.size():
		return ""
	return hotbar[selected_tool_index]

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
	if target == null:
		return false
	var result: Variant = true
	if target.has_method("interact_with"):
		result = target.call("interact_with", self)
	elif target.has_method("interact"):
		result = _call_interact(target)
	else:
		return false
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

func perform_attack() -> bool:
	if is_local_player and _weapon_attack.is_valid():
		return bool(_weapon_attack.call(facing_direction))
	if not is_local_player or _attack_cooldown_remaining > 0.0:
		return false
	if not consume_stamina(attack_stamina_cost):
		return false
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
	body.color = _race_color(race)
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
	var collision := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collision == null:
		collision = CollisionShape2D.new()
		collision.name = "CollisionShape2D"
		var shape := RectangleShape2D.new()
		shape.size = Vector2(20, 20)
		collision.shape = shape
		add_child(collision)

func _ensure_camera() -> void:
	var camera := get_node_or_null("Camera2D") as Camera2D
	if camera == null:
		camera = Camera2D.new()
		camera.name = "Camera2D"
		camera.position_smoothing_enabled = true
		camera.position_smoothing_speed = 8.0
		add_child(camera)
	camera.enabled = is_local_player

func _race_color(player_race: String) -> Color:
	match player_race:
		"Dwarf", "矮人":
			return Color("c88754")
		"Elf", "精灵":
			return Color("70d69a")
		_:
			return Color("63a9e8")
