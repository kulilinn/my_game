extends HBoxContainer
class_name Quickbar

## Eight-slot shortcut bar that stays independent from gameplay input mapping.

const ART_LIBRARY: GDScript = preload("res://art/ArtLibrary.gd")

var system: Node
var slot_labels: Array[Label] = []
var slot_icons: Array[TextureRect] = []

func _ready() -> void:
	custom_minimum_size = Vector2(520, 58)
	for index in range(8):
		var cell := VBoxContainer.new()
		cell.custom_minimum_size = Vector2(62, 50)
		cell.alignment = BoxContainer.ALIGNMENT_CENTER
		cell.add_theme_constant_override("separation", 0)
		add_child(cell)
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(22, 22)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(icon)
		slot_icons.append(icon)
		var label := Label.new()
		label.custom_minimum_size = Vector2(62, 26)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 12)
		cell.add_child(label)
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
		slot_icons[index].texture = ART_LIBRARY.icon_texture(item_id)
		slot_icons[index].visible = slot_icons[index].texture != null
		slot_labels[index].text = "%d\n%s" % [index + 1, item_id if item_id != "" else "—"]
		var color := Color("f6d365") if index == selected_index else Color("d8e2ef")
		slot_labels[index].add_theme_color_override("font_color", color)
