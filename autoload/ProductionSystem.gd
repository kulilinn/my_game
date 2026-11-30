extends Node

## Shared P3 production state. All mutations are host-authoritative and kept in
## this singleton so placed buildings survive scene changes during a run.
signal craft_completed(result: Dictionary)
signal trade_completed(result: Dictionary)
signal build_preview_changed(preview: Dictionary)
signal building_placed(building: Dictionary)
signal building_changed(building: Dictionary)
signal build_answer(message: String)
signal buildings_changed(buildings: Array[Dictionary])

const GRID_SIZE: int = 32
const MAP_BOUNDS: Rect2 = Rect2(0, 0, 2048, 1536)

var recipes: Dictionary = {}
var trades: Dictionary = {}
var building_defs: Dictionary = {}
var placed_buildings: Array[Dictionary] = []
var build_preview: Dictionary = {}
var _next_building_id: int = 1
var watchtower_available: Callable
var site_blocker: Callable

func _ready() -> void:
	_build_recipes()
	_build_trades()
	_build_building_defs()
	buildings_changed.connect(_publish_buildings)

func _is_authority() -> bool:
	return multiplayer.multiplayer_peer == null or multiplayer.is_server()

func _game_state() -> Node:
	return get_node_or_null("/root/GameState")

func _inventory() -> Dictionary:
	var survival := get_node_or_null("/root/SurvivalSystem")
	if survival != null:
		var shared := survival.get("inventory") as Dictionary
		if shared != null:
			return shared
	var state := _game_state()
	if state == null:
		return {}
	return state.get("inventory") as Dictionary

func _broadcast_inventory() -> void:
	var survival := get_node_or_null("/root/SurvivalSystem")
	if survival != null and survival.has_signal("inventory_changed"):
		survival.inventory_changed.emit(survival.inventory_snapshot())
	var state := _game_state()
	if state != null and state.has_method("_broadcast_inventory"):
		state.call("_broadcast_inventory")
	elif state != null and state.has_signal("inventory_changed"):
		state.inventory_changed.emit(state.get("inventory"))

func _build_recipes() -> void:
	recipes = {
		"wood_club": {"name": "木棒", "cost": {"wood": 4}, "output": "wood_club", "amount": 1},
		"stone_axe": {"name": "石斧", "cost": {"wood": 3, "stone": 2}, "output": "stone_axe", "amount": 1},
		"stone_pickaxe": {"name": "石镐", "cost": {"wood": 3, "stone": 2}, "output": "stone_pickaxe", "amount": 1},
		"hoe": {"name": "木锄", "cost": {"wood": 4}, "output": "hoe", "amount": 1},
		"fishing_rod": {"name": "鱼竿", "cost": {"wood": 4, "pelt": 1}, "output": "fishing_rod", "amount": 1},
		"short_sword": {"name": "铁短剑", "cost": {"ore": 3, "wood": 2}, "output": "short_sword", "amount": 1},
		"heal_potion": {"name": "止血药水", "cost": {"herb": 2}, "output": "heal_potion", "amount": 1},
		"cooked_fish": {"name": "烤鱼", "cost": {"fish": 1}, "output": "cooked_fish", "amount": 1},
		"cooked_meat": {"name": "烤肉", "cost": {"meat": 1}, "output": "cooked_meat", "amount": 1},
		"bread": {"name": "麦面包", "cost": {"wheat": 3}, "output": "bread", "amount": 1},
	}

func _build_trades() -> void:
	trades = {
		"wood_to_ore": {"name": "木材换矿石", "cost": {"wood": 6}, "output": {"ore": 2}},
		"fish_to_wheat_seed": {"name": "生鱼换小麦种子", "cost": {"fish": 2}, "output": {"wheat_seed": 2}},
		"pelt_to_herb_seed": {"name": "兽皮换草药种子", "cost": {"pelt": 1}, "output": {"herb_seed": 2}},
		"pelt_to_essence": {"name": "兽皮换魔法精华", "cost": {"pelt": 3}, "output": {"essence": 1}},
	}

func _build_building_defs() -> void:
	building_defs = {
		"camp_core": {"name": "营地核心", "cost": {"wood": 10, "stone": 8, "essence": 2}, "size": Vector2i(2, 2), "max_hp": 300},
		"workbench": {"name": "工作台", "cost": {"wood": 8}, "size": Vector2i(2, 2), "max_hp": 100},
		"storage": {"name": "仓库", "cost": {"wood": 10, "stone": 4}, "size": Vector2i(2, 2), "max_hp": 120},
		"farm_plot": {"name": "农田", "cost": {}, "size": Vector2i(1, 1), "max_hp": -1},
		"wood_wall": {"name": "木墙", "cost": {"wood": 4}, "size": Vector2i(1, 1), "max_hp": 120},
		"wood_gate": {"name": "木门", "cost": {"wood": 6}, "size": Vector2i(1, 1), "max_hp": 100},
		"watchtower": {"name": "简易箭塔", "cost": {"wood": 10, "stone": 6, "essence": 1}, "size": Vector2i(2, 2), "max_hp": 180},
	}

func list_recipes() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for recipe_id in recipes.keys():
		var recipe: Dictionary = recipes[recipe_id].duplicate(true)
		recipe["id"] = recipe_id
		result.append(recipe)
	return result

func list_trades() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for trade_id in trades.keys():
		var trade: Dictionary = trades[trade_id].duplicate(true)
		trade["id"] = trade_id
		result.append(trade)
	return result

func get_recipe(recipe_id: String) -> Dictionary:
	return (recipes.get(recipe_id, {}) as Dictionary).duplicate(true)

func get_building_definition(building_id: String) -> Dictionary:
	return (building_defs.get(building_id, {}) as Dictionary).duplicate(true)

func _has_materials(cost: Dictionary) -> bool:
	var bag := _inventory()
	for key in cost.keys():
		if int(bag.get(key, 0)) < int(cost[key]):
			return false
	return true

func _take_materials(cost: Dictionary) -> void:
	var bag := _inventory()
	for key in cost.keys():
		bag[key] = int(bag.get(key, 0)) - int(cost[key])
	_broadcast_inventory()

func _give_materials(items: Dictionary) -> void:
	var bag := _inventory()
	for key in items.keys():
		bag[key] = int(bag.get(key, 0)) + int(items[key])
	_broadcast_inventory()

func craft(recipe_id: String) -> Dictionary:
	if not _is_authority():
		return {"ok": false, "message": "Host authority required", "recipe": recipe_id}
	var recipe := get_recipe(recipe_id)
	if recipe.is_empty():
		return {"ok": false, "message": "Unknown recipe", "recipe": recipe_id}
	var cost := recipe.get("cost", {}) as Dictionary
	if not _has_materials(cost):
		var denied := {"ok": false, "message": "材料不足", "recipe": recipe_id}
		craft_completed.emit(denied)
		return denied
	_take_materials(cost)
	var output_key := String(recipe.get("output", recipe_id))
	var output_amount := int(recipe.get("amount", 1))
	_give_materials({output_key: output_amount})
	var result := {"ok": true, "recipe": recipe_id, "item": output_key, "amount": output_amount, "message": "制作完成"}
	craft_completed.emit(result)
	return result

func trade(trade_id: String) -> Dictionary:
	if not _is_authority():
		return {"ok": false, "message": "Host authority required", "trade": trade_id}
	var trade_data := (trades.get(trade_id, {}) as Dictionary).duplicate(true)
	if trade_data.is_empty():
		return {"ok": false, "message": "Unknown trade", "trade": trade_id}
	var cost := trade_data.get("cost", {}) as Dictionary
	if not _has_materials(cost):
		var denied := {"ok": false, "message": "材料不足", "trade": trade_id}
		trade_completed.emit(denied)
		return denied
	_take_materials(cost)
	var output := trade_data.get("output", {}) as Dictionary
	_give_materials(output)
	var result := {"ok": true, "trade": trade_id, "output": output.duplicate(true), "message": "交易完成"}
	trade_completed.emit(result)
	return result

func dwarf_dialogue() -> Dictionary:
	return {
		"npc_id": "grin",
		"name": "矮人老铁匠·格林",
		"text": "材料带来了吗？工作台、修墙和换种子都可以找我。",
		"trades": list_trades(),
	}

func snap_to_grid(world_position: Vector2) -> Vector2:
	return Vector2(round(world_position.x / GRID_SIZE) * GRID_SIZE, round(world_position.y / GRID_SIZE) * GRID_SIZE)

func _building_rect(building_id: String, world_position: Vector2) -> Rect2:
	var definition := get_building_definition(building_id)
	var size_cells: Vector2i = definition.get("size", Vector2i.ONE)
	var size := Vector2(size_cells.x * GRID_SIZE, size_cells.y * GRID_SIZE)
	return Rect2(snap_to_grid(world_position), size)

func _rect_overlaps_existing(rect: Rect2) -> bool:
	for building: Dictionary in placed_buildings:
		var other_id := String(building.get("building_id", ""))
		var other_pos := building.get("position", Vector2.ZERO) as Vector2
		if _building_rect(other_id, other_pos).intersects(rect):
			return true
	return false

func validate_building(building_id: String, world_position: Vector2, player_position: Vector2 = Vector2.INF) -> Dictionary:
	if building_id == "watchtower" and watchtower_available.is_valid() and not watchtower_available.call():
		return {"ok": false, "reason": "core_unrepaired", "message": "先修复营地核心以解锁箭塔"}
	var definition := get_building_definition(building_id)
	if definition.is_empty():
		return {"ok": false, "reason": "unknown_building", "message": "未知建筑"}
	var snapped := snap_to_grid(world_position)
	var rect := _building_rect(building_id, snapped)
	if not MAP_BOUNDS.encloses(rect):
		return {"ok": false, "reason": "out_of_bounds", "message": "超出地图边界", "position": snapped, "rect": rect}
	if site_blocker.is_valid():
		var blocked: String = site_blocker.call(rect)
		if not blocked.is_empty():
			return {"ok": false, "message": blocked, "reason": "site_blocked", "rect": rect, "position": snapped}
	if _rect_overlaps_existing(rect):
		return {"ok": false, "reason": "overlap", "message": "与现有建筑重叠", "position": snapped, "rect": rect}
	if player_position != Vector2.INF and rect.has_point(player_position):
		return {"ok": false, "reason": "player_blocked", "message": "不能放在玩家脚下", "position": snapped, "rect": rect}
	var cost := definition.get("cost", {}) as Dictionary
	if not _has_materials(cost):
		return {"ok": false, "reason": "insufficient_materials", "message": "材料不足", "position": snapped, "rect": rect}
	return {"ok": true, "reason": "valid", "message": "可以建造", "position": snapped, "rect": rect, "definition": definition}

func begin_build(building_id: String, world_position: Vector2, player_position: Vector2 = Vector2.INF) -> Dictionary:
	var preview := validate_building(building_id, world_position, player_position)
	preview["building_id"] = building_id
	build_preview = preview
	build_preview_changed.emit(build_preview)
	return preview

func update_build_preview(world_position: Vector2, player_position: Vector2 = Vector2.INF) -> Dictionary:
	if not build_preview.has("building_id"):
		return {}
	return begin_build(String(build_preview.get("building_id", "")), world_position, player_position)

func cancel_build() -> void:
	build_preview.clear()
	build_preview_changed.emit(build_preview)

func confirm_build(player_position: Vector2 = Vector2.INF) -> Dictionary:
	if not build_preview.has("building_id"):
		return {"ok": false, "message": "没有待放置建筑"}
	var building_id := String(build_preview.get("building_id", ""))
	var position := build_preview.get("position", Vector2.ZERO) as Vector2
	var validation := validate_building(building_id, position, player_position)
	if not bool(validation.get("ok", false)):
		build_preview = validation
		build_preview["building_id"] = building_id
		build_preview_changed.emit(build_preview)
		return validation
	cancel_build()
	if not _is_authority():
		_request_placement.rpc_id(1, building_id, position)
		return {"ok": false, "pending": true, "message": "等待房主确认建造"}
	return _place_building(building_id, position)

@rpc("any_peer", "call_remote", "reliable")
func _request_placement(kind: String, at: Vector2) -> void:
	if not multiplayer.is_server() or not at.is_finite():
		return
	var sender := multiplayer.get_remote_sender_id()
	var net := get_node("/root/NetworkManager")
	if not net.players.has(sender) or not net.current_scene_path.ends_with("World.tscn"):
		return
	var checked := validate_building(kind, at, net.players[sender].position)
	if checked.get("ok", false):
		checked = _place_building(kind, checked.position)
	_placement_reply.rpc_id(sender, str(checked.message))

@rpc("authority", "call_remote", "reliable")
func _placement_reply(message: String) -> void:
	build_answer.emit(message)

func _publish_buildings(records: Array[Dictionary]) -> void:
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer and multiplayer.is_server():
		sync_buildings.rpc(records)

@rpc("authority", "call_remote", "reliable")
func sync_buildings(records: Array[Dictionary]) -> void:
	placed_buildings.assign(records.duplicate(true))
	buildings_changed.emit(get_placed_buildings())

func _place_building(building_id: String, position: Vector2) -> Dictionary:
	var definition := get_building_definition(building_id)
	_take_materials(definition.get("cost", {}) as Dictionary)
	var max_hp := int(definition.get("max_hp", 100))
	var building := {
		"id": _next_building_id,
		"building_id": building_id,
		"position": position,
		"hp": max_hp,
		"max_hp": max_hp,
		"open": building_id == "wood_gate" and false,
	}
	_next_building_id += 1
	placed_buildings.append(building)
	building_placed.emit(building.duplicate(true))
	buildings_changed.emit(get_placed_buildings())
	return {"ok": true, "message": "建造完成", "building": building.duplicate(true)}

func get_placed_buildings() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for building: Dictionary in placed_buildings:
		result.append(building.duplicate(true))
	return result

func get_building(building_id: int) -> Dictionary:
	for building: Dictionary in placed_buildings:
		if int(building.get("id", 0)) == building_id:
			return building
	return {}

func repair_building(building_id: int) -> Dictionary:
	if not _is_authority():
		return {"ok": false, "message": "Host authority required"}
	for index in placed_buildings.size():
		var building := placed_buildings[index]
		if int(building.get("id", 0)) != building_id:
			continue
		var current_hp := int(building.get("hp", 0))
		var max_hp := int(building.get("max_hp", current_hp))
		if current_hp >= max_hp:
			return {"ok": false, "message": "建筑无需修理", "building": building.duplicate(true)}
		if not _has_materials({"wood": 1}):
			return {"ok": false, "message": "材料不足", "building": building.duplicate(true)}
		_take_materials({"wood": 1})
		building["hp"] = mini(max_hp, current_hp + 50)
		placed_buildings[index] = building
		building_changed.emit(building.duplicate(true))
		buildings_changed.emit(get_placed_buildings())
		return {"ok": true, "message": "修理完成", "building": building.duplicate(true)}
	return {"ok": false, "message": "建筑不存在"}

func damage_building(building_id: int, amount: int) -> Dictionary:
	if amount <= 0:
		return {"ok": false, "message": "无效伤害"}
	for index in placed_buildings.size():
		var building := placed_buildings[index]
		if int(building.get("id", 0)) != building_id:
			continue
		building["hp"] = maxi(0, int(building.get("hp", 0)) - amount)
		placed_buildings[index] = building
		building_changed.emit(building.duplicate(true))
		buildings_changed.emit(get_placed_buildings())
		return {"ok": true, "building": building.duplicate(true)}
	return {"ok": false, "message": "建筑不存在"}

func toggle_gate(building_id: int) -> Dictionary:
	for index in placed_buildings.size():
		var building := placed_buildings[index]
		if int(building.get("id", 0)) == building_id and String(building.get("building_id", "")) == "wood_gate":
			building["open"] = not bool(building.get("open", false))
			placed_buildings[index] = building
			building_changed.emit(building.duplicate(true))
			buildings_changed.emit(get_placed_buildings())
			return {"ok": true, "open": bool(building["open"]), "building": building.duplicate(true)}
	return {"ok": false, "message": "木门不存在"}

func clear_buildings() -> void:
	placed_buildings.clear()
	build_preview.clear()
	_next_building_id = 1
	buildings_changed.emit(get_placed_buildings())
