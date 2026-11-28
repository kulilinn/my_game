extends SceneTree

const Director = preload("res://scenes/world/RaidDirector.gd")
const Quests = preload("res://scenes/world/QuestTracker.gd")
const Tower = preload("res://scenes/world/Watchtower.tscn")

class DummyEnemy extends Node2D:
	signal died
	var damage := 0
	func take_hit(amount: int) -> void:
		damage += amount

var director := Director.new()
var enemies: Array[DummyEnemy] = []
var spawns: Array[Dictionary] = []
var rewards: Array[Dictionary] = []
var victories := 0
var retries := 0
var repaired := false
var errors: Array[String] = []
var markers: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, description: String) -> void:
	if not ok:
		errors.append(description)
		printerr("FAIL ", description)

func _spawn(kind: String, location: Vector2, raid: bool, route: PackedVector2Array) -> Node2D:
	var enemy := DummyEnemy.new()
	root.add_child(enemy)
	enemy.position = location
	enemies.append(enemy)
	spawns.append({"kind": kind, "location": location, "raid": raid, "route": route})
	return enemy

func _wave(night: int, expected: Dictionary, entrances: Array) -> void:
	enemies.clear()
	spawns.clear()
	_check(director.start_night(night), "start night %d" % night)
	_check(not director.start_night(night), "duplicate start")
	director._physics_process(0.01)
	_check(spawns.size() == 1, "staggered wave")
	director._physics_process(25.0)
	var counts := {}
	var used := []
	for event: Dictionary in spawns:
		counts[event.kind] = int(counts.get(event.kind, 0)) + 1
		var entrance: String = ""
		for key: String in markers:
			if event.location == markers[key].position:
				entrance = key
		if not used.has(entrance):
			used.append(entrance)
		_check(event.raid, "all spawned enemies join raid")
		if entrance == "C":
			var bridge: Vector2 = markers.BridgeWaypoint.position
			var expected_route := PackedVector2Array([Vector2(bridge.x, event.location.y), bridge, Vector2(bridge.x, markers.A.position.y)])
			_check(event.route == expected_route, "south bridge and east road")
		else:
			_check(event.route.is_empty(), "direct north/east approach")
	_check(counts == expected and used == entrances, "night %d composition and entrances" % night)
	_check(director.remaining == enemies.size(), "uncleared wave count")
	for enemy in enemies:
		enemy.died.emit()
		enemy.queue_free()
	director._physics_process(0.01)
	_check(not director.active, "end of wave")

func _run() -> void:
	root.add_child(director)
	director.set_physics_process(false)
	# Different coordinates from the map catch hardcoded bridge paths.
	var locations := {"A": Vector2(800, 300), "B": Vector2(150, 20),
		"C": Vector2(750, 900), "BridgeWaypoint": Vector2(500, 720)}
	for key: String in locations:
		var marker := Marker2D.new()
		marker.position = locations[key]
		root.add_child(marker)
		markers[key] = marker
	director.setup(_spawn, markers, func() -> bool: return repaired)
	director.reward_granted.connect(func(items: Dictionary): rewards.append(items))
	director.victory.connect(func(): victories += 1)
	director.attempt_failed.connect(func(_reason: String): retries += 1)
	_check(not director.start_night(2), "protect wave order")
	_check(director.start_night(1), "start first attempt")
	director._physics_process(0.01)
	director.fail("核心被毁")
	_check(retries == 1 and director.cleared_nights == 0 and rewards.is_empty(), "failed raid pays nothing")
	_wave(1, {"skeleton": 3, "orc_scout": 1}, ["A"])
	_wave(2, {"skeleton": 4, "orc_scout": 3}, ["A", "B"])
	var final_army := {"skeleton": 4, "orc_scout": 3, "demon_elite": 1}
	_wave(3, final_army, ["A", "B", "C"])
	_check(retries == 2 and victories == 0 and director.cleared_nights == 2, "unrepaired core retries third night")
	repaired = true
	_wave(3, final_army, ["A", "B", "C"])
	_check(victories == 1 and not director.start_night(3), "victory once")
	_check(rewards == [{"wood": 6, "ore": 2}, {"wood": 6, "ore": 2}], "first and second dawn rewards once")
	_test_quests()
	_test_tower()
	print("P5 module checks: ", "PASS" if errors.is_empty() else "FAIL")
	quit(0 if errors.is_empty() else 1)

func _test_quests() -> void:
	var quests := Quests.new()
	var gifts: Array = []
	quests.reward_granted.connect(func(items: Dictionary): gifts.append(items))
	quests.record("harvest", "wheat")
	var actions := ["craft/wood_club", "talk/dwarf", "craft/stone_axe", "craft/stone_pickaxe", "build/workbench",
		"craft/fishing_rod", "catch/fish", "eat/cooked_fish", "collect/essence", "collect/essence",
		"repair/camp_core", "kill/wild_boar", "craft/heal_potion", "craft/short_sword", "build/storage",
		"build/wood_wall", "build/wood_gate", "build/watchtower", "night/1", "night/2", "night/3"]
	for action: String in actions:
		var parts := action.split("/")
		quests.record(parts[0], parts[1])
	_check(quests.stage == 5 and quests.summary().contains("1/4"), "incomplete defense objective")
	quests.record("build", "wood_wall", 3)
	_check(quests.stage == 8 and not quests.summary().is_empty(), "all eight stages, credit earlier actions")
	_check(gifts == [{"wheat_seed": 3, "herb_seed": 2}], "seed reward once")
	quests.free()

func _test_tower() -> void:
	var tower := Tower.instantiate()
	root.add_child(tower)
	var targets: Array[DummyEnemy] = []
	for distance: float in [219.0, 80.0, 221.0]:
		var enemy := DummyEnemy.new()
		root.add_child(enemy)
		enemy.position = Vector2(distance, 0)
		enemy.add_to_group("frontier_enemies")
		targets.append(enemy)
	tower._physics_process(0.01)
	_check(tower.get_child_count() == 1, "arrow spawned")
	tower.get_child(0)._physics_process(1.0)
	_check(targets[1].damage == 12 and targets[0].damage == 0, "nearest target takes 12 damage")
	tower._physics_process(1.19)
	_check(tower.get_child_count() == 1, "1.2 sec cooldown")
	tower._physics_process(0.02)
	_check(tower.get_child_count() == 2, "tower fires again")
	targets[0].position.x = 225.0
	targets[1].position.x = 224.0
	tower._physics_process(2.0)
	_check(tower.get_child_count() == 2, "no enemy in 220 range")
