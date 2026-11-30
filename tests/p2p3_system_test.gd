extends SceneTree

## Headless regression for the P2/P3 mutation APIs.

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr("FAIL ", message)

func _run() -> void:
	var survival := root.get_node("/root/SurvivalSystem")
	var production := root.get_node("/root/ProductionSystem")
	survival.inventory.clear()
	survival.add_item("wood", 40)
	survival.add_item("stone", 20)
	survival.add_item("pelt", 1)
	survival.add_item("wheat_seed", 1)
	survival.add_item("fishing_rod", 1)

	var farm := FarmSystem.new()
	root.add_child(farm)
	farm.setup(1, survival.inventory)
	_check(farm.interact(0, "wheat", "hoe").get("ok", false), "hoe")
	_check(farm.interact(0, "wheat", "plant").get("ok", false), "plant")
	_check(farm.interact(0, "wheat", "water").get("ok", false), "water")
	farm.tick(0.0, 60.0)
	_check(farm.get_plot(0).get("state", "") == "mature", "mature")
	_check(farm.interact(0, "wheat", "harvest", 60.0).get("ok", false), "harvest")
	_check(int(survival.inventory.get("wheat", 0)) == 3, "wheat output")

	var fishing := FishingSystem.new()
	root.add_child(fishing)
	fishing.min_wait_seconds = 0.0
	fishing.max_wait_seconds = 0.0
	fishing.setup(survival.inventory, 100, 100)
	_check(fishing.cast(0.0).get("ok", false), "cast")
	fishing.tick(0.0, 0.0)
	_check(fishing.state == FishingSystem.State.BITE, "bite")
	_check(fishing.interact(0.0).get("ok", false), "catch")
	_check(int(survival.inventory.get("fish", 0)) == 1, "fish output")
	fishing.min_wait_seconds = 2.0
	fishing.max_wait_seconds = 2.0
	fishing.cast(10.0)
	var late_reel := fishing.interact(15.0)
	_check(late_reel.get("state") == "missed" and fishing.state == FishingSystem.State.IDLE, "a late frame cannot reopen an expired bite window")
	fishing.tick(0.0, 16.0)
	_check(fishing.stamina == 94 and int(survival.inventory.fish) == 1, "expired cast charges one stamina and gives no fish")

	production.clear_buildings()
	_check(production.craft("wood_club").get("ok", false), "craft club")
	_check(production.craft("cooked_fish").get("ok", false), "cook fish")
	survival.health = 50
	survival.stamina = 20
	_check(survival.consume_food("cooked_fish").get("ok", false), "eat cooked fish")
	var preview: Dictionary = production.begin_build("wood_wall", Vector2(64, 64), Vector2.ZERO)
	_check(preview.get("ok", false), "valid build preview")
	var built: Dictionary = production.confirm_build(Vector2.ZERO)
	_check(built.get("ok", false), "place wall")
	var building_id := int(built.get("building", {}).get("id", -1))
	production.damage_building(building_id, 50)
	_check(production.repair_building(building_id).get("ok", false), "repair wall")
	var gate_preview: Dictionary = production.begin_build("wood_gate", Vector2(128, 64), Vector2.ZERO)
	_check(gate_preview.get("ok", false), "gate preview")
	var gate: Dictionary = production.confirm_build(Vector2.ZERO)
	_check(gate.get("ok", false), "place gate")
	_check(production.toggle_gate(int(gate.get("building", {}).get("id", -1))).get("ok", false), "toggle gate")
	production.clear_buildings()
	farm.queue_free()
	fishing.queue_free()
	print("P2/P3 system checks: ", "PASS" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)
