extends "res://tests/playtest_driver.gd"

# Two real Godot processes and one loopback ENet session. Files are barriers
# only; all player, inventory and building data must arrive through the game.
var role: String
var port: int
var directory: String
var net: Node
var prod: Node
var bag: Node
var actor: CharacterBody2D
const WORLD := "res://scenes/world/World.tscn"
const BENCH := Vector2(800, 896)
const GATE := Vector2(896, 960)

func _initialize() -> void:
	call_deferred("_run")

func mark(stage: String) -> void:
	var file := FileAccess.open(directory.path_join(stage), FileAccess.WRITE)
	file.store_line(role)
	file.close()

func wait_until(condition: Callable, description: String) -> bool:
	var deadline := Time.get_ticks_msec() + 9000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	var ok := bool(condition.call())
	check(ok, description)
	return ok

func barrier(stage: String) -> bool:
	return await wait_until(func(): return FileAccess.file_exists(directory.path_join(stage)), "peer reached " + stage)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 or args[0] not in ["host", "client"]:
		printerr("Expected -- host|client port rendezvous_directory")
		quit(2)
		return
	role = args[0]
	port = int(args[1])
	directory = args[2]
	net = root.get_node("NetworkManager")
	prod = root.get_node("ProductionSystem")
	bag = root.get_node("SurvivalSystem")
	change_scene_to_file("res://scenes/main/MainLobby.tscn")
	await scene_changed
	if role == "host":
		await host_session()
	else:
		await client_session()
	net.disconnect_session()
	if role == "client" and current_scene != null and current_scene.scene_file_path == WORLD:
		var river: Node = current_scene.get_node("FrontierInteractions").river
		check(river.local_rules.state == FishingSystem.State.IDLE and river.pending_spot == -1, "N26 guest drops its cast when the session closes")
	print("Co-op ", role, " failures: ", failures)
	quit(1 if failures else 0)

func host_session() -> void:
	net.configure_local_identity("房主", "矮人")
	if not net.create_host(port):
		check(false, "start test host")
		return
	net.change_scene_for_all(WORLD)
	await scene_changed
	await frames(4)
	actor = current_scene._local_player()
	prod.begin_build("workbench", BENCH, actor.position)
	check(prod.confirm_build(actor.position).ok and bag.inventory.wood == 16, "N01 host prepares world before join")
	await hold(KEY_S, 24)
	check(actor.position.y > 840, "N02 host moves before join")
	key(KEY_4)
	mark("ready")
	if not await barrier("client-loaded"):
		return
	if not await wait_until(func(): return net.players.size() == 2, "N03 two registered identities"):
		return
	var client_id := int(net.multiplayer.get_peers()[0])
	var guest: Node = current_scene.player_nodes.get(client_id)
	check(guest != null and guest.player_name == "客人" and guest.race == "精灵" and guest.position.x > 920, "N04 host sees client identity and movement")
	await wait_until(func(): return guest.held_item_id == "fishing_rod" and actor.held_item_id == "hoe", "N20 host sees guest's final equipment after rapid switches")
	prod.begin_build("wood_gate", GATE, actor.position)
	check(prod.confirm_build(actor.position).ok and bag.inventory.wood == 10, "N05 second construction charged once")
	mark("gate-built")
	if not await barrier("client-checked"):
		return
	check(prod.placed_buildings.size() == 3 and bag.inventory.wood == 6, "N15 guest wall accepted once on host")
	bag.apply_damage(bag.health - 35)
	var health_before: int = bag.health
	var potions_before: int = bag.inventory.get("heal_potion", 0)
	bag.add_item("heal_potion", 1)
	root.get_node("GameState")._broadcast_inventory()
	if not await barrier("guest-used-potion"):
		return
	check(bag.health == health_before and bag.inventory.heal_potion == potions_before,
			"N27 guest used one shared potion without healing the host")
	await fish_as_host(client_id)
	await wait_until(func(): return net.players.size() == 1 and current_scene.player_nodes.size() == 1, "N06 disconnected guest disappears")

func client_session() -> void:
	if not await barrier("ready"):
		return
	net.configure_local_identity("客人", "精灵")
	check(net.join_host("127.0.0.1", port), "N07 client starts connection")
	if not await wait_until(func(): return current_scene != null and current_scene.scene_file_path == WORLD, "N08 late join loads host world"):
		return
	await frames(10)
	actor = current_scene._local_player()
	check(actor != null and actor.is_local_player and current_scene.player_nodes.size() == 2, "N09 correct local player and roster")
	check(current_scene.player_nodes[1].position.y > 840, "N10 stationary host appears at last transmitted location")
	check(bag.inventory.get("wood", 0) == 16 and bag.inventory.get("stone_axe", 0) == 1, "N11 late join receives current inventory")
	check(prod.placed_buildings.size() == 1 and prod.placed_buildings[0].position == BENCH and current_scene.find_child("Building_1", true, false) != null, "N12 preexisting bench exists on client")
	await wait_until(func(): return current_scene.player_nodes[1].held_item_id == "hoe" and actor.held_item_id == "wood_club", "N19 late guest sees host's selected hoe separately from own club")
	key(KEY_5)
	key(KEY_2)
	key(KEY_5)
	await hold(KEY_D, 23)
	await frames(5)
	mark("client-loaded")
	if not await barrier("gate-built"):
		return
	await wait_until(func(): return prod.placed_buildings.size() == 2 and bag.inventory.get("wood", -1) == 10, "N13 live build and material balance converge")
	check(current_scene.get_node("FrontierInteractions").building_nodes.size() == 2 and current_scene.get_node("FrontierDefense").structures.actors.size() == 1, "N14 client has visual and physical gate")
	var replies: Array[String] = []
	prod.build_answer.connect(func(message: String): replies.append(message))
	var wall := Vector2(992, 960)
	# Submit a second click before the first reply has reached the client.
	for i in 2:
		prod.begin_build("wood_wall", wall, actor.position)
		prod.confirm_build(actor.position)
	await wait_until(func(): return replies.size() == 2, "N17 host acknowledges both competing placements")
	check(replies.count("建造完成") == 1 and replies.count("与现有建筑重叠") == 1, "N18 duplicate request is rejected by host")
	await wait_until(func(): return prod.placed_buildings.size() == 3 and bag.inventory.get("wood", -1) == 6, "N16 guest construction confirmed at shared cost")
	mark("client-checked")
	if not await wait_until(func(): return bag.inventory.get("heal_potion", 0) == 1, "guest receives a shared potion"):
		return
	bag.apply_damage(bag.health - 10)
	var used: Array[String] = []
	bag.food_eaten.connect(func(id: String): used.append(id))
	var pack: InventoryPanel = current_scene.get_node("FrontierDefense").hud.inventory_panel
	click(current_scene.get_node("FrontierDefense").hud.action_buttons[1].get_global_rect().get_center())
	await frames(3)
	var potion := button(pack, "止血药水")
	if potion != null:
		pack.scroll.ensure_control_visible(potion)
		await frames(2)
		# Both clicks can be sent before the host reply reaches the guest.
		click(potion.get_global_rect().get_center())
		click(potion.get_global_rect().get_center())
	check(potion != null, "N28 guest can click a potion in the backpack")
	await wait_until(func(): return used.size() > 0 and bag.inventory.get("heal_potion", -1) == 0,
			"N28 guest receives the updated stack and its recovery")
	check(used == ["heal_potion"] and bag.health == 60 and actor.held_item_id == "fishing_rod",
			"N28 the last potion heals its user only once and preserves equipment")
	click(current_scene.get_node("FrontierDefense").hud.action_buttons[1].get_global_rect().get_center())
	mark("guest-used-potion")
	await fish_as_guest()

func go_fishing() -> Node:
	actor.position = Vector2(858 if role == "host" else 902, 1133)
	key(KEY_5)
	await frames(10)
	return current_scene.get_node("FrontierInteractions").river

func fish_as_host(guest: int) -> void:
	var river: Node = await go_fishing()
	var energy := int(bag.stamina)
	key(KEY_E)

	mark("host-cast")
	if not await wait_until(func(): return river.active_spots.has(guest), "N21 two independent casts at the same fishing spot"):
		return
	await wait_until(func(): return river.local_rules.state == FishingSystem.State.BITE, "host sees its bite")
	key(KEY_E)
	await wait_until(func(): return bag.inventory.get("fish", 0) == 2, "N22 host settles both catches in the shared bag")
	check(bag.stamina == energy - 5 and current_scene.get_node("FrontierDefense").journal.counts.get("catch/fish", 0) == 1, "N23 host pays once and earns only its own quest credit")
	mark("fish-settled")
	if await barrier("guest-leaving"):
		await wait_until(func(): return not river.active_spots.has(guest) and not river.lines.has(guest), "N26 disconnect releases the guest's cast")

func fish_as_guest() -> void:
	var river: Node = await go_fishing()
	if not await barrier("host-cast"):
		return

	await wait_until(func(): return river.lines.has(1), "N24 remote rod and float appear before the guest casts")
	var energy := int(bag.stamina)
	key(KEY_E)
	if not await wait_until(func(): return river.local_rules.state == FishingSystem.State.BITE, "guest receives its own bite"):
		return
	key(KEY_E)
	key(KEY_E)
	await wait_until(func(): return bag.inventory.get("fish", 0) == 2, "N25 guest receives shared inventory after both reels")
	check(bag.stamina == energy - 5 and current_scene.get_node("FrontierDefense").journal.counts.get("catch/fish", 0) == 1, "N25 guest pays once and earns its own quest credit")
	await barrier("fish-settled")
	await create_timer(0.65).timeout
	key(KEY_E)
	await wait_until(func(): return river.local_rules.state == FishingSystem.State.WAITING, "guest starts final cast before disconnect")
	mark("guest-leaving")
