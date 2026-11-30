extends Node2D

var river: Node
var index: int
var water: Vector2
var shoal: Vector2
var ripple_time := 0.0

func setup(controller: Node, id: int, pool_center: Vector2, cast_point: Vector2) -> void:
	river = controller
	index = id
	water = cast_point
	shoal = pool_center
	ripple_time = float(id)
	add_to_group("interactable")
	add_to_group("fishing_spots")
	# One school of fish serves both banks; the south node is interaction only.
	visible = id < 3
	set_process(visible)

func get_interaction_prompt(player: Node) -> String:
	return river.prompt(index, player)

func interact_with(player: Node) -> Dictionary:
	return river.interact(index, player)

func _process(delta: float) -> void:
	ripple_time += delta
	queue_redraw()

func _draw() -> void:
	var center := to_local(shoal)
	# A small shoal and broken ripples mark fishable water on either bank.
	for i in 2:
		var t := ripple_time * 0.9 + i * 2.6
		var fish := center + Vector2(-16 + i * 26 + cos(t) * 4, sin(t) * 2 + i * 6)
		draw_texture_rect(ArtLibrary.icon_texture("fish"), Rect2(fish, Vector2(12,6)), false, Color("77b9bc95"))
	draw_set_transform(center, 0, Vector2(1.0, 0.36))
	draw_arc(Vector2.ZERO, 15.0, 0.1, 2.3, 15, Color("abe0d7aa"), 1.0)
	draw_arc(Vector2.ZERO, 20.0, 3.2, 5.5, 15, Color("83c1c28c"), 1.0)
