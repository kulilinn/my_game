extends Node2D
class_name ResourceNode

const ART_LIBRARY: GDScript = preload("res://art/ArtLibrary.gd")

## One harvestable world node. The node owns hit/depletion state while
## SurvivalSystem owns stamina and inventory mutations.

signal node_changed(state: Dictionary)
signal depleted(node_id: String, item_id: String, amount: int)

@export var node_id: String = "resource_node"
@export var node_type: String = "tree"
@export var display_name: String = "资源"
@export var required_tool_id: String = ""
@export var hits_to_break: int = 1
@export var respawn_seconds: float = 0.0

var hits_done: int = 0
var is_depleted: bool = false
var respawn_left: float = 0.0
const TREE := preload("res://art/frontier/pine1.png")
const BROAD_TREE := preload("res://art/frontier/pine3.png")
const STUMP := preload("res://art/frontier/stump.png")
const ROCK := preload("res://art/frontier/boulder.png")
const VEIN := preload("res://art/frontier/vein.png")
const HERBS := preload("res://art/frontier/herbs.png")
var _art_sprite: Sprite2D
var _footprint: CollisionShape2D

func _ready() -> void:
	add_to_group("interactable")
	hits_to_break = maxi(1, hits_to_break)
	_build_art_sprite()
	if node_type != "herb":
		var trunk := StaticBody2D.new()
		var footprint := CircleShape2D.new()
		footprint.radius = 6.0 if node_type == "tree" else 8.0
		_footprint = CollisionShape2D.new()
		_footprint.shape = footprint
		trunk.add_child(_footprint)
		add_child(trunk)
	queue_redraw()

func _process(delta: float) -> void:
	if not is_depleted or respawn_seconds <= 0.0:
		return
	respawn_left = maxf(0.0, respawn_left - delta)
	if respawn_left <= 0.0:
		reset_node()

func get_interaction_prompt(_actor: Node) -> String:
	if is_depleted:
		return "%s · %d 秒后再生" % [display_name, ceili(respawn_left)]
	var action: String = {"tree": "砍伐", "stone": "采石", "ore": "采矿", "herb": "采摘"}[node_type]
	var tool_hint := "" if required_tool_id.is_empty() else " · %s" % get_node("/root/SurvivalSystem").item_name(required_tool_id)
	return "E %s%s%s" % [action, display_name, tool_hint]

func interact() -> Dictionary:
	if is_depleted:
		return {"ok": false, "message": "%s正在刷新" % display_name, "node_id": node_id}
	var system := get_node_or_null("/root/SurvivalSystem")
	if system == null:
		return {"ok": false, "message": "生存系统未就绪", "node_id": node_id}
	if not required_tool_id.is_empty():
		if system.inventory.get(required_tool_id, 0) <= 0 or system.selected_item() != required_tool_id:
			return {"ok": false, "message": "需要装备%s" % system.item_name(required_tool_id)}
	var final_hit := hits_done + 1 >= hits_to_break
	if not final_hit and not system.spend_stamina(_stamina_cost()):
		return {"ok": false, "message": "体力不足"}
	var result: Dictionary = system.call("collect_resource", node_type, hits_done + 1, final_hit)
	if not bool(result.get("ok", false)):
		return result
	hits_done += 1
	var completed := bool(result.get("completed", false))
	if completed:
		is_depleted = true
		respawn_left = respawn_seconds
		_refresh_art_sprite()
		depleted.emit(node_id, String(result.get("item", "")), int(result.get("amount", 0)))
	if completed:
		result["message"] = "获得%s ×%d　背包共 %d" % [system.item_name(result.item), result.amount, system.inventory[result.item]]
	else:
		result["message"] = "%s　%d / %d" % [display_name, hits_done, hits_to_break]
	node_changed.emit(state_snapshot())
	queue_redraw()
	return result.merged({"node_id": node_id, "hits": hits_done, "depleted": is_depleted})

func _stamina_cost() -> int:
	match node_type:
		"tree", "stone": return 4
		"ore": return 5
		_: return 1

func reset_node() -> void:
	hits_done = 0
	is_depleted = false
	respawn_left = 0.0
	_refresh_art_sprite()
	node_changed.emit(state_snapshot())
	queue_redraw()

func state_snapshot() -> Dictionary:
	return {
		"node_id": node_id,
		"node_type": node_type,
		"display_name": display_name,
		"hits": hits_done,
		"hits_to_break": hits_to_break,
		"depleted": is_depleted,
		"respawn_left": respawn_left,
	}

func _draw() -> void:
	if ART_LIBRARY.external_art_enabled() and is_instance_valid(_art_sprite):
		if not is_depleted or node_type == "tree":
			var width := 10.0 if node_type == "tree" else 6.0
			_draw_shadow_ellipse(Vector2(0, -1), Vector2(width, 3), Color("263f4080"))
		if hits_done > 0 and not is_depleted:
			draw_rect(Rect2(-10, 5, 20, 3), Color("2a3734"))
			draw_rect(Rect2(-10, 5, 20.0 * hits_done / hits_to_break, 2), Color("ffda85"))
		return
	if is_depleted:
		_draw_shadow_ellipse(Vector2(0, 7), Vector2(15, 6), Color("344342"))
		draw_rect(Rect2(-8, -1, 16, 10), Color("654737"), true)
		draw_line(Vector2(-5, 1), Vector2(5, 7), Color("a6784d"), 2.0)
		return
	match node_type:
		"tree":
			_draw_shadow_ellipse(Vector2(0, 11), Vector2(17, 6), Color(0.06, 0.12, 0.12, 0.35))
			draw_rect(Rect2(-5, -1, 10, 18), Color("6d4634"), true)
			draw_rect(Rect2(-2, 0, 4, 17), Color("a66b43"), true)
			draw_circle(Vector2(-10, -7), 14.0, Color("245a41"))
			draw_circle(Vector2(10, -7), 15.0, Color("2d7048"))
			draw_circle(Vector2(0, -18), 17.0, Color("347e50"))
			draw_circle(Vector2(-5, -22), 6.0, Color("76af63"))
		"stone":
			_draw_mineral(Color("7b8580"), Color("bdc4ab"))
		"ore":
			_draw_mineral(Color("5e6870"), Color("d19a63"))
			draw_line(Vector2(-3, -8), Vector2(3, 3), Color("ecbd7d"), 3.0)
			draw_line(Vector2(5, -6), Vector2(8, 1), Color("c77e54"), 2.0)
		"herb":
			_draw_shadow_ellipse(Vector2(0, 10), Vector2(15, 5), Color(0.06, 0.12, 0.12, 0.35))
			for x in [-8.0, -2.0, 5.0, 10.0]:
				draw_line(Vector2(x, 9), Vector2(x - 2, -7), Color("4e9b5d"), 2.0)
				draw_circle(Vector2(x - 3, -8), 4.0, Color("88c96f"))
			draw_circle(Vector2(5, -14), 3.0, Color("f1c27d"))
		_:
			draw_circle(Vector2.ZERO, 14.0, Color("8dbb73"))
	draw_circle(Vector2.ZERO, 20.0, Color("e7e2b6"), false, 1.0)
	draw_string(ThemeDB.fallback_font, Vector2(-34, 31), display_name, HORIZONTAL_ALIGNMENT_CENTER, 68, 11, Color("f4dfaa"))

func _draw_mineral(base: Color, highlight: Color) -> void:
	var points := PackedVector2Array([Vector2(-17, 7), Vector2(-12, -9), Vector2(0, -16), Vector2(17, -7), Vector2(13, 9), Vector2(-4, 15)])
	draw_colored_polygon(points, base)
	draw_polyline(points, Color("30373d"), 2.0)
	draw_line(Vector2(-7, -7), Vector2(4, -11), highlight, 3.0)
	draw_line(Vector2(-3, -4), Vector2(3, 5), highlight.darkened(0.2), 2.0)

func _draw_shadow_ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for index in 24:
		var angle := TAU * float(index) / 24.0
		points.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	draw_colored_polygon(points, color)

func _build_art_sprite() -> void:
	if not ART_LIBRARY.external_art_enabled() or is_instance_valid(_art_sprite):
		return
	var textures := {"tree": TREE if int(position.x) % 3 else BROAD_TREE, "stone": ROCK, "ore": VEIN, "herb": HERBS}
	_art_sprite = Sprite2D.new()
	_art_sprite.name = "PixelArt"
	_art_sprite.texture = textures[node_type]
	_art_sprite.centered = false
	_art_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_art_sprite)
	_refresh_art_sprite()

func _refresh_art_sprite() -> void:
	if _footprint != null:
		_footprint.set_deferred("disabled", is_depleted)
	if _art_sprite == null:
		return
	if node_type == "tree":
		_art_sprite.texture = STUMP if is_depleted else (TREE if int(position.x) % 3 else BROAD_TREE)
	_art_sprite.visible = not is_depleted or node_type == "tree"
	var size := _art_sprite.texture.get_size()
	_art_sprite.offset = Vector2(-floorf(size.x / 2), 1 - size.y)
