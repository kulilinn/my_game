extends Node2D

## Each angler has one cast. The host advances the bite clock and settles
## shared fish; each player's stamina and quest journal belong to that player.
signal feedback(message: String, sound: String)

const SPOT := preload("res://scenes/world/FishingSpot.gd")
const LINE := preload("res://scenes/world/FishingLine.gd")
var world: Node
var bag: Node
var local_rules := FishingSystem.new()
var spots: Array[Node2D] = []
var rules_by_peer: Dictionary[int, FishingSystem] = {}
var active_spots: Dictionary[int, int] = {}
var lines: Dictionary[int, Node2D] = {}
var observers: Array[int] = []
var pending_spot := -1
var cancel_pending := false
var elapsed := 0.0
var local_id := 1
var authority := true

func setup(owner_world: Node, survival: Node) -> void:
	local_id = NetworkManager.get_local_peer_id()
	authority = multiplayer.multiplayer_peer == null or multiplayer.is_server()
	world = owner_world
	bag = survival
	_register_rules(local_id, local_rules)
	for bank in 2:
		for pool in 3:
			var id := bank * 3 + pool
			var spot := SPOT.new()
			spot.name = "FishingSpot_%d" % id
			spot.position = Vector2(688 + pool * 192, 1136 if bank == 0 else 1296)
			add_child(spot)
			# Both banks face the same shoal. Land the float on the near edge of it.
			var pool_center := Vector2(spot.position.x + 8, 1216 + sin(pool * 2.0) * 9.0)
			spot.setup(self, id, pool_center, pool_center + Vector2(0, -9 if bank == 0 else 9))
			spots.append(spot)
	bag.quickbar_changed.connect(_check_local_line.unbind(2))
	bag.inventory_changed.connect(_check_local_line.unbind(1))
	multiplayer.peer_disconnected.connect(_peer_left)
	if NetworkManager.connected:
		NetworkManager.player_list_changed.connect(_check_session)
	if not authority:
		_watch_river.rpc_id(1)

func _register_rules(peer: int, rules: FishingSystem) -> void:
	add_child(rules)
	rules.setup(bag.inventory, bag.stamina, bag.max_stamina)
	rules.fishing_state_changed.connect(_state_changed.bind(peer))
	rules_by_peer[peer] = rules

func _process(delta: float) -> void:
	elapsed += delta
	if not authority:
		_check_local_line()
		return
	for peer: int in active_spots.keys():
		var index := active_spots[peer]
		var rules := rules_by_peer[peer]
		if not _can_fish(peer, index):
			rules.cancel("已离开钓点或换下鱼竿，已收线")
		else:
			if peer == local_id:
				rules.set_stamina(bag.stamina)
			rules.tick(delta, elapsed)

func _can_fish(peer: int, index: int) -> bool:
	var actor: Node2D = world.player_nodes.get(peer)
	if actor == null or not _in_reach(actor, index) or bag.inventory.get("fishing_rod", 0) <= 0:
		return false
	if peer == local_id:
		return bag.selected_item() == "fishing_rod"
	return NetworkManager.players.get(peer, {}).get("held_item", "") == "fishing_rod"

func _in_reach(actor: Node2D, index: int) -> bool:
	return index >= 0 and index < spots.size() and actor.global_position.distance_to(spots[index].global_position) <= actor.interaction_radius

func _rod_hint() -> String:
	var slot: int = bag.quickbar.find("fishing_rod")
	if bag.inventory.get("fishing_rod", 0) <= 0:
		return "需要鱼竿 · 按 B 打开制作"
	return "按 %d 装备鱼竿" % (slot + 1) if slot >= 0 else "请先装备鱼竿"

func prompt(index: int, actor: Node) -> String:
	if actor.held_item_id != "fishing_rod":
		return _rod_hint()
	var line: Node2D = lines.get(local_id)
	if line != null and line.spot_index == index:
		match line.stage:
			"waiting": return "留意浮漂　·　Esc 收线"
			"bite": return "咬钩！按 E 或空格收杆"
			"caught": return "正在收回钓获"
	return "河岸鱼群　·　E 或空格抛竿"

func interact(index: int, actor: Node2D) -> Dictionary:
	if not authority and not NetworkManager.connected:
		return {}
	if actor.held_item_id != "fishing_rod":
		return {"ok": false, "message": _rod_hint()}
	var peer := local_id
	var line: Node2D = lines.get(peer)
	var action := "cast"
	if line != null:
		if line.stage == "caught" or pending_spot >= 0 or cancel_pending:
			return {}
		if line.stage in ["waiting", "bite"]:
			if line.spot_index != index:
				return {"ok": false, "message": "请先收回原钓点的鱼线"}
			if line.stage == "waiting":
				return {"ok": false, "message": "浮漂还没沉，等咬钩时按 E 或空格"}
			action = "reel"
	if pending_spot >= 0 or cancel_pending:
		return {}
	if bag.stamina < local_rules.cast_stamina_cost and action == "cast":
		return {"ok": false, "message": "体力不足，钓鱼需要 %d 点体力" % local_rules.cast_stamina_cost}
	if authority:
		var result := _act(peer, action, index, bag.stamina)
		# Accepted actions are presented by the authoritative state-change signal.
		return {} if result.get("ok", false) else result
	pending_spot = index
	_request.rpc_id(1, action, index, bag.stamina)
	return {}

func _act(peer: int, action: String, index: int, energy: int) -> Dictionary:
	if action == "cancel":
		if active_spots.get(peer, -1) == index:
			rules_by_peer[peer].cancel()
		elif peer != local_id:
			_refused.rpc_id(peer, "")
		return {}
	if not _can_fish(peer, index):
		return {"ok": false, "message": "请装备鱼竿并靠近岸边鱼群"}
	if not rules_by_peer.has(peer):
		_register_rules(peer, FishingSystem.new())
	var rules := rules_by_peer[peer]
	rules.inventory = bag.inventory
	rules.set_stamina(energy)
	if action == "reel" and active_spots.get(peer, -1) == index:
		return rules.interact(elapsed)
	if action != "cast" or active_spots.has(peer):
		return {"ok": false, "message": "这次抛竿已结束或鱼线仍在水中"}
	active_spots[peer] = index
	var result := rules.cast(elapsed)
	if not result.ok:
		active_spots.erase(peer)
	return result

func _check_local_line() -> void:
	var peer := local_id
	var line: Node2D = lines.get(peer)
	var index := pending_spot
	if line != null and line.stage in ["waiting", "bite"]:
		index = line.spot_index
	if index >= 0 and not _can_fish(peer, index):
		cancel_local()

func cancel_local() -> void:
	var peer := local_id
	var line: Node2D = lines.get(peer)
	var index := pending_spot
	if line != null and line.stage in ["waiting", "bite"]:
		index = line.spot_index
	if index < 0 or cancel_pending:
		return
	if authority:
		_act(peer, "cancel", index, 0)
	else:
		cancel_pending = true
		_request.rpc_id(1, "cancel", index, 0)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		var line: Node2D = lines.get(local_id)
		if pending_spot >= 0 or (line != null and line.stage in ["waiting", "bite"]):
			cancel_local()
			get_viewport().set_input_as_handled()

func _state_changed(stage: String, message: String, peer: int) -> void:
	if not active_spots.has(peer):
		return
	var index := active_spots[peer]
	var rules := rules_by_peer[peer]
	if stage not in ["waiting", "bite"]:
		active_spots.erase(peer)
	if stage == "caught":
		GameState._broadcast_inventory()
	var window := rules.bite_deadline - elapsed if stage == "bite" else rules.bite_window_seconds
	var water: Vector2 = spots[index].water
	if stage == "waiting":
		# Two nearby anglers land their floats apart. All observers get the same point.
		var actor: Node2D = world.player_nodes[peer]
		water.x += clampf((actor.global_position.x - spots[index].global_position.x) * 0.4, -15.0, 15.0)
	elif lines.has(peer):
		water = lines[peer].water
	_show_event(peer, index, stage, message, window, water)
	for guest in observers:
		_show_event.rpc_id(guest, peer, index, stage, message, window, water)

@rpc("any_peer", "reliable")
func _request(action: String, index: int, energy: int) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if not authority or peer not in observers:
		return
	var result := _act(peer, action, index, energy)
	if not result.get("ok", false) and result.has("message"):
		_refused.rpc_id(peer, result.message)

@rpc("authority", "reliable")
func _refused(message: String) -> void:
	pending_spot = -1
	cancel_pending = false
	feedback.emit(message, "")

@rpc("any_peer", "reliable")
func _watch_river() -> void:
	var guest := multiplayer.get_remote_sender_id()
	if not authority or not NetworkManager.players.has(guest) or guest in observers:
		return
	observers.append(guest)
	for peer: int in active_spots:
		var rules := rules_by_peer[peer]
		var stage := "bite" if rules.state == FishingSystem.State.BITE else "waiting"
		_show_event.rpc_id(guest, peer, active_spots[peer], stage, "", maxf(0.0, rules.bite_deadline - elapsed), lines[peer].water)

@rpc("authority", "reliable")
func _show_event(peer: int, index: int, stage: String, message: String, window: float, water: Vector2) -> void:
	var actor: Node2D = world.player_nodes.get(peer)
	if actor == null:
		return
	var local := peer == local_id
	var line: Node2D = lines.get(peer)
	if stage in ["waiting", "bite"] and (line == null or line.stage not in ["waiting", "bite"]):
		if line != null:
			line.hide()
			line.queue_free()
		line = LINE.new()
		line.angler = actor
		line.spot_index = index
		line.water = water
		line.local_cast = local
		lines[peer] = line
		add_child(line)
		line.tree_exiting.connect(_remove_line.bind(peer, line), CONNECT_ONE_SHOT)
	if line != null:
		line.set_stage(stage, window)
		if stage == "idle":
			line.hide()
			line.queue_free()
	actor.show_fishing_pose(water, stage in ["waiting", "bite", "caught"], stage in ["waiting", "caught"])
	if not local:
		return
	pending_spot = -1
	if stage not in ["waiting", "bite"]:
		cancel_pending = false
	if not authority:
		match stage:
			"waiting": local_rules.state = FishingSystem.State.WAITING
			"bite": local_rules.state = FishingSystem.State.BITE
			_: local_rules.state = FishingSystem.State.IDLE
	if stage == "caught":
		bag.spend_stamina(local_rules.cast_stamina_cost)
		get_tree().call_group("frontier_quest_trackers", "record", "catch", "fish")
	elif stage == "missed":
		bag.set_stamina(bag.stamina - 1)
	feedback.emit(message, "fish_" + stage)

func _remove_line(peer: int, line: Node2D) -> void:
	if lines.get(peer) == line:
		lines.erase(peer)
		if is_instance_valid(line.angler):
			line.angler.show_fishing_pose(line.water, false, false)

func _check_session() -> void:
	if NetworkManager.connected:
		return
	active_spots.clear()
	observers.clear()
	pending_spot = -1
	cancel_pending = false
	local_rules.cancel()
	for line: Node2D in lines.values():
		line.set_stage("idle", 0)
		line.hide()
		line.queue_free()

func _peer_left(peer: int) -> void:
	observers.erase(peer)
	active_spots.erase(peer)
	if rules_by_peer.has(peer):
		rules_by_peer[peer].queue_free()
		rules_by_peer.erase(peer)
	if lines.has(peer):
		lines[peer].queue_free()
