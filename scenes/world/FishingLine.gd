extends Node2D

## A cast is drawn between the moving rod tip and one fixed point on the water.
const CAST_TIME := 0.38
const RETRIEVE_TIME := 0.55
var angler: Node2D
var water := Vector2.ZERO
var spot_index := -1
var local_cast := false
var stage := "waiting"
var age := 0.0
var bite_window := 2.0

func _ready() -> void:
	z_index = 3
	add_to_group("fishing_lines")

func set_stage(next: String, window: float) -> void:
	stage = next
	age = 0.0
	bite_window = maxf(window, 0.01)
	queue_redraw()

func _process(delta: float) -> void:
	age += delta
	if not is_instance_valid(angler) or (stage in ["caught", "missed", "idle"] and age >= RETRIEVE_TIME):
		queue_free()
	else:
		queue_redraw()

func bobber_world_position() -> Vector2:
	if not is_instance_valid(angler):
		return water
	var tip: Vector2 = angler.fishing_rod_tip()
	if stage == "waiting" and age < CAST_TIME:
		var t := age / CAST_TIME
		return tip.lerp(water, t) + Vector2.UP * sin(PI * t) * 18.0
	if stage in ["caught", "idle"]:
		var t := clampf(age / RETRIEVE_TIME, 0.0, 1.0)
		return water.lerp(tip, t) + Vector2.UP * sin(PI * t) * 24.0
	return water + Vector2.DOWN * (3.0 + sin(age * 22.0) * 1.6 if stage == "bite" else sin(age * 4.0))

func _draw() -> void:
	if not is_instance_valid(angler):
		return
	var float_at := to_local(bobber_world_position()).round()
	var target := to_local(water)
	var live := stage in ["waiting", "bite"]
	if live or stage == "missed":
		var pulse := fmod(age * (2.4 if stage == "bite" else 0.85), 1.0)
		draw_set_transform(target, 0, Vector2(1.0, 0.33))
		draw_arc(Vector2.ZERO, 6.0 + pulse * 14.0, 0.0, TAU, 24, Color(0.83,0.96,0.94,0.8 - pulse * 0.6), 1.1)
		draw_set_transform(Vector2.ZERO)
	if stage == "missed":
		return
	var tip := to_local(angler.fishing_rod_tip())
	var middle := tip.lerp(float_at, 0.5) + Vector2.DOWN * (1.0 if stage == "bite" else 4.0)
	draw_polyline(PackedVector2Array([tip, middle, float_at]), Color("d9eddcd9"), 1.0)
	draw_rect(Rect2(float_at + Vector2(-2,-4), Vector2(5,8)), Color("293a46"))
	draw_rect(Rect2(float_at + Vector2(-1,-4), Vector2(3,4)), Color("f27f54") if local_cast else Color("5baad5"))
	draw_rect(Rect2(float_at + Vector2(-1,0), Vector2(3,3)), Color("fff2ca"))
	if stage == "caught":
		draw_texture_rect(ArtLibrary.icon_texture("fish"), Rect2(float_at + Vector2(-8,2), Vector2(18,10)), false)
	elif stage == "bite":
		draw_line(target + Vector2(-5,-1), target + Vector2(-8,-5), Color("b9e5dc"), 1.3)
		draw_line(target + Vector2(5,0), target + Vector2(9,-3), Color("b9e5dc"), 1.3)
		if not local_cast:
			return
		var above := target + Vector2(12,-15)
		draw_circle(above, 7, Color("293c43"))
		draw_rect(Rect2(above + Vector2(-1,-4), Vector2(2,5)), Color("ffdb83"))
		draw_rect(Rect2(above + Vector2(-1,3), Vector2(2,2)), Color("ffdb83"))
		draw_rect(Rect2(above + Vector2(-10,10), Vector2(20,3)), Color("293c43"))
		draw_rect(Rect2(above + Vector2(-9,11), Vector2(18 * clampf(1.0 - age / bite_window, 0, 1),1)), Color("ffe599"))
