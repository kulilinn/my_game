extends Node2D

const PLAYER_SCENE: PackedScene = preload("res://scenes/entities/Player.tscn")
const FARM_ORIGIN := Vector2(300, 180)
const FARM_STEP := Vector2(115, 115)
const ENTRANCE_RECT := Rect2(900, 75, 220, 130)

var players_root: Node2D
var farm_root: Node2D
var hud_label: Label
var hint_label: Label
var field_labels: Array[Label] = []
var player_nodes: Dictionary = {}
var refresh_timer: float = 0.0
var scene_sent: bool = false

func _ready() -> void:
	players_root = Node2D.new()
	players_root.name = "Players"
	add_child(players_root)
	farm_root = Node2D.new()
	farm_root.name = "FarmPlots"
	add_child(farm_root)
	_build_hud()
	_build_farm()
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_signal("player_list_changed"):
		nm.connect("player_list_changed", Callable(self, "_refresh_players"))
	var gs := get_node_or_null("/root/GameState")
	if gs != null and gs.has_signal("farm_changed"):
		gs.connect("farm_changed", Callable(self, "_on_farm_changed"))
	_refresh_players()
	queue_redraw()

func _build_hud() -> void:
	var title := Label.new()
	title.text = "营地·备战"
	title.position = Vector2(28, 22)
	title.add_theme_font_size_override("font_size", 28)
	add_child(title)
	hud_label = Label.new()
	hud_label.position = Vector2(28, 60)
	hud_label.size = Vector2(560, 90)
	add_child(hud_label)
	hint_label = Label.new()
	hint_label.position = Vector2(28, 610)
	hint_label.text = "走到农田按 E 种植或收获。站在入口按 E 准备。"
	hint_label.add_theme_color_override("font_color", Color("c5d7ff"))
	add_child(hint_label)

func _build_farm() -> void:
	for index in range(9):
		var tile := ColorRect.new()
		tile.color = Color("6a4936")
		tile.position = FARM_ORIGIN + Vector2(index % 3, index / 3) * FARM_STEP
		tile.size = Vector2(98, 98)
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		farm_root.add_child(tile)
		var text := Label.new()
		text.text = "空地"
		text.position = tile.position + Vector2(4, 36)
		text.size = Vector2(90, 32)
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		farm_root.add_child(text)
		field_labels.append(text)

func _process(delta: float) -> void:
	refresh_timer += delta
	if refresh_timer >= 0.25:
		refresh_timer = 0.0
		_refresh_players()
		_update_fields()
		_update_hud()
	var nm := get_node_or_null("/root/NetworkManager")
	if not scene_sent and nm != null and bool(nm.get("is_host")) and bool(nm.call("all_players_ready")):
		scene_sent = true
		nm.call("change_scene_for_all", "res://scenes/dungeon/Dungeon.tscn")

func _refresh_players() -> void:
	var nm := get_node_or_null("/root/NetworkManager")
	if nm == null:
		return
	var source: Dictionary = nm.get("players")
	var seen: Dictionary = {}
	for raw_id in source.keys():
		var peer_id := int(raw_id)
		seen[peer_id] = true
		if not player_nodes.has(peer_id):
			var player: Node = PLAYER_SCENE.instantiate()
			player.name = "Player_%d" % peer_id
			players_root.add_child(player)
			player_nodes[peer_id] = player
			var info: Dictionary = source[raw_id]
			if player.has_method("setup"):
				player.call("setup", peer_id, str(info.get("name", "玩家")), str(info.get("race", "人类")), peer_id == int(nm.call("get_local_peer_id")))
			if player is Node2D:
				(player as Node2D).position = Vector2(155 + (peer_id % 4) * 58, 365)
	for old_id in player_nodes.keys():
		if not seen.has(old_id):
			(player_nodes[old_id] as Node).queue_free()
			player_nodes.erase(old_id)

func _local_player() -> Node2D:
	var nm := get_node_or_null("/root/NetworkManager")
	var local_id: int = 1 if nm == null else int(nm.call("get_local_peer_id"))
	if player_nodes.has(local_id) and player_nodes[local_id] is Node2D:
		return player_nodes[local_id] as Node2D
	return null

func _nearest_field() -> int:
	var player := _local_player()
	if player == null:
		return -1
	var nearest := -1
	var best_distance := 74.0
	for index in range(9):
		var center: Vector2 = FARM_ORIGIN + Vector2(index % 3, index / 3) * FARM_STEP + Vector2(49, 49)
		var distance := player.position.distance_to(center)
		if distance < best_distance:
			best_distance = distance
			nearest = index
	return nearest

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact"):
		return
	var field_id := _nearest_field()
	if field_id >= 0:
		var gs := get_node_or_null("/root/GameState")
		var nm := get_node_or_null("/root/NetworkManager")
		if gs != null and nm != null:
			if bool(nm.get("is_host")) or multiplayer.multiplayer_peer == null:
				gs.call("interact_farm", field_id, nm.call("get_local_peer_id"))
			else:
				nm.call("request_farm_interaction", field_id, int(nm.call("get_local_peer_id")))
		return
	var player := _local_player()
	if player != null and ENTRANCE_RECT.grow(45.0).has_point(player.position):
		var nm := get_node_or_null("/root/NetworkManager")
		if nm != null:
			nm.call("set_player_ready", true)

func _on_farm_changed(_state: Array[Dictionary]) -> void:
	_update_fields()

func _update_fields() -> void:
	var gs := get_node_or_null("/root/GameState")
	if gs == null:
		return
	var plots: Array = gs.get("farm_plots")
	var now := float(Time.get_ticks_msec()) / 1000.0
	for index in range(mini(plots.size(), field_labels.size())):
		var plot: Dictionary = plots[index]
		var status := str(plot.get("status", "empty"))
		if status == "growing":
			var left := maxf(0.0, float(plot.get("ready_at", 0.0)) - now)
			field_labels[index].text = "生长中\n%.1f 秒" % left
		elif status == "ready":
			field_labels[index].text = "可收获"
		else:
			field_labels[index].text = "空地"

func _update_hud() -> void:
	var gs := get_node_or_null("/root/GameState")
	var inventory_text := "共享背包"
	if gs != null:
		var bag: Dictionary = gs.get("inventory")
		inventory_text = "共享背包：回血草 %d | 魔力菇 %d | 诱捕果 %d" % [int(bag.get("healing_herb", 0)), int(bag.get("mana_mushroom", 0)), int(bag.get("lure_fruit", 0))]
	var nm := get_node_or_null("/root/NetworkManager")
	var player_count := 0 if nm == null else (nm.get("players") as Dictionary).size()
	hud_label.text = "%s\n在线玩家：%d / 4" % [inventory_text, player_count]

func _draw() -> void:
	draw_rect(Rect2(0, 0, 1152, 648), Color("17263a"), true)
	draw_rect(Rect2(280, 155, 385, 385), Color("354d3b"), true)
	draw_rect(ENTRANCE_RECT, Color("355c56"), true)
	draw_rect(ENTRANCE_RECT, Color("63c4ad"), false, 4.0)
	draw_string(ThemeDB.fallback_font, Vector2(930, 145), "地城入口", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("e5fff6"))
	draw_string(ThemeDB.fallback_font, Vector2(335, 135), "3×3 农田", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("ffe5ae"))
