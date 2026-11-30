extends Node

signal changed
signal night_cleared(night: int)
signal attempt_failed(reason: String)
signal reward_granted(items: Dictionary)
signal victory

# Seconds after the alarm, entrance marker, enemy type.
const WAVES := [
	[[0, "A", "skeleton"], [2, "A", "skeleton"], [6, "A", "orc_scout"], [9, "A", "skeleton"]],
	[[0, "A", "skeleton"], [2, "B", "skeleton"], [5, "A", "orc_scout"], [8, "B", "orc_scout"],
	 [12, "A", "skeleton"], [14, "B", "skeleton"], [18, "A", "orc_scout"]],
	[[0, "A", "skeleton"], [2, "B", "skeleton"], [5, "A", "orc_scout"], [7, "B", "orc_scout"],
	 [11, "A", "skeleton"], [13, "B", "skeleton"], [16, "C", "orc_scout"], [20, "C", "demon_elite"]],
]

var active := false
var wave_night := 0
var cleared_nights := 0
var remaining: int:
	get:
		return WAVES[wave_night - 1].size() - _next + _enemies.size() if active else 0

var _markers: Dictionary
var _spawner: Callable
var _core_ready: Callable
var _elapsed := 0.0
var _next := 0
var _enemies: Dictionary = {}

func setup(spawn_enemy: Callable, markers: Dictionary, core_ready: Callable = Callable()) -> void:
	_spawner = spawn_enemy
	_markers = markers
	_core_ready = core_ready

func start_night(night: int) -> bool:
	if active or night != cleared_nights + 1 or night > WAVES.size() or not _spawner.is_valid():
		return false
	for entry: Array in WAVES[night - 1]:
		if not _markers.get(entry[1]) is Node2D:
			return false
	if night == 3 and not _markers.get("BridgeWaypoint") is Node2D:
		return false
	wave_night = night
	_elapsed = 0.0
	_next = 0
	active = true
	changed.emit()
	return true

func _physics_process(delta: float) -> void:
	if not active:
		return
	_elapsed += delta
	var wave: Array = WAVES[wave_night - 1]
	while _next < wave.size() and float(wave[_next][0]) <= _elapsed:
		var entry: Array = wave[_next]
		_next += 1
		var entrance: String = entry[1]
		var marker: Node2D = _markers[entrance]
		var route := PackedVector2Array()
		if entrance == "C":
			var bridge: Vector2 = _markers["BridgeWaypoint"].global_position
			var main_road: Vector2 = _markers["A"].global_position
			route.append(Vector2(bridge.x, marker.global_position.y))
			route.append(bridge)
			route.append(Vector2(bridge.x, main_road.y))
		var enemy := _spawner.call(entry[2], marker.global_position, true, route) as Node2D
		if not is_instance_valid(enemy) or not enemy.has_signal("died"):
			if is_instance_valid(enemy):
				enemy.queue_free()
			fail("敌军集结中断，请重试本夜")
			return
		var id := enemy.get_instance_id()
		_enemies[id] = true
		enemy.connect("died", _enemy_defeated.bind(id), CONNECT_ONE_SHOT)
		enemy.tree_exiting.connect(_enemy_despawned.bind(id), CONNECT_ONE_SHOT)
		changed.emit()
	if _next == wave.size() and _enemies.is_empty():
		_finish_night()

func _enemy_defeated(id: int) -> void:
	if active and _enemies.erase(id):
		changed.emit()

func _enemy_despawned(id: int) -> void:
	if active and _enemies.has(id):
		# A scene unload must not award a clear. Defer to let teardown finish first.
		call_deferred("_fail_missing_enemy", id)

func _fail_missing_enemy(id: int) -> void:
	if is_inside_tree() and active and _enemies.has(id):
		fail("敌军失去踪迹，返回清晨重新布防")

func _finish_night() -> void:
	if wave_night == 3 and (not _core_ready.is_valid() or not bool(_core_ready.call())):
		fail("修复营地核心后，再守住第三夜即可完成前哨重建")
		return
	active = false
	cleared_nights = wave_night
	if wave_night < 3:
		reward_granted.emit({"wood": 6, "ore": 2})
	changed.emit()
	night_cleared.emit(wave_night)
	if cleared_nights == 3:
		victory.emit()

func fail(reason: String) -> void:
	active = false
	for id: int in _enemies:
		var enemy := instance_from_id(id) as Node2D
		if is_instance_valid(enemy):
			enemy.queue_free()
	_enemies.clear()
	changed.emit()
	attempt_failed.emit(reason)
