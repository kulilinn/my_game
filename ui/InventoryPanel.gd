extends PanelContainer
class_name InventoryPanel

## Lightweight inventory view. It can be instanced by any HUD and bound to
## SurvivalSystem without requiring a scene file.

@export var columns: int = 4
var system: Node
var grid: GridContainer
var title_label: Label

func _ready() -> void:
	custom_minimum_size = Vector2(360, 220)
	var root := VBoxContainer.new()
	add_child(root)
	title_label = Label.new()
	title_label.text = "背包"
	title_label.add_theme_font_size_override("font_size", 18)
	root.add_child(title_label)
	grid = GridContainer.new()
	grid.columns = columns
	root.add_child(grid)
	_bind_system()

func bind_survival(value: Node) -> void:
	system = value
	_bind_system()
	_refresh()

func _bind_system() -> void:
	if system == null:
		system = get_node_or_null("/root/SurvivalSystem")
	if system == null or not is_inside_tree():
		return
	if system.has_signal("inventory_changed") and not system.inventory_changed.is_connected(_on_inventory_changed):
		system.inventory_changed.connect(_on_inventory_changed)
	_refresh()

func _on_inventory_changed(_items: Dictionary) -> void:
	_refresh()

func _refresh() -> void:
	if grid == null or system == null:
		return
	for child: Node in grid.get_children():
		child.queue_free()
	var bag: Dictionary = system.get("inventory")
	var catalog: Dictionary = system.get("item_catalog")
	for item_id: String in bag.keys():
		var amount := int(bag[item_id])
		if amount <= 0:
			continue
		var data: ItemData = catalog.get(item_id) as ItemData
		var label := Label.new()
		label.text = "%s\n×%d" % [item_id if data == null else data.display_name, amount]
		label.custom_minimum_size = Vector2(80, 42)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		grid.add_child(label)
