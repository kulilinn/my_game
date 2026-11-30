extends PanelContainer
class_name InventoryPanel

@export var columns: int = 4
var system: Node
var grid: GridContainer
var scroll: ScrollContainer
var equipped_label: Label
var cells: Dictionary[String, Button] = {}

func _ready() -> void:
	var root := VBoxContainer.new()
	add_child(root)
	var header := HBoxContainer.new()
	root.add_child(header)
	var title := Label.new()
	title.text = "背包"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 18)
	header.add_child(title)
	equipped_label = Label.new()
	equipped_label.add_theme_font_size_override("font_size", 13)
	equipped_label.add_theme_color_override("font_color", Color("#eec77b"))
	header.add_child(equipped_label)
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	grid = GridContainer.new()
	grid.columns = columns
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	var hint := Label.new()
	hint.text = "单击装备换装，单击食物或药材使用"
	hint.add_theme_font_size_override("font_size", 13)
	root.add_child(hint)
	visibility_changed.connect(_refresh)
	bind_survival(system if system != null else get_node("/root/SurvivalSystem"))

func bind_survival(value: Node) -> void:
	if system != null and system.inventory_changed.is_connected(_on_inventory_changed):
		system.inventory_changed.disconnect(_on_inventory_changed)
		system.quickbar_changed.disconnect(_on_quickbar_changed)
	if value != system:
		for cell: Button in cells.values():
			grid.remove_child(cell)
			cell.queue_free()
		cells.clear()
	system = value
	if system == null or grid == null:
		return
	system.inventory_changed.connect(_on_inventory_changed)
	system.quickbar_changed.connect(_on_quickbar_changed)
	# Put tools and weapons in the first rows so they can be switched immediately.
	for item: ItemData in system.item_catalog.values():
		if item.is_equipment() and not cells.has(item.item_id):
			_add_cell(item.item_id)
	_refresh()

func _on_inventory_changed(_items: Dictionary) -> void:
	_refresh()

func _on_quickbar_changed(_slots: Array[String], _index: int) -> void:
	_refresh_selection()

func _refresh() -> void:
	if grid == null or system == null:
		return
	var bag: Dictionary = system.inventory
	for item_id: String in bag:
		if int(bag[item_id]) > 0 and not cells.has(item_id):
			_add_cell(item_id)
	for item_id: String in cells:
		var cell := cells[item_id]
		var count := int(bag.get(item_id, 0))
		# Keep an exhausted stack in place until closing to prevent a second
		# click from using the next item when the grid rearranges.
		cell.visible = count > 0 or (is_visible_in_tree() and cell.visible)
		cell.text = "%s\n×%d" % [system.item_name(item_id), count]
		var item := system.item_catalog.get(item_id) as ItemData
		cell.disabled = count <= 0 or item == null or not (item.is_equipment() or item.is_consumable)
	_refresh_selection()

func _refresh_selection() -> void:
	var selected: String = system.selected_item()
	var held := int(system.inventory.get(selected, 0)) > 0
	equipped_label.text = "手持 · %s" % system.item_name(selected) if held else "空手"
	for item_id: String in cells:
		var cell := cells[item_id]
		if cell.toggle_mode:
			cell.set_pressed_no_signal(held and selected == item_id)

func _add_cell(item_id: String) -> void:
	var cell := Button.new()
	cell.hide()
	cell.custom_minimum_size = Vector2(72, 68)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.focus_mode = Control.FOCUS_NONE
	cell.icon = ArtLibrary.icon_texture(item_id)
	cell.expand_icon = true
	cell.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	cell.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cell.add_theme_constant_override("icon_max_width", 24)
	cell.add_theme_font_size_override("font_size", 13)
	var item := system.item_catalog.get(item_id) as ItemData
	if item != null and item.is_equipment():
		cell.toggle_mode = true
		cell.tooltip_text = "装备%s" % item.display_name
		cell.pressed.connect(_equip.bind(item_id))
	elif item != null and item.is_consumable:
		cell.tooltip_text = "使用%s · 生命 +%d，体力 +%d" % [item.display_name, item.health_restore, item.stamina_restore]
		cell.pressed.connect(system.consume_food.bind(item_id))
	elif item != null and item.category == "food":
		cell.tooltip_text = "烹饪材料 · 在营火烤制"
	cells[item_id] = cell
	grid.add_child(cell)

func _equip(item_id: String) -> void:
	system.equip_from_inventory(item_id)
