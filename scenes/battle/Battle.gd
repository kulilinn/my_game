extends Node2D

var log_box: RichTextLabel
var enemy_label: Label
var party_label: Label
var action_label: Label
var enemy_hp: int = 30
var enemy_max_hp: int = 30
var enemy_name: String = "哥布林"
var battle_over: bool = false

func _ready() -> void:
	_build_ui()
	_update_ui()
	queue_redraw()

func _build_ui() -> void:
	var title: Label = Label.new()
	title.text = "回合制战斗·前排 / 后排"
	title.position = Vector2(30, 22)
	title.add_theme_font_size_override("font_size", 28)
	add_child(title)
	party_label = Label.new()
	party_label.position = Vector2(55, 120)
	party_label.size = Vector2(400, 280)
	party_label.add_theme_font_size_override("font_size", 20)
	add_child(party_label)
	enemy_label = Label.new()
	enemy_label.position = Vector2(720, 120)
	enemy_label.size = Vector2(420, 180)
	enemy_label.add_theme_font_size_override("font_size", 22)
	add_child(enemy_label)
	action_label = Label.new()
	action_label.position = Vector2(55, 470)
	action_label.size = Vector2(1100, 50)
	add_child(action_label)
	var attack: Button = Button.new()
	attack.text = "攻击"
	attack.position = Vector2(55, 540)
	attack.size = Vector2(170, 55)
	attack.pressed.connect(_on_attack_pressed)
	add_child(attack)
	var capture: Button = Button.new()
	capture.text = "丢捕捉契约"
	capture.position = Vector2(245, 540)
	capture.size = Vector2(210, 55)
	capture.pressed.connect(_on_capture_pressed)
	add_child(capture)
	var retreat: Button = Button.new()
	retreat.text = "撤退 / 测试团灭"
	retreat.position = Vector2(475, 540)
	retreat.size = Vector2(230, 55)
	retreat.pressed.connect(_on_retreat_pressed)
	add_child(retreat)
	log_box = RichTextLabel.new()
	log_box.position = Vector2(55, 620)
	log_box.size = Vector2(1080, 75)
	log_box.bbcode_enabled = true
	log_box.scroll_active = true
	add_child(log_box)

func _update_ui() -> void:
	enemy_label.text = "敌方\n前排：%s  生命 %d/%d\n后排：史莱姆  生命 36/36" % [enemy_name, enemy_hp, enemy_max_hp]
	var lines: PackedStringArray = ["我方"]
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and gs.get("party_slots") is Array:
		var slots: Array = gs.get("party_slots") as Array
		for index in range(4):
			if index < slots.size() and slots[index] is Dictionary:
				var slot: Dictionary = slots[index]
				var member_name: String = str(slot.get("name", "空位"))
				if member_name == "Empty" or member_name == "空位" or member_name.is_empty():
					member_name = "宠物席位 %d" % (index + 1)
				lines.append("%s %s  生命 %s/%s" % ["前排" if index < 2 else "后排", member_name, str(slot.get("hp", 0)), str(slot.get("max_hp", 0))])
			else:
				lines.append("席位 %d  宠物待命" % (index + 1))
	else:
		for index in range(4):
			lines.append("席位 %d  宠物待命" % (index + 1))
	party_label.text = "\n".join(lines)
	action_label.text = "请选择行动。所有检定、伤害、捕捉与团灭惩罚由房主计算。"

func _is_host() -> bool:
	var nm: Node = get_node_or_null("/root/NetworkManager")
	return nm == null or multiplayer.multiplayer_peer == null or bool(nm.get("is_host"))

func _on_attack_pressed() -> void:
	if _is_host():
		_host_attack(multiplayer.get_unique_id())
	else:
		_request_attack.rpc_id(1)

@rpc("any_peer", "reliable")
func _request_attack() -> void:
	if _is_host():
		_host_attack(multiplayer.get_remote_sender_id())

func _host_attack(actor_peer: int) -> void:
	if battle_over:
		return
	var roller: Node = get_node_or_null("/root/DiceRoller")
	var result: Dictionary = {"raw": 10, "mod": 2, "total": 12, "dc": 11, "outcome": 2}
	if roller != null:
		result = roller.call("check_d20", 2, 11, 0)
	var damage: int = 0
	if roller != null:
		damage = int(roller.call("calc_damage", 7, 4, 2, int(result.get("outcome", 1)), false))
	enemy_hp = maxi(0, enemy_hp - damage)
	_append_log("玩家 %d 攻击，裸骰 %d，造成 %d 点伤害。" % [actor_peer, int(result.get("raw", 0)), damage])
	var durability_cost: int = 3 if int(result.get("outcome", 1)) == 0 else 1
	var durability_state: Node = get_node_or_null("/root/GameState")
	if durability_state != null and durability_state.has_method("damage_player_durability"):
		durability_state.call("damage_player_durability", actor_peer, durability_cost)
	if int(result.get("outcome", 1)) == 0:
		_append_log("大失败，装备额外消耗 2 点耐久。")
	if enemy_hp <= 0:
		battle_over = true
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null and gs.has_method("add_loot"):
			gs.call("add_loot", "goblin_trophy", 1)
		_append_log("哥布林被击败，获得战利品。")
	_broadcast_battle_state()

func _on_capture_pressed() -> void:
	if _is_host():
		_host_capture(multiplayer.get_unique_id())
	else:
		_request_capture.rpc_id(1)

@rpc("any_peer", "reliable")
func _request_capture() -> void:
	if _is_host():
		_host_capture(multiplayer.get_remote_sender_id())

func _host_capture(actor_peer: int) -> void:
	if battle_over:
		return
	var roller: Node = get_node_or_null("/root/DiceRoller")
	var dc: int = 14
	if roller != null:
		dc = int(roller.call("calc_capture_dc", 12, enemy_hp, enemy_max_hp, false))
	var result: Dictionary = {"raw": 10, "mod": 0, "total": 10, "dc": dc, "outcome": 1}
	if roller != null:
		result = roller.call("check_d20", 0, dc, 0)
	var raw: int = int(result.get("raw", 0))
	if raw >= dc or int(result.get("outcome", 1)) == 3:
		battle_over = true
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null and gs.has_method("add_pet_to_party"):
			gs.call("add_pet_to_party", enemy_name, 20, 20)
		_append_log("玩家 %d 捕捉了%s，已加入宠物队伍。" % [actor_peer, enemy_name])
	else:
		_append_log("捕捉失败，动态 DC 为 %d，裸骰为 %d。" % [dc, raw])
	_broadcast_battle_state()

func _on_retreat_pressed() -> void:
	if _is_host():
		_host_retreat(multiplayer.get_unique_id())
	else:
		_request_retreat.rpc_id(1)

@rpc("any_peer", "reliable")
func _request_retreat() -> void:
	if _is_host():
		_host_retreat(multiplayer.get_remote_sender_id())

func _host_retreat(actor_peer: int) -> void:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and gs.has_method("apply_defeat_penalty"):
		gs.call("apply_defeat_penalty")
	_append_log("玩家 %d 撤退，战利品清空并施加耐久惩罚。" % actor_peer)
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("change_scene_for_all"):
		nm.call("change_scene_for_all", "res://scenes/camp/Camp.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/camp/Camp.tscn")

func _append_log(message: String) -> void:
	if log_box != null:
		log_box.append_text(message + "\n")
	if _is_host() and multiplayer.multiplayer_peer != null:
		rpc("rpc_append_log", message)

@rpc("authority", "call_local", "reliable")
func rpc_append_log(message: String) -> void:
	if log_box != null and not log_box.text.ends_with(message + "\n"):
		log_box.append_text(message + "\n")

func _broadcast_battle_state() -> void:
	if multiplayer.multiplayer_peer != null and _is_host():
		rpc("rpc_apply_battle_state", enemy_hp, battle_over)
	_update_ui()

@rpc("authority", "call_local", "reliable")
func rpc_apply_battle_state(new_enemy_hp: int, ended: bool) -> void:
	enemy_hp = new_enemy_hp
	battle_over = ended
	_update_ui()

func _draw() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color("101824"), true)
	draw_rect(Rect2(35, 85, 480, 340), Color("263a50"), true)
	draw_rect(Rect2(655, 85, 500, 250), Color("50353c"), true)