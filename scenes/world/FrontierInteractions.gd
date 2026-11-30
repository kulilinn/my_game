extends Node2D

## P2/P3 interaction layer. It keeps the main World loop unchanged and exposes
## all actions through the Player E-key interaction contract.

const RESOURCE_SCENE := preload("res://scenes/world/ResourceNode.tscn")
const FARM_PLOT := preload("res://scenes/world/FarmPlot.gd")
const RIVER_FISHING := preload("res://scenes/world/RiverFishing.gd")
const CAMP_CORE := preload("res://scenes/world/CampCore.gd")
const DWARF_SCENE := preload("res://scenes/entities/DwarfNpc.tscn")
const BUILDING_SCENE := preload("res://scenes/entities/Building.tscn")
const FARM_SYSTEM := preload("res://systems/FarmSystem.gd")

var survival: Node
var farm_system: Node
var river := RIVER_FISHING.new()
var fishing_system: FishingSystem:
	get: return river.local_rules
var elapsed: float = 0.0
var building_nodes: Dictionary = {}
var farm_plot_nodes: Dictionary = {}

const STARTER_KIT := {
	"wood": 24,
	"stone": 16,
	"essence": 2,
	"pelt": 1,
	"wheat_seed": 3,
	"herb_seed": 2,
	"wood_club": 1,
	"stone_axe": 1,
	"stone_pickaxe": 1,
	"hoe": 1,
	"fishing_rod": 1,
}

func _ready() -> void:
	survival = get_node_or_null("/root/SurvivalSystem")
	if survival == null:
		return
	if _is_authority() and int(survival.inventory.get("wood", 0)) == 0 and int(survival.inventory.get("stone", 0)) == 0:
		# Give a new run enough stock to try every core loop immediately.
		for item_id: String in STARTER_KIT:
			survival.add_item(item_id, int(STARTER_KIT[item_id]))
	farm_system = FARM_SYSTEM.new()
	add_child(farm_system)
	farm_system.setup(0, survival.inventory)
	add_to_group("free_farmers")
	river.name = "RiverFishing"
	add_child(river)
	river.setup(get_parent(), survival)
	_spawn_resources()
	_spawn_farm()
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

func _is_authority() -> bool:
	return multiplayer.multiplayer_peer == null or multiplayer.is_server()

func _spawn_resources() -> void:
	# Coordinates mark the feet of each object. Every visible tree, flower
	# cluster and mineral deposit is spawned through the same gameplay scene.
	var sites := {
		"tree": [Vector2(944, 800), Vector2(698, 744), Vector2(650, 687),
			Vector2(598, 724), Vector2(638, 615), Vector2(688, 640),
			Vector2(128, 160), Vector2(224, 128), Vector2(320, 208), Vector2(432, 144),
			Vector2(560, 112), Vector2(704, 176), Vector2(896, 144), Vector2(1040, 208),
			Vector2(144, 624), Vector2(240, 736), Vector2(384, 608), Vector2(480, 864),
			Vector2(112, 960), Vector2(432, 1016), Vector2(1088, 976), Vector2(1168, 608),
			Vector2(208, 240), Vector2(368, 176), Vector2(496, 368)],
		"stone": [Vector2(984, 850), Vector2(1264, 368), Vector2(1504, 256),
			Vector2(1760, 480), Vector2(1600, 864), Vector2(1856, 816), Vector2(1296, 240), Vector2(1424, 336)],
		"ore": [Vector2(1060, 890), Vector2(1488, 528), Vector2(1680, 880)],
		"herb": [Vector2(894, 874), Vector2(667, 717), Vector2(272, 400), Vector2(432, 272)],
	}
	var labels := {"tree": "松树", "stone": "石块", "ore": "矿脉", "herb": "野生草药"}
	var tools := {"tree": "stone_axe", "stone": "stone_pickaxe", "ore": "stone_pickaxe", "herb": ""}
	for kind: String in sites:
		for i in sites[kind].size():
			var node := RESOURCE_SCENE.instantiate() as ResourceNode
			node.name = "%s_%d" % [kind, i]
			node.node_id = node.name
			node.node_type = kind
			node.display_name = labels[kind]
			node.required_tool_id = tools[kind]
			node.hits_to_break = survival.RESOURCE_RULES[kind].hits
			node.respawn_seconds = 45.0
			node.position = sites[kind][i]
			get_parent().get_node("Entities").add_child(node)

func _spawn_farm() -> void:
	# Crops are created by the player with the hoe. There is no fixed field.
	return

func interact_at(player: Node2D) -> Dictionary:
	if player == null or player.held_item_id != "hoe":
		return {"ok": false, "message": "装备木锄后，站在空地按 E 开垦"}
	var direction: Vector2 = player.facing_direction.normalized()
	if direction == Vector2.ZERO:
		direction = Vector2.DOWN
	var position: Vector2 = player.global_position + direction * 32.0
	var blocked: String = String(get_parent().call("_blocked_build_site", Rect2(position - Vector2(14, 14), Vector2(28, 28))))
	if not String(blocked).is_empty():
		return {"ok": false, "message": String(blocked)}
	for plot: Dictionary in farm_system.get_plots():
		if Vector2(plot.get("position", Vector2.ZERO)).distance_to(position) < 28.0:
			return {"ok": false, "message": "这里已经有农田"}
	var index: int = farm_system.add_plot(position)
	var plot: Node2D = FARM_PLOT.new()
	plot.name = "FarmPlot_%d" % index
	plot.position = position
	plot.setup(farm_system, index, "wheat")
	get_parent().get_node("Entities").add_child(plot)
	farm_plot_nodes[index] = plot
	return farm_system.interact(index, "wheat", "hoe")

func get_free_farm_prompt(player: Node2D) -> String:
	if player == null or player.held_item_id != "hoe":
		return ""
	return "空地按 E 开垦农田"

func _spawn_core_and_npc() -> void:
	var core := CAMP_CORE.new()
	core.name = "CampCoreInteractable"
	core.position = get_parent().get_node("Markers/CoreMarker").position
	get_parent().get_node("Entities").add_child(core)
	var dwarf := DWARF_SCENE.instantiate()
	dwarf.name = "Grin"
	dwarf.position = get_parent().get_node("Markers/DwarfMarker").position
	dwarf.add_to_group("interactable")
	get_parent().get_node("Entities").add_child(dwarf)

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
			get_parent().get_node("Entities").add_child(building)
			building_nodes[id] = building
		else:
			building_nodes[id].refresh(state)
	for id in building_nodes.keys():
		if not current.has(id):
			building_nodes[id].queue_free()
			building_nodes.erase(id)
