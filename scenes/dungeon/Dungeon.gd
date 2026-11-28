extends Node2D

const PLAYER_SCENE: PackedScene = preload("res://scenes/entities/Player.tscn")
const DICE_ZONE := Rect2(180, 125, 250, 170)
const BATTLE_ZONE := Rect2(505, 305, 280, 175)
const EXTRACT_ZONE := Rect2(890, 110, 245, 175)

var players_root: Node2D
var player_nodes: Dictionary = {}
var hud_label: Label
var log_label: Label
var popup_layer: CanvasLayer
var refresh_timer: float = 0.0
var event_cooldown: float = 0.0

func _ready() -> void:
	players_root = Node2D.new()
	players_root.name = "Players"
	add_child(players_root)
	popup_layer = CanvasLayer.new()
	add_child(popup_layer)
	_build_zone_nodes()
	_build_ui()
	_refresh_players()
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_signal("player_list_changed"):
		nm.connect("player_list_changed", Callable(self, "_refresh_players"))
	if nm != null and nm.has_signal("dice_result_received"):
		nm.connect("dice_result_received", Callable(self, "_on_dice_payload"))
	queue_redraw()

func _build_zone_nodes() -> void:
	var definitions: Array[String] = ["DiceEventArea", "GoblinPatrolArea", "ExtractPortalArea"]
	var rects: Array[Rect2] = [DICE_ZONE, BATTLE_ZONE, EXTRACT_ZONE]
	for index in range(definitions.size()):
		var area := Area2D.new()
		area.name = definitions[index]
		area.position = rects[index].get_center()
		var collider := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = rects[index].size
		collider.shape = shape
		area.add_child(collider)
		add_child(area)

func _build_ui() -> void:
	var title := Label.new()
	title.text = "地城探险"
	title.position = Vector2(28, 22)
	title.add_theme_font_size_override("font_size", 28)
	add_child(title)
	hud_label = Label.new()
	hud_label.position = Vector2(28, 65)
	hud_label.size = Vector2(500, 45)
	add_child(hud_label)
	log_label = Label.new()
	log_label.position = Vector2(28, 600)
	log_label.size = Vector2(1050, 40)
	log_label.text = "走进区域并按 E 交互。"
	log_label.add_theme_color_override("font_color", Color("c5d7ff"))
	add_child(log_label)

func _process(delta: float) -> void:
	refresh_timer += delta
	event_cooldown = maxf(0.0, event_cooldown - delta)
	if refresh_timer >= 0.35:
		refresh_timer = 0.0
		_refresh_players()
		_update_hud()

func _refresh_players() -> void:
	var nm := get_node_or_null("/root/NetworkManager")
	if nm == null:
		return
	var source_value: Variant = nm.get("players")
	if not (source_value is Dictionary):
		return
	var source: Dictionary = source_value
	var local_id: int = int(nm.call("get_local_peer_id"))
	var seen: Dictionary = {}
	for raw_id in source.keys():
		var peer_id: int = int(raw_id)
		seen[peer_id] = true
		if not player_nodes.has(peer_id):
			var player: Node = PLAYER_SCENE.instantiate()
			player.name = "Player_%d" % peer_id
			players_root.add_child(player)
			player_nodes[peer_id] = player
			var info: Dictionary = source[raw_id]
			if player.has_method("setup"):
				player.call("setup", peer_id, str(info.get("name", "玩家")), str(info.get("race", "人类")), peer_id == local_id)
			if player is Node2D:
				(player as Node2D).position = Vector2(100 + (peer_id % 4) * 55, 385)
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

func _zone_at_player() -> int:
	var player := _local_player()
	if player == null:
		return -1
	if DICE_ZONE.grow(30.0).has_point(player.position):
		return 0
	if BATTLE_ZONE.grow(30.0).has_point(player.position):
		return 1
	if EXTRACT_ZONE.grow(30.0).has_point(player.position):
		return 2
	return -1

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact") or event_cooldown > 0.0:
		return
	var zone := _zone_at_player()
	if zone < 0:
		return
	event_cooldown = 0.8
	var nm := get_node_or_null("/root/NetworkManager")
	var host := nm != null and bool(nm.get("is_host"))
	if host or multiplayer.multiplayer_peer == null:
		_resolve_zone(zone, int(nm.call("get_local_peer_id")) if nm != null else 1)
	else:
		match zone:
			0:
				request_dice.rpc_id(1)
			1:
				request_battle.rpc_id(1)
			2:
				request_extract.rpc_id(1)

@rpc("any_peer", "reliable")
func request_dice() -> void:
	if _is_host():
		_resolve_zone(0, multiplayer.get_remote_sender_id())

@rpc("any_peer", "reliable")
func request_battle() -> void:
	if _is_host():
		_resolve_zone(1, multiplayer.get_remote_sender_id())

@rpc("any_peer", "reliable")
func request_extract() -> void:
	if _is_host():
		_resolve_zone(2, multiplayer.get_remote_sender_id())

func _is_host() -> bool:
	var nm := get_node_or_null("/root/NetworkManager")
	return nm == null or multiplayer.multiplayer_peer == null or bool(nm.get("is_host"))

func _resolve_zone(zone: int, actor_peer: int) -> void:
	match zone:
		0:
			_perform_dice(actor_peer)
		1:
			_enter_battle()
		2:
			_extract_to_camp()

func _perform_dice(actor_peer: int) -> void:
	var roller := get_node_or_null("/root/DiceRoller")
	var result: Dictionary = {"raw": 1, "mod": 2, "total": 3, "dc": 12, "outcome": 0}
	if roller != null:
		result = roller.call("check_d20", 2, 12, 0)
	result["peer_id"] = actor_peer
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and (bool(nm.get("is_host")) or multiplayer.multiplayer_peer == null):
		nm.call("broadcast_dice_result", result)
	else:
		_show_dice_popup(actor_peer, result)
	log_label.text = "D20 事件已结算，全员同步。"

func _enter_battle() -> void:
	var gs := get_node_or_null("/root/GameState")
	if gs != null:
		gs.call("set_phase", 2)
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and bool(nm.get("is_host")):
		nm.call("change_scene_for_all", "res://scenes/battle/Battle.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/battle/Battle.tscn")

func _extract_to_camp() -> void:
	var gs := get_node_or_null("/root/GameState")
	if gs != null and _is_host():
		gs.call("return_to_camp_with_loot")
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and bool(nm.get("is_host")):
		nm.call("change_scene_for_all", "res://scenes/camp/Camp.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/camp/Camp.tscn")

func _show_dice_popup(peer_id: int, result: Dictionary) -> void:
	var popup: Node = preload("res://ui/DicePopup.tscn").instantiate()
	popup_layer.add_child(popup)
	if popup.has_method("show_result"):
		popup.call("show_result", peer_id, result)

func _on_dice_payload(payload: Dictionary) -> void:
	_show_dice_popup(int(payload.get("peer_id", 1)), payload)

func _update_hud() -> void:
	var gs := get_node_or_null("/root/GameState")
	var loot_text := "战利品：无"
	if gs != null:
		var loot: Array = gs.get("loot")
		if not loot.is_empty():
			var parts: PackedStringArray = []
			for entry_value in loot:
				if entry_value is Dictionary:
					var entry: Dictionary = entry_value
					parts.append("%s x%s" % [str(entry.get("item", "物品")), str(entry.get("amount", 1))])
			loot_text = "战利品：" + "、".join(parts)
	hud_label.text = loot_text

func _draw() -> void:
	draw_rect(Rect2(0, 0, 1152, 648), Color("111821"), true)
	draw_rect(Rect2(90, 90, 1040, 480), Color("273344"), true)
	_draw_zone(DICE_ZONE, Color("4a5873"), "D20 事件")
	_draw_zone(BATTLE_ZONE, Color("634b4b"), "哥布林巡逻")
	_draw_zone(EXTRACT_ZONE, Color("355c56"), "撤离传送阵")

func _draw_zone(rect: Rect2, color: Color, caption: String) -> void:
	draw_rect(rect, color, true)
	draw_rect(rect, Color("d3e2ff"), false, 3.0)
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(18, 72), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color("ecf4ff"))