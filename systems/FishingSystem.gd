extends Node
class_name FishingSystem

## Minimal timing-based fishing interaction for the river fishing spots.
## Call `interact` on E presses and `tick` from the owning world node.

signal fishing_state_changed(state: String, message: String)
signal catch_completed(item: String, amount: int)

enum State { IDLE, WAITING, BITE }

var state: int = State.IDLE
var inventory: Dictionary = {}
var stamina: int = 100
var max_stamina: int = 100
var bite_at: float = 0.0
var bite_deadline: float = 0.0
var _clock_seconds: float = 0.0
var _rng := RandomNumberGenerator.new()

@export var required_tool: String = "fishing_rod"
@export var min_wait_seconds: float = 2.0
@export var max_wait_seconds: float = 4.0
@export var bite_window_seconds: float = 2.0
@export var cast_stamina_cost: int = 5

func _ready() -> void:
	_rng.randomize()

func setup(shared_inventory: Dictionary, current_stamina: int = 100, stamina_limit: int = 100) -> void:
	inventory = shared_inventory
	stamina = current_stamina
	max_stamina = maxi(1, stamina_limit)

func set_stamina(current_stamina: int, stamina_limit: int = -1) -> void:
	stamina = clampi(current_stamina, 0, max_stamina)
	if stamina_limit > 0:
		max_stamina = stamina_limit

func tick(delta: float, now_seconds: float = -1.0) -> void:
	if now_seconds >= 0.0:
		_clock_seconds = now_seconds
	else:
		_clock_seconds += maxf(0.0, delta)
	if state == State.WAITING and _clock_seconds >= bite_at:
		state = State.BITE
		bite_deadline = _clock_seconds + bite_window_seconds
		fishing_state_changed.emit("bite", "咬钩了！再按 E 收杆")
	elif state == State.BITE and _clock_seconds > bite_deadline:
		_fail_cast("错过咬钩，鱼跑了")

func interact(now_seconds: float = -1.0) -> Dictionary:
	if now_seconds >= 0.0:
		_clock_seconds = now_seconds
	match state:
		State.IDLE:
			return cast()
		State.WAITING:
			return {"ok": false, "state": "waiting", "message": "鱼线正在等待咬钩"}
		State.BITE:
			if _clock_seconds > bite_deadline:
				_fail_cast("错过咬钩，鱼跑了")
				return {"ok": false, "state": "missed", "message": "错过咬钩，鱼跑了"}
			if stamina < cast_stamina_cost:
				return {"ok": false, "state": "bite", "message": "体力不足"}
			stamina -= cast_stamina_cost
			inventory["fish"] = int(inventory.get("fish", 0)) + 1
			_notify_inventory()
			state = State.IDLE
			fishing_state_changed.emit("caught", "钓到生鱼 ×1")
			catch_completed.emit("fish", 1)
			if is_inside_tree():
				get_tree().call_group("frontier_quest_trackers", "record", "catch", "fish")
			return {"ok": true, "state": "caught", "item": "fish", "amount": 1, "stamina": stamina}
	return {"ok": false, "message": "未知钓鱼状态"}

func cast(now_seconds: float = -1.0) -> Dictionary:
	if now_seconds >= 0.0:
		_clock_seconds = now_seconds
	if state != State.IDLE:
		return {"ok": false, "message": "鱼竿正在使用"}
	if int(inventory.get(required_tool, 0)) <= 0:
		return {"ok": false, "message": "需要鱼竿"}
	if stamina < cast_stamina_cost:
		return {"ok": false, "message": "体力不足"}
	state = State.WAITING
	bite_at = _clock_seconds + _rng.randf_range(min_wait_seconds, max_wait_seconds)
	fishing_state_changed.emit("waiting", "已抛竿，等待咬钩")
	return {"ok": true, "state": "waiting", "bite_at": bite_at, "message": "已抛竿，等待咬钩"}

func cancel() -> void:
	state = State.IDLE
	bite_at = 0.0
	bite_deadline = 0.0
	fishing_state_changed.emit("idle", "收起鱼竿")

func _fail_cast(message: String) -> void:
	state = State.IDLE
	bite_at = 0.0
	bite_deadline = 0.0
	stamina = maxi(0, stamina - 1)
	fishing_state_changed.emit("missed", message)

func _notify_inventory() -> void:
	var survival := get_node_or_null("/root/SurvivalSystem")
	if survival != null and survival.has_signal("inventory_changed"):
		survival.inventory_changed.emit(survival.inventory_snapshot())
