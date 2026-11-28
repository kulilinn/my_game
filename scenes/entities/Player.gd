extends CharacterBody2D

## Code-generated player avatar shared by all stages.

@export var move_speed: float = 150.0
var peer_id: int = 1
var player_name: String = "玩家"
var race: String = "人类"
var is_local_player: bool = false
var _last_sent_position: Vector2 = Vector2.INF

func _ready() -> void:
	_build_avatar()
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

func _physics_process(_delta: float) -> void:
	if not is_local_player:
		return
	var input_axis := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity = input_axis * move_speed
	move_and_slide()
	if position.distance_squared_to(_last_sent_position) > 4.0:
		_last_sent_position = position
		var nm := get_node_or_null("/root/NetworkManager")
		if nm != null:
			nm.call("send_position", position)

func _on_position_received(id: int, remote_position: Vector2) -> void:
	if id == peer_id and not is_local_player:
		position = remote_position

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

func _race_color(player_race: String) -> Color:
	match player_race:
		"Dwarf", "矮人":
			return Color("#c88754")
		"Elf", "精灵":
			return Color("#70d69a")
		_:
			return Color("#63a9e8")
