extends Node2D

## E-key adapter for one FarmSystem plot.

var farm_system: Node
var plot_index: int = -1
var crop_key: String = "wheat"

func setup(system: Node, index: int, crop: String = "wheat") -> void:
	farm_system = system
	plot_index = index
	crop_key = crop
	add_to_group("interactable")
	queue_redraw()

func get_interaction_prompt(_player: Node) -> String:
	if farm_system == null:
		return "农田系统未就绪"
	var plot: Dictionary = farm_system.get_plot(plot_index)
	match String(plot.get("state", "empty")):
		"empty": return "按 E 开垦农田"
		"tilled": return "按 E 播种小麦"
		"planted": return "按 E 浇水"
		"watered", "growing": return "作物生长中"
		"mature": return "按 E 收获小麦"
		_: return "按 E 交互"

func interact(_player: Node = null) -> Dictionary:
	if farm_system == null:
		return {"ok": false, "message": "农田系统未就绪"}
	var result: Dictionary = farm_system.interact(plot_index, crop_key, "auto")
	queue_redraw()
	return result

func _draw() -> void:
	var plot: Dictionary = {} if farm_system == null else farm_system.get_plot(plot_index)
	var state := String(plot.get("state", "empty"))
	var color := Color("594332")
	match state:
		"tilled": color = Color("79583c")
		"planted", "watered", "growing": color = Color("557044")
		"mature": color = Color("b3914e")
	draw_rect(Rect2(-14, -14, 28, 28), color, true)
	draw_rect(Rect2(-14, -14, 28, 28), Color("d8bd83"), false, 1.0)
	if state == "mature":
		for x in [-7.0, 0.0, 7.0]:
			draw_line(Vector2(x, 7), Vector2(x, -6), Color("e6c35c"), 2.0)
