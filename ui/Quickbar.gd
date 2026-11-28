extends HBoxContainer
class_name Quickbar

## Eight-slot shortcut bar that stays independent from gameplay input mapping.

var system: Node
var slot_labels: Array[Label] = []

func _ready() -> void:
	custom_minimum_size = Vector2(520, 58)
	for index in range(8):
		var label := Label.new()
		label.custom_minimum_size = Vector2(62, 50)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 12)
		add_child(label)
		slot_labels.append(label)
	_bind_system()

func bind_survival(value: Node) -> void:
	system = value
	_bind_system()

func _bind_system() -> void:
	if system == null:
		system = get_node_or_null("/root/SurvivalSystem")
	if system == null or not is_inside_tree():
		return
	if system.has_signal("quickbar_changed") and not system.quickbar_changed.is_connected(_on_quickbar_changed):
		system.quickbar_changed.connect(_on_quickbar_changed)
	_refresh(system.get("quickbar"), int(system.get("selected_quickbar_index")))

func _unhandled_input(event: InputEvent) -> void:
	if system == null or not event is InputEventKey:
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode >= KEY_1 and key_event.keycode <= KEY_8:
		system.call("select_quickbar", key_event.keycode - KEY_1)
	elif key_event.keycode == KEY_Q:
		system.call("cycle_quickbar", -1)
	elif key_event.keycode == KEY_E:
		system.call("cycle_quickbar", 1)

func _on_quickbar_changed(slots: Array[String], selected_index: int) -> void:
	_refresh(slots, selected_index)

func _refresh(slots: Array, selected_index: int) -> void:
	for index in slot_labels.size():
		var item_id := ""
		if index < slots.size():
			item_id = String(slots[index])
		slot_labels[index].text = "%d\n%s" % [index + 1, item_id if item_id != "" else "—"]
		var color := Color("f6d365") if index == selected_index else Color("d8e2ef")
		slot_labels[index].add_theme_color_override("font_color", color)
