extends Node2D
class_name ResourceNode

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

func _ready() -> void:
	add_to_group("interactable")
	hits_to_break = maxi(1, hits_to_break)
	queue_redraw()

func _process(delta: float) -> void:
	if not is_depleted or respawn_seconds <= 0.0:
		return
	respawn_left = maxf(0.0, respawn_left - delta)
	if respawn_left <= 0.0:
		reset_node()

func interact() -> Dictionary:
	if is_depleted:
		return {"ok": false, "message": "%s正在刷新" % display_name, "node_id": node_id}
	var system := get_node_or_null("/root/SurvivalSystem")
	if system == null:
		return {"ok": false, "message": "生存系统未就绪", "node_id": node_id}
	if not required_tool_id.is_empty() and String(system.call("selected_item")) != required_tool_id:
		return {"ok": false, "message": "需要装备%s" % required_tool_id, "node_id": node_id}
	var final_hit := hits_done + 1 >= hits_to_break
	if not final_hit and not bool(system.call("spend_stamina", _stamina_cost())):
		return {"ok": false, "message": "体力不足", "node_id": node_id}
	var result: Dictionary = system.call("collect_resource", node_type, hits_done + 1, final_hit)
	if not bool(result.get("ok", false)):
		return result
	hits_done += 1
	var completed := bool(result.get("completed", false))
	if completed:
		is_depleted = true
		respawn_left = respawn_seconds
		depleted.emit(node_id, String(result.get("item", "")), int(result.get("amount", 0)))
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
	var color := Color("8dbb73") if not is_depleted else Color("53615b")
	draw_circle(Vector2.ZERO, 14.0, color)
	draw_circle(Vector2.ZERO, 14.0, Color("d8e5b8"), false, 2.0)
