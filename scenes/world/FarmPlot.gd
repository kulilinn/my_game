extends Node2D

## E-key adapter for one FarmSystem plot.

var farm_system: Node
var plot_index: int = -1
var crop_key: String = "wheat"
var soil_texture: Texture2D

func setup(system: Node, index: int, crop: String = "wheat") -> void:
	farm_system = system
	plot_index = index
	crop_key = crop
	farm_system.farm_changed.connect(func(_plots: Array[Dictionary]): queue_redraw())
	soil_texture = ArtLibrary.runtime_texture("res://art/frontier/farm_soil.png")
	add_to_group("interactable")
	queue_redraw()

func get_interaction_prompt(_player: Node) -> String:
	if farm_system == null:
		return "农田系统未就绪"
	var plot: Dictionary = farm_system.get_plot(plot_index)
	var crop_name: String = FarmSystem.CROPS.get(crop_key, {}).get("name", crop_key)
	match String(plot.get("state", "empty")):
		"empty": return "按 E 开垦农田"
		"tilled": return "按 E 播种%s" % crop_name
		"planted": return "按 E 浇水"
		"watered", "growing": return "作物生长中"
		"mature": return "按 E 收获%s" % crop_name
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
	if soil_texture != null:
		draw_texture_rect(soil_texture, Rect2(-16, -16, 32, 32), false)
	var color := Color("594332")
	match state:
		"tilled": color = Color("79583c")
		"planted", "watered", "growing": color = Color("557044")
		"mature": color = Color("b3914e")
	if soil_texture == null:
		draw_rect(Rect2(-14, -14, 28, 28), color, true)
	draw_rect(Rect2(-16, -16, 32, 32), Color("d8bd83"), false, 1.0)
	for y in [-9.0, 0.0, 9.0]:
		draw_line(Vector2(-12, y), Vector2(12, y), Color("3c2d25" if state != "empty" else "9d7950"), 1.0)
	if state == "mature":
		for x in [-7.0, 0.0, 7.0]:
			draw_line(Vector2(x, 7), Vector2(x, -6), Color("e6c35c"), 2.0)
			draw_circle(Vector2(x, -8), 3.5, Color("e6c35c"))
			draw_circle(Vector2(x + 3, -6), 2.0, Color("b98b42"))
