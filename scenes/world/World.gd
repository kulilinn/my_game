extends Node2D

const ART_LIBRARY: GDScript = preload("res://art/ArtLibrary.gd")

## P1 单机世界基础场景。
## 地图坐标统一使用 32px 网格，关键位置从 World.tscn 的 Marker2D 读取。

signal phase_changed(phase: String, day: int)
signal night_started(day: int)
signal beacon_ignited(day: int)

const PLAYER_SCENE: PackedScene = preload("res://scenes/entities/Player.tscn")
const MAP_SIZE := Vector2i(64, 48)
const TILE_SIZE := 32
const MAP_PIXELS := Vector2(2048, 1536)
const DAY_TOTAL_SECONDS := 600.0
const MORNING_SECONDS := 20.0
const DAY_SECONDS := 340.0
const DUSK_SECONDS := 60.0
const NIGHT_SECONDS := 180.0

@export var time_scale: float = 1.0

var day: int = 1
var elapsed_in_day: float = 0.0
var phase: String = "morning"
var player_nodes: Dictionary = {}
var players_root: Node2D
var hud_layer: CanvasLayer
var phase_label: Label
var hint_label: Label
var location_label: Label
var beacon_active: bool = false
var _last_hint: String = ""
const GROUND := preload("res://art/frontier/frontier_ground.png")
const SMITHY := preload("res://art/frontier/smithy.png")
const LODGE := preload("res://art/frontier/lodge.png")
const SMITHY_BASE := Rect2(739, 696, 50, 20)
const LODGE_BASE := Rect2(1008, 680, 54, 20)
const RIVER := Rect2(64, 1152, 1888, 128)

func _ready() -> void:
	players_root = get_node_or_null("Entities") as Node2D
	if players_root == null:
		players_root = Node2D.new()
		players_root.name = "Entities"
		players_root.y_sort_enabled = true
		add_child(players_root)
	_build_map_art()
	ProductionSystem.site_blocker = _blocked_build_site
	_build_world_colliders()
	_build_hud()
	_connect_network()
	_refresh_players()
	_apply_phase_visuals(phase)
	_sync_game_state_clock()
	queue_redraw()

func _connect_network() -> void:
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_signal("player_list_changed"):
		nm.player_list_changed.connect(_refresh_players)

func _process(delta: float) -> void:
	_update_clock(delta)
	_refresh_players()
	_update_hud()

func _update_clock(delta: float) -> void:
	if time_scale <= 0.0 or $FrontierDefense.director.active:
		return
	elapsed_in_day += delta * time_scale
	if elapsed_in_day >= DAY_TOTAL_SECONDS:
		elapsed_in_day = fmod(elapsed_in_day, DAY_TOTAL_SECONDS)
		day += 1
		beacon_active = false
		_sync_game_state_clock()
	var next_phase := _phase_at(elapsed_in_day)
	if next_phase != phase:
		_set_phase(next_phase)

func _phase_at(seconds: float) -> String:
	if seconds < MORNING_SECONDS:
		return "morning"
	if seconds < MORNING_SECONDS + DAY_SECONDS:
		return "day"
	if seconds < MORNING_SECONDS + DAY_SECONDS + DUSK_SECONDS:
		return "dusk"
	return "night"

func _set_phase(next_phase: String) -> void:
	phase = next_phase
	_apply_phase_visuals(phase)
	_sync_game_state_clock()
	phase_changed.emit(phase, day)
	if phase == "night":
		night_started.emit(day)

func _apply_phase_visuals(current_phase: String) -> void:
	var modulate := get_node_or_null("DayNightModulate") as CanvasModulate
	if modulate == null:
		return
	match current_phase:
		"morning":
			modulate.color = Color("ffe7c8")
		"day":
			modulate.color = Color("ffffff")
		"dusk":
			modulate.color = Color("ffc48f")
		"night":
			modulate.color = Color("7c83c2")

func ignite_beacon() -> bool:
	if phase == "night" or not $FrontierDefense.can_ignite():
		return false
	if not _is_local_player_near_marker("CoreMarker", 96.0):
		return false
	beacon_active = true
	elapsed_in_day = MORNING_SECONDS + DAY_SECONDS + DUSK_SECONDS
	_set_phase("night")
	beacon_ignited.emit(day)
	return true

## 兼容 RaidDirector/P5 的主动入夜入口。
func trigger_night() -> bool:
	return ignite_beacon()

func _sync_game_state_clock() -> void:
	var state := get_node_or_null("/root/GameState")
	if state != null and state.has_method("set_world_clock"):
		state.call("set_world_clock", day, elapsed_in_day, phase)

func _refresh_players() -> void:
	var nm := get_node_or_null("/root/NetworkManager")
	var source: Dictionary = {}
	if nm != null:
		var raw_players = nm.get("players")
		if raw_players is Dictionary:
			source = raw_players.duplicate(true)
	if source.is_empty():
		source[1] = nm.get_local_player() if nm != null else {"name": "冒险者", "race": "人类"}
	var seen: Dictionary = {}
	for raw_id in source.keys():
		var peer_id := int(raw_id)
		seen[peer_id] = true
		if not player_nodes.has(peer_id):
			var player := PLAYER_SCENE.instantiate()
			player.name = "Player_%d" % peer_id
			players_root.add_child(player)
			player_nodes[peer_id] = player
			var info: Dictionary = source[raw_id]
			if player.has_method("setup"):
				var local_id := 1 if nm == null else int(nm.call("get_local_peer_id"))
				player.call("setup", peer_id, str(info.get("name", "冒险者")), str(info.get("race", "人类")), peer_id == local_id)
			if player is Node2D:
				var last_position: Vector2 = info.get("position", Vector2.ZERO)
				(player as Node2D).position = _spawn_position(peer_id) if last_position == Vector2.ZERO else last_position
				if _is_local_id(peer_id, nm):
					_attach_camera(player as Node2D)
		if not _is_local_id(peer_id, nm):
			player_nodes[peer_id].display_equipment(source[raw_id].get("held_item", "wood_club"))
	for old_id in player_nodes.keys():
		if not seen.has(old_id):
			(player_nodes[old_id] as Node).queue_free()
			player_nodes.erase(old_id)

func _is_local_id(peer_id: int, nm: Node) -> bool:
	var local_id := 1 if nm == null else int(nm.call("get_local_peer_id"))
	return peer_id == local_id

func _spawn_position(peer_id: int) -> Vector2:
	var marker := get_node_or_null("Markers/CoreMarker") as Marker2D
	var origin := Vector2(864, 768) if marker == null else marker.position
	var nm := get_node_or_null("/root/NetworkManager")
	var roster: Array = [] if nm == null else nm.players.keys()
	var slot := maxi(0, roster.find(peer_id))
	return origin + Vector2(slot * 25, 38)

func _attach_camera(player: Node2D) -> void:
	var camera := player.get_node_or_null("Camera2D") as Camera2D
	if camera == null:
		camera = Camera2D.new()
		camera.name = "Camera2D"
		player.add_child(camera)
	camera.enabled = true
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 6.0
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(MAP_PIXELS.x)
	camera.limit_bottom = int(MAP_PIXELS.y)
	camera.reset_smoothing()
	camera.force_update_scroll()

func _local_player() -> Node2D:
	var nm := get_node_or_null("/root/NetworkManager")
	var local_id := 1 if nm == null else int(nm.call("get_local_peer_id"))
	return player_nodes.get(local_id) as Node2D

func _is_local_player_near_marker(marker_name: String, radius: float) -> bool:
	var player := _local_player()
	var marker := get_node_or_null("Markers/%s" % marker_name) as Marker2D
	return player != null and marker != null and player.global_position.distance_to(marker.global_position) <= radius

func _build_world_colliders() -> void:
	if get_node_or_null("MapColliders") != null:
		return
	var root := Node2D.new()
	root.name = "MapColliders"
	add_child(root)
	_add_collision_rect(root, "NorthBoundary", Rect2(0, -32, MAP_PIXELS.x, 64))
	_add_collision_rect(root, "SouthBoundary", Rect2(0, MAP_PIXELS.y - 32, MAP_PIXELS.x, 64))
	_add_collision_rect(root, "WestBoundary", Rect2(-32, 0, 64, MAP_PIXELS.y))
	_add_collision_rect(root, "EastBoundary", Rect2(MAP_PIXELS.x - 32, 0, 64, MAP_PIXELS.y))
	_add_collision_rect(root, "Smithy", SMITHY_BASE)
	_add_collision_rect(root, "Lodge", LODGE_BASE)
	# 河流 Y=36..39，X=2..61，仅 X=44..46 留木桥通路。
	_add_collision_rect(root, "RiverWest", Rect2(64, 1152, 1344, 128))
	_add_collision_rect(root, "RiverEast", Rect2(1504, 1152, 448, 128))

func _add_collision_rect(parent: Node, body_name: String, rect: Rect2) -> void:
	var body := StaticBody2D.new()
	body.name = body_name
	var shape_node := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	shape_node.shape = shape
	shape_node.position = rect.position + rect.size * 0.5
	body.add_child(shape_node)
	parent.add_child(body)

func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.name = "HUDLayer"
	add_child(hud_layer)
	phase_label = Label.new()
	phase_label.position = Vector2(24, 18)
	phase_label.add_theme_font_size_override("font_size", 22)
	hud_layer.add_child(phase_label)
	location_label = Label.new()
	location_label.position = Vector2(24, 50)
	location_label.add_theme_color_override("font_color", Color("d8e4ff"))
	hud_layer.add_child(location_label)
	hint_label = Label.new()
	hint_label.position = Vector2(24, 592)
	hint_label.add_theme_color_override("font_color", Color("ffe5af"))
	hud_layer.add_child(hint_label)

func _update_hud() -> void:
	if phase_label == null:
		return
	var remaining := _phase_remaining()
	phase_label.text = "第 %d 天 · %s · %s" % [day, _phase_name(phase), _format_time(remaining)]
	location_label.text = "边境前哨  ·  64×48  ·  核心 %s" % ("可点燃烽火" if phase != "night" else "夜袭进行中")
	var near_core := _is_local_player_near_marker("CoreMarker", 96.0)
	var hint: String
	if phase == "night":
		hint = "夜袭进行中，守住营地核心"
	elif near_core:
		hint = "按 E 点燃烽火，提前进入夜袭"
	else:
		hint = "前往营地核心，靠近后可按 E 点燃烽火"
	if hint != _last_hint:
		hint_label.text = hint
		_last_hint = hint

func _phase_remaining() -> float:
	var end := DAY_TOTAL_SECONDS
	match phase:
		"morning":
			end = MORNING_SECONDS
		"day":
			end = MORNING_SECONDS + DAY_SECONDS
		"dusk":
			end = MORNING_SECONDS + DAY_SECONDS + DUSK_SECONDS
	return maxf(0.0, end - elapsed_in_day)

func _phase_name(current_phase: String) -> String:
	match current_phase:
		"morning": return "清晨"
		"day": return "白天"
		"dusk": return "黄昏预警"
		"night": return "夜袭"
	return current_phase

func _format_time(seconds: float) -> String:
	return "%02d:%02d" % [int(seconds) / 60, int(seconds) % 60]

func _draw() -> void:
	if ART_LIBRARY.external_art_enabled():
		draw_texture_rect(GROUND, Rect2(Vector2.ZERO, MAP_PIXELS), false)
		return
	# The map is drawn from small pixel-art primitives so a fresh checkout is
	# playable and readable without downloading an art pack.
	draw_rect(Rect2(Vector2.ZERO, MAP_PIXELS), Color("111d26"), true)
	draw_rect(Rect2(64, 64, 1120, 448), Color("294b3a"), true)
	draw_rect(Rect2(64, 512, 480, 576), Color("244436"), true)
	draw_rect(Rect2(576, 512, 640, 576), Color("3b5542"), true)
	draw_rect(Rect2(1216, 64, 736, 1024), Color("514747"), true)
	draw_rect(Rect2(64, 1152, 1888, 128), Color("2c6682"), true)
	draw_rect(Rect2(64, 1280, 1888, 192), Color("665f43"), true)
	_draw_ground_grid()
	_draw_water()
	_draw_paths()
	_draw_ruins()
	_draw_camp()
	_draw_map_labels()

func _draw_ground_grid() -> void:
	var grid_color := Color(1.0, 1.0, 1.0, 0.035)
	for x in range(64, int(MAP_PIXELS.x), TILE_SIZE):
		draw_line(Vector2(x, 64), Vector2(x, 1088), grid_color, 1.0)
	for y in range(64, 1088, TILE_SIZE):
		draw_line(Vector2(64, y), Vector2(1952, y), grid_color, 1.0)

func _draw_water() -> void:
	for y in range(1170, 1260, 24):
		for x in range(92, 1930, 96):
			var offset := 16.0 if (int(y / 24.0) % 2 == 0) else 0.0
			draw_line(Vector2(x + offset, y), Vector2(x + offset + 34, y), Color("6fa5b0"), 2.0)
			draw_line(Vector2(x + offset + 46, y + 8), Vector2(x + offset + 68, y + 8), Color("417f98"), 2.0)
	# The bridge uses a warm plank pattern that is easy to spot while exploring.
	for x in range(1408, 1504, 16):
		draw_rect(Rect2(x, 1152, 12, 128), Color("9a704b"), true)
		draw_line(Vector2(x, 1152), Vector2(x, 1280), Color("c0915d"), 1.0)

func _draw_paths() -> void:
	draw_rect(Rect2(1120, 704, 320, 64), Color("80654d"), true)
	draw_rect(Rect2(1344, 704, 64, 480), Color("80654d"), true)
	draw_rect(Rect2(704, 896, 64, 256), Color("80654d"), true)
	for x in range(1120, 1440, 32):
		draw_line(Vector2(x, 735), Vector2(x + 18, 735), Color("a68764"), 2.0)
	for y in range(768, 1152, 32):
		draw_line(Vector2(1376, y), Vector2(1376, y + 18), Color("a68764"), 2.0)

func _draw_ruins() -> void:
	var walls := [Rect2(1264, 304, 192, 18), Rect2(1536, 512, 224, 18), Rect2(1728, 192, 18, 176), Rect2(1392, 912, 256, 18)]
	for wall in walls:
		draw_rect(wall, Color("302f35"), true)
		draw_rect(wall.grow(-3), Color("77706a"), false, 2.0)
	for column in [Vector2(1278, 286), Vector2(1450, 286), Vector2(1550, 494), Vector2(1730, 174), Vector2(1408, 894)]:
		draw_rect(Rect2(column, Vector2(20, 34)), Color("8b8273"), true)
		draw_rect(Rect2(column + Vector2(4, 4), Vector2(12, 26)), Color("b09a77"), false, 2.0)

func _draw_camp() -> void:
	# A warm central clearing, storage pads, and a small fence give the camp a
	# visual home before the player places their own structures.
	draw_rect(Rect2(608, 560, 576, 400), Color("486248"), true)
	draw_rect(Rect2(800, 704, 320, 192), Color("58724e"), true)
	draw_circle(Vector2(864, 768), 78.0, Color(0.93, 0.68, 0.34, 0.10))
	for x in range(624, 1168, 32):
		draw_line(Vector2(x, 576), Vector2(x, 608), Color("bd945c"), 4.0)
		draw_line(Vector2(x, 912), Vector2(x, 944), Color("bd945c"), 4.0)
	for y in range(576, 960, 32):
		draw_line(Vector2(624, y), Vector2(656, y), Color("bd945c"), 4.0)
		draw_line(Vector2(1136, y), Vector2(1168, y), Color("bd945c"), 4.0)
	draw_rect(Rect2(688, 624, 112, 64), Color("70553d"), true)
	draw_rect(Rect2(704, 640, 80, 32), Color("a27d50"), false, 3.0)
	draw_rect(Rect2(960, 624, 144, 64), Color("70553d"), true)
	draw_rect(Rect2(976, 640, 112, 32), Color("a27d50"), false, 3.0)

func _draw_map_labels() -> void:
	var shadow := Color(0.04, 0.08, 0.09, 0.65)
	for entry in [[Vector2(608, 570), "营地 CAMP", 24], [Vector2(96, 110), "北林 FOREST", 20], [Vector2(1280, 110), "废墟与矿点 RUINS", 20], [Vector2(96, 1370), "南部边境古道", 20]]:
		var position: Vector2 = entry[0]
		var label: String = entry[1]
		var size: int = entry[2]
		draw_string(ThemeDB.fallback_font, position + Vector2(2, 2), label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, shadow)
		draw_string(ThemeDB.fallback_font, position, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color("f7e2b3"))

func _build_map_art() -> void:
	if ART_LIBRARY.external_art_enabled():
		_place_house(SMITHY, SMITHY_BASE)
		_place_house(LODGE, LODGE_BASE)

func _place_house(texture: Texture2D, base: Rect2) -> void:
	var house := Sprite2D.new()
	house.texture = texture
	house.centered = false
	house.position = Vector2(base.get_center().x, base.end.y)
	house.offset = Vector2(-texture.get_width() / 2.0, -texture.get_height())
	players_root.add_child(house)

func _blocked_build_site(rect: Rect2) -> String:
	if not Rect2(Vector2(32, 32), MAP_PIXELS - Vector2(64, 64)).encloses(rect):
		return "不能建在地图边缘"
	if rect.intersects(RIVER):
		return "河道和桥面需要留作通路"
	if rect.intersects(SMITHY_BASE) or rect.intersects(LODGE_BASE):
		return "这里已有房屋"
	for target in get_tree().get_nodes_in_group("interactable"):
		if target is Node2D and not target.has_method("get_building_rect") and rect.grow(8).has_point(target.global_position):
			return "这里已有资源或营地设施"
	return ""
