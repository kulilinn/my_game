extends Node2D

var name_edit: LineEdit
var ip_edit: LineEdit
var race_select: OptionButton
var status_label: Label
const PORT: int = 7777

func _ready() -> void:
	_build_ui()
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_signal("connection_status"):
		nm.connect("connection_status", Callable(self, "_on_network_status"))

func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = Color("10182b")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var panel := ColorRect.new()
	panel.color = Color("1d2b46")
	panel.position = Vector2(260, 70)
	panel.size = Vector2(632, 500)
	add_child(panel)
	var title := Label.new()
	title.text = "营地·地城"
	title.position = Vector2(170, 32)
	title.add_theme_font_size_override("font_size", 34)
	panel.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "房主-客户端像素联机原型"
	subtitle.position = Vector2(166, 80)
	subtitle.add_theme_color_override("font_color", Color("a9c7ff"))
	panel.add_child(subtitle)
	var name_label := Label.new()
	name_label.text = "昵称"
	name_label.position = Vector2(80, 142)
	panel.add_child(name_label)
	name_edit = LineEdit.new()
	name_edit.text = "冒险者"
	name_edit.position = Vector2(190, 132)
	name_edit.size = Vector2(350, 40)
	panel.add_child(name_edit)
	var race_label := Label.new()
	race_label.text = "种族"
	race_label.position = Vector2(80, 202)
	panel.add_child(race_label)
	race_select = OptionButton.new()
	race_select.position = Vector2(190, 192)
	race_select.size = Vector2(350, 40)
	race_select.add_item("人类")
	race_select.add_item("矮人")
	race_select.add_item("精灵")
	panel.add_child(race_select)
	var ip_label := Label.new()
	ip_label.text = "房主 IP"
	ip_label.position = Vector2(80, 262)
	panel.add_child(ip_label)
	ip_edit = LineEdit.new()
	ip_edit.text = "127.0.0.1"
	ip_edit.position = Vector2(190, 252)
	ip_edit.size = Vector2(350, 40)
	panel.add_child(ip_edit)
	var host_button := Button.new()
	host_button.text = "创建房间"
	host_button.position = Vector2(80, 330)
	host_button.size = Vector2(220, 54)
	host_button.pressed.connect(_create_host)
	panel.add_child(host_button)
	var join_button := Button.new()
	join_button.text = "加入房间"
	join_button.position = Vector2(332, 330)
	join_button.size = Vector2(220, 54)
	join_button.pressed.connect(_join_host)
	panel.add_child(join_button)
	var new_game := Button.new()
	new_game.text = "开始新游戏"
	new_game.position = Vector2(80, 392)
	new_game.size = Vector2(472, 40)
	new_game.pressed.connect(_start_frontier)
	panel.add_child(new_game)
	status_label = Label.new()
	status_label.text = "请选择种族并创建或加入房间。"
	status_label.position = Vector2(50, 430)
	status_label.size = Vector2(532, 32)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(status_label)

func _start_frontier() -> void:
	NetworkManager.disconnect_session()
	NetworkManager.configure_local_identity(name_edit.text, "人类")
	ProductionSystem.clear_buildings()
	GameState.inventory.clear()
	SurvivalSystem.reset_day()
	get_tree().change_scene_to_file("res://scenes/world/World.tscn")

func _identity() -> void:
	var nm := get_node_or_null("/root/NetworkManager")
	if nm == null:
		return
	var race := race_select.get_item_text(race_select.selected)
	nm.call("configure_local_identity", name_edit.text, race)

func _create_host() -> void:
	_identity()
	var nm := get_node_or_null("/root/NetworkManager")
	if nm == null or not bool(nm.call("create_host", PORT)):
		status_label.text = "创建房间失败"
		return
	nm.call("change_scene_for_all", "res://scenes/world/World.tscn")

func _join_host() -> void:
	_identity()
	var nm := get_node_or_null("/root/NetworkManager")
	if nm == null or not bool(nm.call("join_host", ip_edit.text, PORT)):
		status_label.text = "无法开始连接"
		return
	status_label.text = "正在连接房主……"

func _on_network_status(message: String) -> void:
	if is_instance_valid(status_label):
		status_label.text = message
