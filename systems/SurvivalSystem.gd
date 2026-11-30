extends Node

## P2 survival state. The host can use this as the single mutation boundary for
## resource collection, stamina/health and inventory changes.

signal inventory_changed(items: Dictionary)
signal quickbar_changed(slots: Array[String], selected_index: int)
signal stamina_changed(current: int, maximum: int)
signal health_changed(current: int, maximum: int)
signal action_feedback(message: String, success: bool)
signal gathering_hit
signal food_eaten(item_id: String)

const DEFAULT_MAX_HEALTH: int = 100
const DEFAULT_MAX_STAMINA: int = 100
const QUICKBAR_SIZE: int = 8

var max_health: int = DEFAULT_MAX_HEALTH
var health: int = DEFAULT_MAX_HEALTH
var max_stamina: int = DEFAULT_MAX_STAMINA
var stamina: int = DEFAULT_MAX_STAMINA
var inventory: Dictionary = {}
var quickbar: Array[String] = []
var selected_quickbar_index: int = 0
var item_catalog: Dictionary = {}

const RESOURCE_RULES: Dictionary = {
	"tree": {"item": "wood", "amount": 3, "stamina": 4, "hits": 3},
	"stone": {"item": "stone", "amount": 3, "stamina": 4, "hits": 3},
	"ore": {"item": "ore", "amount": 2, "stamina": 5, "hits": 4},
	"herb": {"item": "herb", "amount": 1, "stamina": 1, "hits": 1},
}

func _ready() -> void:
	_build_catalog()
	_bind_shared_inventory()
	_reset_quickbar()

func _build_catalog() -> void:
	item_catalog.clear()
	_register_item("wood", "木材", "resource")
	_register_item("stone", "石材", "resource")
	_register_item("ore", "矿石", "resource")
	_register_item("fish", "生鱼", "food")
	_register_item("meat", "生肉", "food")
	_register_item("pelt", "兽皮", "resource")
	_register_item("essence", "魔法精华", "resource")
	_register_item("wheat", "小麦", "food")
	_register_item("herb", "草药", "food", 0, 15)
	_register_item("wheat_seed", "小麦种子", "seed")
	_register_item("herb_seed", "草药种子", "seed")
	_register_item("cooked_fish", "烤鱼", "food", 40, 15)
	_register_item("cooked_meat", "烤肉", "food", 50, 25)
	_register_item("bread", "麦面包", "food", 80, 20)
	_register_item("heal_potion", "止血药水", "consumable", 0, 50)
	_register_item("wood_club", "木棒", "weapon")
	_register_item("stone_axe", "石斧", "tool")
	_register_item("stone_pickaxe", "石镐", "tool")
	_register_item("hoe", "木锄", "tool")
	_register_item("fishing_rod", "鱼竿", "tool")
	_register_item("short_sword", "铁短剑", "weapon")

func _register_item(
		item_id: String,
		label: String,
		category: String,
		stamina_restore: int = 0,
		health_restore: int = 0
	) -> void:
	item_catalog[item_id] = ItemData.new(
		item_id,
		label,
		category,
		99,
		stamina_restore > 0 or health_restore > 0,
		health_restore,
		stamina_restore,
		""
	)

func _bind_shared_inventory() -> void:
	var state := get_node_or_null("/root/GameState")
	if state != null:
		var shared := state.get("inventory") as Dictionary
		if shared != null:
			inventory = shared
		if state.has_signal("inventory_changed") and not state.inventory_changed.is_connected(_on_shared_inventory_changed):
			state.inventory_changed.connect(_on_shared_inventory_changed)
	for item_id: String in item_catalog.keys():
		if not inventory.has(item_id):
			inventory[item_id] = 0
	_emit_inventory()

func _on_shared_inventory_changed(items: Dictionary) -> void:
	inventory = items
	_emit_inventory()

func _reset_quickbar() -> void:
	quickbar = ["wood_club", "stone_axe", "stone_pickaxe", "hoe", "fishing_rod", "heal_potion", "cooked_fish", "bread"]
	selected_quickbar_index = 0
	_emit_quickbar()

func start_new_run() -> void:
	inventory.clear()
	_emit_inventory()
	_reset_quickbar()
	reset_day()

func reset_day() -> void:
	stamina = max_stamina
	health = max_health
	_emit_stamina()
	_emit_health()

func spend_stamina(amount: int) -> bool:
	var cost := maxi(0, amount)
	if stamina < cost:
		action_feedback.emit("体力不足", false)
		return false
	stamina -= cost
	_emit_stamina()
	return true

func set_stamina(current: int) -> void:
	stamina = clampi(current, 0, max_stamina)
	_emit_stamina()

func restore_stamina(amount: int) -> int:
	var before := stamina
	stamina = mini(max_stamina, stamina + maxi(0, amount))
	_emit_stamina()
	return stamina - before

func apply_damage(amount: int) -> int:
	var before := health
	health = maxi(0, health - maxi(0, amount))
	_emit_health()
	return before - health

func heal(amount: int) -> int:
	var before := health
	health = mini(max_health, health + maxi(0, amount))
	_emit_health()
	return health - before

func collect_resource(resource_kind: String, hits: int = 1, consume_stamina: bool = true) -> Dictionary:
	var rule: Dictionary = RESOURCE_RULES.get(resource_kind, {})
	if rule.is_empty():
		return _fail("未知资源节点")
	var required_hits := maxi(1, int(rule.get("hits", 1)))
	var stamina_cost := int(rule.get("stamina", 1))
	if consume_stamina and not spend_stamina(stamina_cost):
		return _fail("体力不足")
	gathering_hit.emit()
	if hits < required_hits:
		return {"ok": true, "completed": false, "hits_left": required_hits - hits, "item": String(rule.get("item", "")), "stamina": stamina_cost}
	var item_id := String(rule.get("item", ""))
	var amount := int(rule.get("amount", 1))
	add_item(item_id, amount)
	return {"ok": true, "completed": true, "item": item_id, "amount": amount, "stamina": stamina_cost}

func collect_once(resource_kind: String) -> Dictionary:
	var rule: Dictionary = RESOURCE_RULES.get(resource_kind, {})
	if rule.is_empty():
		return _fail("未知资源节点")
	if not spend_stamina(int(rule.get("stamina", 1))):
		return _fail("体力不足")
	var item_id := String(rule.get("item", ""))
	var amount := int(rule.get("amount", 1))
	add_item(item_id, amount)
	return {"ok": true, "completed": true, "item": item_id, "amount": amount}

func add_item(item_id: String, amount: int = 1) -> int:
	if amount <= 0:
		return 0
	if not item_catalog.has(item_id):
		_register_item(item_id, item_id, "resource")
	inventory[item_id] = int(inventory.get(item_id, 0)) + amount
	_emit_inventory()
	return int(inventory[item_id])

func remove_item(item_id: String, amount: int = 1) -> bool:
	var count := int(inventory.get(item_id, 0))
	if amount <= 0 or count < amount:
		return false
	inventory[item_id] = count - amount
	_emit_inventory()
	return true

func has_items(costs: Dictionary) -> bool:
	for item_id: String in costs.keys():
		if int(inventory.get(item_id, 0)) < int(costs[item_id]):
			return false
	return true

func consume_food(item_id: String) -> Dictionary:
	var item := item_catalog.get(item_id) as ItemData
	if item == null or not item.is_consumable:
		return _fail("这个物品不能直接食用")
	if int(inventory.get(item_id, 0)) <= 0:
		return _fail("背包中没有%s" % item_name(item_id))
	if multiplayer.multiplayer_peer != null and not multiplayer.is_server():
		_request_food.rpc_id(1, item_id)
		return {"ok": true, "pending": true, "message": "正在使用%s" % item.display_name}
	if not _take_food(item_id):
		return _fail("物品数量不足")
	return _apply_food(item)

func _take_food(item_id: String) -> bool:
	if not remove_item(item_id):
		return false
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		get_node("/root/GameState")._broadcast_inventory()
	return true

@rpc("any_peer", "reliable")
func _request_food(item_id: String) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or not get_node("/root/NetworkManager").players.has(sender):
		return
	var item := item_catalog.get(item_id) as ItemData
	var accepted := item != null and item.is_consumable and _take_food(item_id)
	_food_result.rpc_id(sender, item_id, accepted)

@rpc("authority", "reliable")
func _food_result(item_id: String, accepted: bool) -> void:
	if accepted:
		_apply_food(item_catalog[item_id])
	else:
		_fail("物品已用完")

func _apply_food(item: ItemData) -> Dictionary:
	var restored_stamina := restore_stamina(item.stamina_restore)
	var restored_health := heal(item.health_restore)
	food_eaten.emit(item.item_id)
	action_feedback.emit("使用%s · 生命 +%d，体力 +%d" % [item.display_name, restored_health, restored_stamina], true)
	return {"ok": true, "item": item.item_id, "stamina": restored_stamina, "health": restored_health}

func equip_from_inventory(item_id: String) -> bool:
	var item := item_catalog.get(item_id) as ItemData
	if item == null or not item.is_equipment() or int(inventory.get(item_id, 0)) <= 0:
		return false
	var index := quickbar.find(item_id)
	if index == -1:
		if item.category != "weapon":
			return false
		# The club and its forged upgrade share the same weapon shortcut.
		index = 0
		quickbar[index] = item_id
	return select_quickbar(index)

func set_quickbar_slot(index: int, item_id: String) -> bool:
	if index < 0 or index >= QUICKBAR_SIZE:
		return false
	if not item_id.is_empty() and not item_catalog.has(item_id):
		return false
	while quickbar.size() < QUICKBAR_SIZE:
		quickbar.append("")
	quickbar[index] = item_id
	_emit_quickbar()
	return true

func select_quickbar(index: int) -> bool:
	if index < 0 or index >= QUICKBAR_SIZE:
		return false
	selected_quickbar_index = index
	_emit_quickbar()
	return true

func cycle_quickbar(direction: int = 1) -> int:
	var step := 1 if direction >= 0 else -1
	selected_quickbar_index = posmod(selected_quickbar_index + step, QUICKBAR_SIZE)
	_emit_quickbar()
	return selected_quickbar_index

func selected_item() -> String:
	if selected_quickbar_index < 0 or selected_quickbar_index >= quickbar.size():
		return ""
	return quickbar[selected_quickbar_index]

func item_name(item_id: String) -> String:
	var data: ItemData = item_catalog.get(item_id) as ItemData
	return item_id if data == null else data.display_name

func inventory_snapshot() -> Dictionary:
	return inventory.duplicate(true)

func _fail(message: String) -> Dictionary:
	action_feedback.emit(message, false)
	return {"ok": false, "message": message}

func _emit_inventory() -> void:
	inventory_changed.emit(inventory_snapshot())

func _emit_quickbar() -> void:
	quickbar_changed.emit(quickbar.duplicate(), selected_quickbar_index)

func _emit_stamina() -> void:
	stamina_changed.emit(stamina, max_stamina)

func _emit_health() -> void:
	health_changed.emit(health, max_health)
