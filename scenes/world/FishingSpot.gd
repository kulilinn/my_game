extends Node2D

## E-key adapter for the timing-based FishingSystem.

var fishing_system: Node
var survival_system: Node
var spot_name: String = "钓点"

func setup(system: Node, survival: Node, label: String) -> void:
	fishing_system = system
	survival_system = survival
	spot_name = label
	add_to_group("interactable")
	queue_redraw()

func get_interaction_prompt(_player: Node) -> String:
	if fishing_system == null:
		return "钓鱼系统未就绪"
	match int(fishing_system.get("state")):
		0: return "按 E 抛竿（%s）" % spot_name
		1: return "等待咬钩"
		2: return "按 E 收杆"
		_: return "按 E 钓鱼"

func interact(_player: Node = null) -> Dictionary:
	if fishing_system == null or survival_system == null:
		return {"ok": false, "message": "钓鱼系统未就绪"}
	fishing_system.set_stamina(int(survival_system.get("stamina")), int(survival_system.get("max_stamina")))
	var result: Dictionary = fishing_system.interact()
	survival_system.call("set_stamina", int(fishing_system.get("stamina")))
	return result

func _draw() -> void:
	draw_circle(Vector2.ZERO, 12.0, Color("6ea6c4"))
	draw_arc(Vector2.ZERO, 12.0, 0.0, TAU, 24, Color("c6edf2"), 2.0)
	draw_line(Vector2(-5, -4), Vector2(7, 6), Color("f0d39b"), 2.0)
