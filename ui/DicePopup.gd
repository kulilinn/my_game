extends Control

var panel: ColorRect
var title_label: Label
var detail_label: Label
var outcome_label: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel = ColorRect.new()
	panel.color = Color("202b49e8")
	panel.position = Vector2(320, 150)
	panel.size = Vector2(610, 320)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	title_label = Label.new()
	title_label.position = Vector2(30, 25)
	title_label.size = Vector2(550, 48)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 26)
	panel.add_child(title_label)
	detail_label = Label.new()
	detail_label.position = Vector2(30, 100)
	detail_label.size = Vector2(550, 80)
	detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail_label.add_theme_font_size_override("font_size", 22)
	panel.add_child(detail_label)
	outcome_label = Label.new()
	outcome_label.position = Vector2(30, 205)
	outcome_label.size = Vector2(550, 60)
	outcome_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outcome_label.add_theme_font_size_override("font_size", 30)
	panel.add_child(outcome_label)

func show_result(peer_id: int, result: Dictionary) -> void:
	if panel == null:
		await ready
	title_label.text = "玩家 %d 正在摇骰子（D20）" % peer_id
	var raw: int = int(result.get("raw", 0))
	var mod: int = int(result.get("mod", 0))
	var total: int = int(result.get("total", raw + mod))
	var dc: int = int(result.get("dc", 0))
	detail_label.text = "裸骰 %d   %+d 修正   =   %d   / DC %d" % [raw, mod, total, dc]
	var outcome: int = clampi(int(result.get("outcome", 1)), 0, 3)
	var labels: Array[String] = ["大失败", "失败", "成功", "大成功"]
	outcome_label.text = labels[outcome]
	var colors: Array[Color] = [Color("ff8f8f"), Color("ffd18f"), Color("9ee6a4"), Color("ffe46e")]
	outcome_label.add_theme_color_override("font_color", colors[outcome])
	visible = true
	get_tree().create_timer(3.5).timeout.connect(queue_free)
