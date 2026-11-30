extends Node
class_name FarmSystem

## Standalone P2 farm state machine.
##
## The world scene can own one instance and pass its shared inventory into
## `setup`.  Every mutation returns a result dictionary so the host can route
## the same request through an RPC without putting farm rules in the main loop.

signal plot_changed(index: int, plot: Dictionary)
signal farm_changed(plots: Array[Dictionary])
signal action_feedback(message: String, success: bool)

enum PlotState {
	EMPTY,
	TILLED,
	PLANTED,
	WATERED,
	GROWING,
	MATURE,
}

const STATE_NAMES: Dictionary = {
	PlotState.EMPTY: "empty",
	PlotState.TILLED: "tilled",
	PlotState.PLANTED: "planted",
	PlotState.WATERED: "watered",
	PlotState.GROWING: "growing",
	PlotState.MATURE: "mature",
}

const CROPS: Dictionary = {
	"wheat": {
		"name": "小麦",
		"seed": "wheat_seed",
		"output": "wheat",
		"amount": 3,
		"growth_seconds": 60.0,
	},
	"herb": {
		"name": "草药",
		"seed": "herb_seed",
		"output": "herb",
		"amount": 2,
		"growth_seconds": 90.0,
	},
}

var plots: Array[Dictionary] = []
var inventory: Dictionary = {}
var _clock_seconds: float = 0.0

func _ready() -> void:
	setup(0, inventory)

func setup(plot_count: int = 0, shared_inventory: Dictionary = {}) -> void:
	inventory = shared_inventory
	plots.clear()
	for index in maxi(0, plot_count):
		plots.append(_new_plot(index))
	_broadcast()

func add_plot(position: Vector2, crop_key: String = "wheat") -> int:
	var index := plots.size()
	var plot := _new_plot(index)
	plot["position"] = position
	plot["crop_key"] = crop_key if CROPS.has(crop_key) else "wheat"
	plots.append(plot)
	_broadcast()
	return index

func set_inventory(shared_inventory: Dictionary) -> void:
	inventory = shared_inventory

func _new_plot(index: int) -> Dictionary:
	return {
		"index": index,
		"position": Vector2.ZERO,
		"state": STATE_NAMES[PlotState.EMPTY],
		"status": STATE_NAMES[PlotState.EMPTY],
		"crop_key": "",
		"planted_at": 0.0,
		"watered_at": 0.0,
		"ready_at": 0.0,
		"water_day": -1,
	}

func tick(delta: float, now_seconds: float = -1.0) -> void:
	if now_seconds >= 0.0:
		_clock_seconds = now_seconds
	else:
		_clock_seconds += maxf(0.0, delta)
	var changed := false
	for index in plots.size():
		var plot: Dictionary = plots[index]
		var state := String(plot.get("state", plot.get("status", "empty")))
		if state == "watered":
			plot["state"] = STATE_NAMES[PlotState.GROWING]
			plot["status"] = STATE_NAMES[PlotState.GROWING]
			if _clock_seconds >= float(plot.get("ready_at", 0.0)):
				plot["state"] = STATE_NAMES[PlotState.MATURE]
				plot["status"] = STATE_NAMES[PlotState.MATURE]
			plots[index] = plot
			changed = true
		elif state == "growing" and _clock_seconds >= float(plot.get("ready_at", 0.0)):
			plot["state"] = STATE_NAMES[PlotState.MATURE]
			plot["status"] = STATE_NAMES[PlotState.MATURE]
			plots[index] = plot
			changed = true
	if changed:
		_broadcast()

func interact(index: int, crop_key: String = "wheat", action: String = "auto", now_seconds: float = -1.0) -> Dictionary:
	if now_seconds >= 0.0:
		_clock_seconds = now_seconds
	if index < 0 or index >= plots.size():
		return _fail("无效农田")
	var plot: Dictionary = plots[index]
	var state := String(plot.get("state", plot.get("status", "empty")))
	var requested := action.to_lower()
	if requested == "auto":
		requested = _next_action(state)
	match requested:
		"hoe":
			if state != "empty":
				return _fail("这块地已经开垦")
			if not _spend_stamina(3):
				return _fail("体力不足")
			_set_state(plot, "tilled")
			return _commit(index, plot, "tilled", "已开垦农田")
		"plant":
			if state != "tilled":
				return _fail("需要先开垦农田")
			var crop := _crop(crop_key)
			var seed := String(crop.get("seed", "wheat_seed"))
			if int(inventory.get(seed, 0)) < 1:
				return _fail("缺少%s" % String(crop.get("name", "种子")))
			inventory[seed] = int(inventory.get(seed, 0)) - 1
			_notify_inventory()
			plot["crop_key"] = crop_key if CROPS.has(crop_key) else "wheat"
			_set_state(plot, "planted")
			plot["planted_at"] = _clock_seconds
			return _commit(index, plot, "planted", "已播种%s" % String(crop.get("name", "作物")))
		"water":
			if state != "planted":
				return _fail("需要先播种")
			_set_state(plot, "watered")
			plot["watered_at"] = _clock_seconds
			var watered_crop := _crop(String(plot.get("crop_key", "wheat")))
			plot["ready_at"] = _clock_seconds + float(watered_crop.get("growth_seconds", 60.0))
			return _commit(index, plot, "watered", "已浇水")
		"harvest":
			if state == "growing" and _clock_seconds >= float(plot.get("ready_at", 0.0)):
				_set_state(plot, "mature")
				state = "mature"
			if state != "mature":
				return _fail("作物还未成熟")
			var ready_crop := _crop(String(plot.get("crop_key", "wheat")))
			var output := String(ready_crop.get("output", "wheat"))
			var amount := int(ready_crop.get("amount", 1))
			inventory[output] = int(inventory.get(output, 0)) + amount
			var seed_key := String(ready_crop.get("seed", "wheat_seed"))
			inventory[seed_key] = int(inventory.get(seed_key, 0)) + 1
			_notify_inventory()
			plot = _new_plot(index)
			var result := _commit(index, plot, "harvested", "收获%s ×%d" % [String(ready_crop.get("name", "作物")), amount])
			result["item"] = output
			result["amount"] = amount
			result["seed"] = seed_key
			if is_inside_tree():
				get_tree().call_group("frontier_quest_trackers", "record", "harvest", output)
			return result
		_:
			return _fail("未知农田操作")

func _next_action(state: String) -> String:
	match state:
		"empty": return "hoe"
		"tilled": return "plant"
		"planted": return "water"
		"mature": return "harvest"
		"growing": return "harvest"
		_: return "water"

func _spend_stamina(amount: int) -> bool:
	var survival := get_node_or_null("/root/SurvivalSystem")
	if survival == null:
		return true
	return bool(survival.call("spend_stamina", amount))

func _notify_inventory() -> void:
	var survival := get_node_or_null("/root/SurvivalSystem")
	if survival != null and survival.has_signal("inventory_changed"):
		survival.inventory_changed.emit(survival.inventory_snapshot())

func _set_state(plot: Dictionary, state: String) -> void:
	plot["state"] = state
	plot["status"] = state

func _crop(crop_key: String) -> Dictionary:
	return (CROPS.get(crop_key, CROPS["wheat"]) as Dictionary).duplicate(true)

func get_plot(index: int) -> Dictionary:
	if index < 0 or index >= plots.size():
		return {}
	return plots[index].duplicate(true)

func get_plots() -> Array[Dictionary]:
	var snapshot: Array[Dictionary] = []
	for plot: Dictionary in plots:
		snapshot.append(plot.duplicate(true))
	return snapshot

func _commit(index: int, plot: Dictionary, action: String, message: String) -> Dictionary:
	plots[index] = plot
	plot_changed.emit(index, plot.duplicate(true))
	_broadcast()
	action_feedback.emit(message, true)
	return {"ok": true, "action": action, "index": index, "plot": plot.duplicate(true), "message": message}

func _fail(message: String) -> Dictionary:
	action_feedback.emit(message, false)
	return {"ok": false, "message": message}

func _broadcast() -> void:
	farm_changed.emit(get_plots())
