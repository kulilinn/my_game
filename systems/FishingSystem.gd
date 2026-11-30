extends Node
class_name FishingSystem

## Timing and settlement for one angler. The world binds the cast to a bank
## and presents state changes to the players.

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
	if stamina_limit > 0:
		max_stamina = stamina_limit
	stamina = clampi(current_stamina, 0, max_stamina)

func tick(delta: float, now_seconds: float = -1.0) -> void:
	if now_seconds >= 0.0:
		_clock_seconds = now_seconds
	else:
		_clock_seconds += maxf(0.0, delta)
	if state != State.IDLE and _clock_seconds > bite_deadline:
		_fail_cast("错过咬钩，鱼跑了 · 体力 −1")
	elif state == State.WAITING and _clock_seconds >= bite_at:
		state = State.BITE
		fishing_state_changed.emit("bite", "咬钩！按 E 或空格收杆")

func interact(now_seconds: float = -1.0) -> Dictionary:
	if now_seconds >= 0.0:
		var was_active := state != State.IDLE
		tick(0.0, now_seconds)
		if was_active and state == State.IDLE:
			return {"ok": false, "state": "missed", "message": "错过咬钩，鱼跑了"}
	match state:
		State.IDLE:
			return cast()
		State.WAITING:
			return {"ok": false, "state": "waiting", "message": "鱼线正在等待咬钩"}
		State.BITE:
			if stamina < cast_stamina_cost:
				cancel("体力不足，已收线")
				return {"ok": false, "state": "idle", "message": "体力不足，已收线"}
			state = State.IDLE
			stamina -= cast_stamina_cost
			inventory["fish"] = int(inventory.get("fish", 0)) + 1
			var message := "钓到生鱼 ×1　·　背包共 %d 条，可在营火烤食" % inventory.fish
			fishing_state_changed.emit("caught", message)
			catch_completed.emit("fish", 1)
			return {"ok": true, "state": "caught", "item": "fish", "amount": 1, "message": message}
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
	bite_deadline = bite_at + bite_window_seconds
	fishing_state_changed.emit("waiting", "已抛竿")
	return {"ok": true, "state": "waiting", "bite_at": bite_at, "message": "已抛竿，等待咬钩"}

func cancel(message := "已收线") -> void:
	if state == State.IDLE:
		return
	state = State.IDLE
	bite_at = 0.0
	bite_deadline = 0.0
	fishing_state_changed.emit("idle", message)

func _fail_cast(message: String) -> void:
	state = State.IDLE
	bite_at = 0.0
	bite_deadline = 0.0
	stamina = maxi(0, stamina - 1)
	fishing_state_changed.emit("missed", message)
