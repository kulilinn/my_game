extends Node

## Host-authoritative ENet session and lightweight player replication.

signal player_list_changed
signal position_received(peer_id: int, position: Vector2)
signal scene_changed(path: String)
signal connection_status(message: String)
signal dice_result_received(payload: Dictionary)

const DEFAULT_PORT: int = 7777
const MAX_CLIENTS: int = 4

var players: Dictionary = {}
var current_scene_path: String = ""
var local_name: String = "玩家"
var local_race: String = "人类"
var is_host: bool = false
var connected: bool = false
var _local_held_item := "wood_club"

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func configure_local_identity(display_name: String, race: String) -> void:
	local_name = display_name.strip_edges()
	if local_name.is_empty():
		local_name = "玩家"
	local_race = race

func set_local_identity(display_name: String, race: String) -> void:
	configure_local_identity(display_name, race)

func register_local_player(display_name: String, race: String) -> void:
	configure_local_identity(display_name, race)

func change_scene_all(path: String) -> void:
	change_scene_for_all(path)

func create_host(port: int = DEFAULT_PORT) -> bool:
	var peer := ENetMultiplayerPeer.new()
	var result: Error = peer.create_server(port, MAX_CLIENTS)
	if result != OK:
		connection_status.emit("创建房间失败：%s" % error_string(result))
		return false
	multiplayer.multiplayer_peer = peer
	is_host = true
	connected = true
	_local_held_item = "wood_club"
	players.clear()
	players[1] = _new_player(1, local_name, local_race)
	var state := get_node_or_null("/root/GameState")
	if state != null and state.has_method("register_party_member"):
		state.call("register_party_member", 1, local_name, false, 100, 100)
	player_list_changed.emit()
	connection_status.emit("房间已创建，端口 %d" % port)
	return true

func join_host(ip: String = "127.0.0.1", port: int = DEFAULT_PORT) -> bool:
	var peer := ENetMultiplayerPeer.new()
	var result: Error = peer.create_client(ip.strip_edges(), port)
	if result != OK:
		connection_status.emit("连接失败：%s" % error_string(result))
		return false
	multiplayer.multiplayer_peer = peer
	is_host = false
	connected = false
	connection_status.emit("正在连接房主 %s:%d" % [ip, port])
	return true

func disconnect_session() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	players.clear()
	connected = false
	is_host = false
	current_scene_path = ""
	player_list_changed.emit()

func get_local_peer_id() -> int:
	if multiplayer.multiplayer_peer == null:
		return 1
	return multiplayer.get_unique_id()

func get_local_player() -> Dictionary:
	return players.get(get_local_peer_id(), _new_player(get_local_peer_id(), local_name, local_race))

func all_players_ready() -> bool:
	if players.is_empty():
		return false
	for value in players.values():
		if not bool((value as Dictionary).get("ready", false)):
			return false
	return true

func set_player_ready(ready: bool) -> void:
	if is_host or multiplayer.multiplayer_peer == null:
		_apply_ready(get_local_peer_id(), ready)
		if multiplayer.multiplayer_peer != null:
			_broadcast_players()
	else:
		_submit_ready.rpc_id(1, ready)

func set_held_item(item: String) -> void:
	if not connected or not players.has(get_local_peer_id()):
		return
	if _local_held_item == item:
		return
	_local_held_item = item
	if is_host:
		_sync_held_item.rpc(get_local_peer_id(), item)
	else:
		_submit_held_item.rpc_id(1, item)

@rpc("any_peer", "reliable")
func _submit_held_item(item: String) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if not is_host or not players.has(sender) or (item != "" and not ArtLibrary.EQUIPMENT.has(item)):
		return
	_sync_held_item.rpc(sender, item)

@rpc("authority", "call_local", "reliable")
func _sync_held_item(peer_id: int, item: String) -> void:
	if players.has(peer_id):
		players[peer_id]["held_item"] = item

func request_farm_interaction(index: int, peer_id: int, crop_key: String = "healing_herb") -> void:
	if is_host or multiplayer.multiplayer_peer == null:
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null and gs.has_method("interact_farm"):
			gs.call("interact_farm", index, peer_id, crop_key)
	else:
		_submit_farm_interaction.rpc_id(1, index, crop_key)

@rpc("any_peer", "reliable")
func _submit_farm_interaction(index: int, crop_key: String) -> void:
	if not is_host:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and gs.has_method("interact_farm"):
		gs.call("interact_farm", index, sender, crop_key)
func send_position(position: Vector2) -> void:
	if multiplayer.multiplayer_peer == null or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		position_received.emit(get_local_peer_id(), position)
		return
	if is_host:
		_apply_position(get_local_peer_id(), position)
		_broadcast_position.rpc(get_local_peer_id(), position)
	else:
		_submit_position.rpc_id(1, position)

func change_scene_for_all(path: String) -> void:
	if not is_host and multiplayer.multiplayer_peer != null:
		return
	current_scene_path = path
	if multiplayer.multiplayer_peer == null:
		_sync_scene(path)
	else:
		_sync_scene.rpc(path)

func set_ready(ready: bool) -> void:
	set_player_ready(ready)

func broadcast_dice_result(payload: Dictionary) -> void:
	if multiplayer.multiplayer_peer == null:
		dice_result_received.emit(payload)
	elif is_host:
		_sync_dice.rpc(payload)

@rpc("any_peer", "reliable")
func request_join(display_name: String, race: String) -> void:
	if not is_host:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	players[sender] = _new_player(sender, display_name, race)
	var state := get_node_or_null("/root/GameState")
	if state != null and state.has_method("register_party_member"):
		state.call("register_party_member", sender, display_name, false, 100, 100)
	_broadcast_players()
	var state_inventory := get_node("/root/GameState")
	state_inventory.rpc_id(sender, "rpc_apply_inventory", state_inventory.inventory)
	var production := get_node("/root/ProductionSystem")
	production.rpc_id(sender, "sync_buildings", production.get_placed_buildings())
	if not current_scene_path.is_empty():
		_sync_scene.rpc_id(sender, current_scene_path)

@rpc("any_peer", "reliable")
func _submit_ready(ready: bool) -> void:
	if not is_host:
		return
	_apply_ready(multiplayer.get_remote_sender_id(), ready)
	_broadcast_players()

@rpc("any_peer", "unreliable_ordered")
func _submit_position(position: Vector2) -> void:
	if not is_host:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	_apply_position(sender, position)
	_broadcast_position.rpc(sender, position)

@rpc("authority", "call_local", "reliable")
func _sync_players(snapshot: Dictionary) -> void:
	players = snapshot.duplicate(true)
	player_list_changed.emit()

@rpc("authority", "call_local", "unreliable_ordered")
func _broadcast_position(peer_id: int, position: Vector2) -> void:
	_apply_position(peer_id, position)
	position_received.emit(peer_id, position)

@rpc("authority", "call_local", "reliable")
func _sync_scene(path: String) -> void:
	current_scene_path = path
	scene_changed.emit(path)
	if get_tree().current_scene != null and get_tree().current_scene.scene_file_path == path:
		return
	if ResourceLoader.exists(path):
		get_tree().change_scene_to_file(path)

@rpc("authority", "call_local", "reliable")
func _sync_dice(payload: Dictionary) -> void:
	dice_result_received.emit(payload)

func _on_connected_to_server() -> void:
	connected = true
	_local_held_item = "wood_club"
	connection_status.emit("已连接房主")
	request_join.rpc_id(1, local_name, local_race)

func _on_connection_failed() -> void:
	connected = false
	connection_status.emit("连接失败，请检查房主 IP 和端口")

func _on_server_disconnected() -> void:
	disconnect_session()
	get_tree().change_scene_to_file("res://scenes/main/MainLobby.tscn")
	connection_status.emit("房主已断开连接")

func _on_peer_connected(peer_id: int) -> void:
	if is_host:
		connection_status.emit("玩家 %d 已连接" % peer_id)

func _on_peer_disconnected(peer_id: int) -> void:
	players.erase(peer_id)
	player_list_changed.emit()
	if is_host:
		_broadcast_players()

func _new_player(peer_id: int, display_name: String, race: String) -> Dictionary:
	return {
		"name": display_name,
		"race": race,
		"ready": false,
		"hp": 100,
		"max_hp": 100,
		"weapon_durability": 100,
		"held_item": "wood_club",
		"position": Vector2.ZERO,
	}

func _apply_ready(peer_id: int, ready: bool) -> void:
	if players.has(peer_id):
		players[peer_id]["ready"] = ready

func _apply_position(peer_id: int, position: Vector2) -> void:
	if players.has(peer_id):
		players[peer_id]["position"] = position

func _broadcast_players() -> void:
	_sync_players.rpc(players)
	player_list_changed.emit()


