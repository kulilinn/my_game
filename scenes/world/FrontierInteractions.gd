extends Node2D

## P2/P3 interaction layer. It keeps the main World loop unchanged and exposes
## all actions through the Player E-key interaction contract.

const RESOURCE_SCENE := preload("res://scenes/world/ResourceNode.tscn")
const FARM_PLOT := preload("res://scenes/world/FarmPlot.gd")
const FISHING_SPOT := preload("res://scenes/world/FishingSpot.gd")
const CAMP_CORE := preload("res://scenes/world/CampCore.gd")
const DWARF_SCENE := preload("res://scenes/entities/DwarfNpc.tscn")
const BUILDING_SCENE := preload("res://scenes/entities/Building.tscn")
const FARM_SYSTEM := preload("res://systems/FarmSystem.gd")
const FISHING_SYSTEM := preload("res://systems/FishingSystem.gd")

var survival: Node
var farm_system: Node
var fishing_system: Node
var elapsed: float = 0.0
var building_nodes: Dictionary = {}

func _ready() -> void:
	survival = get_node_or_null("/root/SurvivalSystem")
	if survival == null:
		return
	if _is_authority() and int(survival.inventory.get("wood", 0)) == 0 and int(survival.inventory.get("stone", 0)) == 0:
		# Camp-edge starter stock keeps the first workbench and tool craft reachable.
		survival.add_item("wood", 8)
		survival.add_item("stone", 4)
		survival.add_item("pelt", 1)
		survival.add_item("wheat_seed", 3)
		survival.add_item("herb_seed", 2)
	farm_system = FARM_SYSTEM.new()
	add_child(farm_system)
	farm_system.setup(9, survival.inventory)
	fishing_system = FISHING_SYSTEM.new()
	add_child(fishing_system)
	fishing_system.setup(survival.inventory, survival.stamina, survival.max_stamina)
	_spawn_resources()
	_spawn_farm()
	_spawn_fishing()
	_spawn_core_and_npc()
	_sync_buildings()
	var production := get_node_or_null("/root/ProductionSystem")
	if production != null:
		production.buildings_changed.connect(_on_buildings_changed)

func _process(delta: float) -> void:
	if survival == null:
		return
	elapsed += delta
	if farm_system != null:
		farm_system.set_inventory(survival.inventory)
		farm_system.tick(delta, elapsed)
	if fishing_system != null:
		fishing_system.inventory = survival.inventory
		fishing_system.set_stamina(int(survival.stamina), int(survival.max_stamina))
		fishing_system.tick(delta, elapsed)
	if fishing_system != null and int(fishing_system.get("state")) == 2:
		survival.set_stamina(int(fishing_system.get("stamina")))

func _is_authority() -> bool:
	return multiplayer.multiplayer_peer == null or multiplayer.is_server()

func _spawn_resources() -> void:
	var entries := [
		["tree", "松树", "stone_axe", 3, Vector2(6, 7)], ["tree", "松树", "stone_axe", 3, Vector2(11, 5)],
		["tree", "松树", "stone_axe", 3, Vector2(15, 11)], ["stone", "石块", "stone_pickaxe", 3, Vector2(40, 7)],
		["stone", "石块", "stone_pickaxe", 3, Vector2(44, 10)], ["ore", "铁矿脉", "stone_pickaxe", 4, Vector2(46, 16)],
		["ore", "铁矿脉", "stone_pickaxe", 4, Vector2(52, 27)], ["herb", "野生草药", "", 1, Vector2(8, 12)],
		["herb", "野生草药", "", 1, Vector2(13, 8)],
	]
	for index in entries.size():
		var entry: Array = entries[index]
		var node := RESOURCE_SCENE.instantiate()
		node.name = "Resource_%d" % index
		node.node_id = node.name
		node.node_type = entry[0]
		node.display_name = entry[1]
		node.required_tool_id = entry[2]
		node.hits_to_break = entry[3]
		node.respawn_seconds = 45.0
		node.position = (entry[4] as Vector2) * 32.0 + Vector2(16, 16)
		add_child(node)

func _spawn_farm() -> void:
	var origin: Vector2 = (get_parent().get_node("Markers/FarmOrigin") as Marker2D).position
	for index in 9:
		var plot := FARM_PLOT.new()
		plot.name = "FarmPlot_%d" % index
		plot.position = origin + Vector2(index % 3, index / 3) * 40.0
		plot.setup(farm_system, index, "wheat" if index % 3 != 2 else "herb")
		add_child(plot)

func _spawn_fishing() -> void:
	for index in 3:
		var spot := FISHING_SPOT.new()
		spot.name = "FishingSpot_%d" % index
		spot.position = (Vector2(21 + index * 6, 35) * 32.0) + Vector2(16, 16)
		spot.setup(fishing_system, survival, "钓点 %d" % (index + 1))
		add_child(spot)

func _spawn_core_and_npc() -> void:
	var core := CAMP_CORE.new()
	core.name = "CampCoreInteractable"
	core.position = get_parent().get_node("Markers/CoreMarker").position
	add_child(core)
	var dwarf := DWARF_SCENE.instantiate()
	dwarf.name = "Grin"
	dwarf.position = get_parent().get_node("Markers/DwarfMarker").position
	dwarf.add_to_group("interactable")
	add_child(dwarf)

func _on_buildings_changed(_buildings: Array[Dictionary]) -> void:
	_sync_buildings()

func _sync_buildings() -> void:
	var production := get_node_or_null("/root/ProductionSystem")
	if production == null:
		return
	var current: Dictionary = {}
	for state: Dictionary in production.get_placed_buildings():
		var id := int(state.get("id", -1))
		current[id] = true
		if not building_nodes.has(id):
			var building := BUILDING_SCENE.instantiate()
			building.name = "Building_%d" % id
			building.setup(state)
			building.add_to_group("interactable")
			if String(state.get("building_id", "")) in ["wood_wall", "wood_gate"]:
				building.add_to_group("frontier_barriers")
			add_child(building)
			building_nodes[id] = building
		else:
			building_nodes[id].refresh(state)
	for id in building_nodes.keys():
		if not current.has(id):
			building_nodes[id].queue_free()
			building_nodes.erase(id)
