extends CanvasLayer

## Lightweight in-game entry point for P3. It appears only in Camp and exposes
## crafting, Grin trades, and click-to-place grid building without coupling the
## existing Camp scene script to the production implementation.
const BUILDING_SCENE: PackedScene = preload("res://scenes/entities/Building.tscn")

var panel: Panel
var status_label: Label
var content: VBoxContainer
var preview_rect: ColorRect
var building_root: Node2D
var building_parent: Node
var building_visuals: Dictionary = {}
var active_building: String = ""
var _camp_visible: bool = false
var _last_scene_path: String = ""

func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_PAUSABLE
	if not ProductionSystem.buildings_changed.is_connected(_on_buildings_changed):
		ProductionSystem.buildings_changed.connect(_on_buildings_changed)
	set_process(true)

func _process(_delta: float) -> void:
	var current := get_tree().current_scene
	var scene_path := "" if current == null else current.scene_file_path
	if scene_path != _last_scene_path:
		_last_scene_path = scene_path
		if scene_path.ends_with("Camp.tscn") or scene_path.ends_with("World.tscn"):
			_show_camp_panel()
			_attach_building_visuals()
		else:
			_hide_camp_panel()
	if _camp_visible and not active_building.is_empty():
		_update_preview()

func _show_camp_panel() -> void:
	if _camp_visible:
		return
	_camp_visible = true
	panel = Panel.new()
	panel.name = "P3ProductionPanel"
	panel.visible = not _last_scene_path.ends_with("World.tscn")
	panel.position = Vector2(760, 20)
	panel.size = Vector2(370, 600)
	add_child(panel)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 5)
	margin.add_child(root)
	var title := Label.new()
	title.text = "制作 / 交易 / 建造"
	title.add_theme_font_size_override("font_size", 22)
	root.add_child(title)
	var help := Label.new()
	help.text = "选择建造物后移动鼠标，左键确认，Esc 取消。"
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(help)
	status_label = Label.new()
	status_label.text = "靠近格林可使用他的兑换清单。"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.custom_minimum_size = Vector2(0, 42)
	root.add_child(status_label)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 5)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	_add_section_label("工作台配方")
	for recipe: Dictionary in ProductionSystem.list_recipes():
		var recipe_button := Button.new()
		var recipe_id := String(recipe.get("id", ""))
		recipe_button.text = "%s  %s" % [String(recipe.get("name", recipe_id)), _cost_text(recipe.get("cost", {}) as Dictionary)]
		recipe_button.tooltip_text = "制作 %s" % recipe_id
		recipe_button.pressed.connect(_craft.bind(recipe_id))
		content.add_child(recipe_button)
	_add_section_label("格林兑换")
	for trade: Dictionary in ProductionSystem.list_trades():
		var trade_button := Button.new()
		var trade_id := String(trade.get("id", ""))
		trade_button.text = "%s  %s" % [String(trade.get("name", trade_id)), _trade_output_text(trade)]
		trade_button.pressed.connect(_trade.bind(trade_id))
		content.add_child(trade_button)
	_add_section_label("网格建造")
	for building_id in ["workbench", "storage", "farm_plot", "wood_wall", "wood_gate", "watchtower"]:
		var definition: Dictionary = ProductionSystem.get_building_definition(building_id)
		var build_button := Button.new()
		build_button.text = "%s  %s" % [String(definition.get("name", building_id)), _cost_text(definition.get("cost", {}) as Dictionary)]
		build_button.pressed.connect(_select_building.bind(building_id))
		content.add_child(build_button)
	preview_rect = ColorRect.new()
	preview_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_rect.visible = false
	add_child(preview_rect)

func _hide_camp_panel() -> void:
	_camp_visible = false
	active_building = ""
	if is_instance_valid(panel):
		panel.queue_free()
	if is_instance_valid(preview_rect):
		preview_rect.queue_free()
	if is_instance_valid(building_root):
		building_root.queue_free()
	panel = null
	status_label = null
	preview_rect = null
	building_root = null
	building_parent = null

func _add_section_label(text: String) -> void:
	var separator := HSeparator.new()
	content.add_child(separator)
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Color("ffe0a3"))
	content.add_child(label)

func _cost_text(cost: Dictionary) -> String:
	if cost.is_empty():
		return "免费"
	var pieces: Array[String] = []
	for key in cost.keys():
		pieces.append("%s×%d" % [String(key), int(cost[key])])
	return "(" + ", ".join(pieces) + ")"

func _trade_output_text(trade: Dictionary) -> String:
	return "→ " + _cost_text(trade.get("output", {}) as Dictionary)

func _craft(recipe_id: String) -> void:
	var result: Dictionary = ProductionSystem.craft(recipe_id)
	_show_result(result)

func _trade(trade_id: String) -> void:
	var result: Dictionary = ProductionSystem.trade(trade_id)
	_show_result(result)

func _select_building(building_id: String) -> void:
	active_building = building_id
	var result: Dictionary = ProductionSystem.begin_build(building_id, _mouse_world_position(), _local_player_position())
	_show_result(result)
	if is_instance_valid(preview_rect):
		preview_rect.visible = true

func _attach_building_visuals() -> void:
	var current := get_tree().current_scene
	if current == null:
		return
	if current.scene_file_path.ends_with("World.tscn"):
		# FrontierInteractions owns world-space building nodes so they can be E-key targets.
		return
	var entity_root := current.get_node_or_null("Entities") as Node
	if entity_root == null:
		entity_root = current
	if is_instance_valid(building_root) and is_instance_valid(building_parent) and building_parent == entity_root:
		_sync_building_visuals()
		return
	if is_instance_valid(building_root):
		building_root.queue_free()
	building_visuals.clear()
	building_root = Node2D.new()
	building_root.name = "P3Buildings"
	building_parent = entity_root
	entity_root.add_child(building_root)
	_sync_building_visuals()

func _on_buildings_changed(_buildings: Array[Dictionary]) -> void:
	if _camp_visible:
		_attach_building_visuals()

func _sync_building_visuals() -> void:
	if not is_instance_valid(building_root):
		return
	var states: Array[Dictionary] = ProductionSystem.get_placed_buildings()
	var seen: Dictionary = {}
	for state: Dictionary in states:
		var id := int(state.get("id", -1))
		seen[id] = true
		var visual := building_visuals.get(id) as Node
		if visual == null or not is_instance_valid(visual):
			visual = BUILDING_SCENE.instantiate()
			building_root.add_child(visual)
			building_visuals[id] = visual
		if visual.has_method("refresh"):
			visual.call("refresh", state)
	for id in building_visuals.keys():
		if not seen.has(id):
			var old_visual := building_visuals[id] as Node
			if is_instance_valid(old_visual):
				old_visual.queue_free()
			building_visuals.erase(id)

func _show_result(result: Dictionary) -> void:
	if status_label != null:
		status_label.text = String(result.get("message", ""))

func _update_preview() -> void:
	if not is_instance_valid(preview_rect):
		return
	var mouse_position := _mouse_world_position()
	var result: Dictionary = ProductionSystem.update_build_preview(mouse_position, _local_player_position())
	var position: Vector2 = result.get("position", mouse_position)
	var definition: Dictionary = ProductionSystem.get_building_definition(active_building)
	var cells: Vector2i = definition.get("size", Vector2i.ONE)
	preview_rect.position = _world_to_screen(position)
	preview_rect.size = Vector2(cells.x * ProductionSystem.GRID_SIZE, cells.y * ProductionSystem.GRID_SIZE)
	preview_rect.color = Color(0.3, 0.95, 0.45, 0.33) if bool(result.get("ok", false)) else Color(0.95, 0.3, 0.3, 0.33)
	if status_label != null and not bool(result.get("ok", false)):
		status_label.text = String(result.get("message", "无法建造"))

func _repair_or_toggle_at_mouse() -> void:
	var mouse_position := _mouse_world_position()
	var nearest_id := -1
	var nearest_distance := 60.0
	for building: Dictionary in ProductionSystem.get_placed_buildings():
		var definition: Dictionary = ProductionSystem.get_building_definition(String(building.get("building_id", "")))
		var cells: Vector2i = definition.get("size", Vector2i.ONE)
		var rect := Rect2(building.get("position", Vector2.ZERO), Vector2(cells.x * ProductionSystem.GRID_SIZE, cells.y * ProductionSystem.GRID_SIZE))
		var distance := rect.get_center().distance_to(mouse_position)
		if rect.has_point(mouse_position):
			distance = 0.0
		if distance < nearest_distance:
			nearest_distance = distance
			nearest_id = int(building.get("id", -1))
	if nearest_id < 0:
		_show_result({"message": "请把鼠标移到建筑附近后按 E 修理/开关"})
		return
	var selected: Dictionary = ProductionSystem.get_building(nearest_id)
	var result: Dictionary
	if String(selected.get("building_id", "")) == "wood_gate":
		result = ProductionSystem.toggle_gate(nearest_id)
	else:
		result = ProductionSystem.repair_building(nearest_id)
	_show_result(result)

func _mouse_world_position() -> Vector2:
	var canvas_transform := get_viewport().get_canvas_transform()
	return canvas_transform.affine_inverse() * get_viewport().get_mouse_position()

func _local_player_position() -> Vector2:
	var current := get_tree().current_scene
	if current != null and current.has_method("_local_player"):
		var actor := current.call("_local_player") as Node2D
		if actor != null:
			return actor.global_position
	return Vector2.INF

func _world_to_screen(world_position: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform() * world_position

func _unhandled_input(event: InputEvent) -> void:
	if not _camp_visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_B:
		panel.visible = not panel.visible
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and active_building.is_empty() and panel.visible:
		panel.hide()
		get_viewport().set_input_as_handled()
		return
	if panel.visible and event.is_action_pressed("interact"):
		_repair_or_toggle_at_mouse()
		get_viewport().set_input_as_handled()
		return
	if active_building.is_empty():
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		active_building = ""
		ProductionSystem.cancel_build()
		if is_instance_valid(preview_rect):
			preview_rect.visible = false
		_show_result({"message": "已取消建造"})
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if panel.visible and panel.get_global_rect().has_point(event.position):
			return
		var result: Dictionary = ProductionSystem.confirm_build(_local_player_position())
		_show_result(result)
		if bool(result.get("ok", false)):
			active_building = ""
			if is_instance_valid(preview_rect):
				preview_rect.visible = false
		get_viewport().set_input_as_handled()
