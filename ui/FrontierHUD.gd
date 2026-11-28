extends CanvasLayer

signal continue_requested
signal retry_requested

const INK := Color("#192421ee")
const EDGE := Color("#576455")
const PAPER := Color("#f6eed4")
const MUTED := Color("#c1c9ad")
const AMBER := Color("#eec77b")
const DANGER := Color("#ff9b87")
const PHASE_NAMES := {"day": "白昼", "morning": "清晨", "dawn": "清晨", "dusk": "黄昏", "night": "夜间"}
const SOUND_RATE := 22050

@onready var overlay: Control = $Overlay
@onready var shade: ColorRect = $ResultLayer/Shade
var calendar: Label
var health: ProgressBar
var energy: ProgressBar
var core: Label
var quest_title: Label
var quest_detail: Label
var raid_banner: PanelContainer
var raid_text: Label
var hint: Label
var notice: Label
var slots: HBoxContainer
var slot_names: Array = []
var selected_slot := -1
var selected_style: StyleBoxFlat
var idle_style: StyleBoxFlat
var modal_title: Label
var modal_body: Label
var modal_button: Button
var won := false
var notice_left := 0.0
var sounds: Dictionary = {}
var channels: Array[AudioStreamPlayer] = []
var channel_index := 0
var shaking_camera: Camera2D
var shake_offset := Vector2.ZERO
var shake_left := 0.0

func _ready() -> void:
	selected_style = _style(Color("#4b4532"), AMBER, 5, 2)
	idle_style = _style(INK, EDGE, 5)
	_build_vitals()
	_build_quest()
	_build_status()
	_build_result()
	_build_audio()

func _style(bg: Color, line: Color, margin: float, border: int = 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = line
	box.set_border_width_all(border)
	box.set_corner_radius_all(3)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		box.set_content_margin(side, margin)
	return box

func _label(font_size: int, color: Color = PAPER) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _panel(parent: Control, preset: Control.LayoutPreset, bounds: Rect2) -> PanelContainer:
	var panel := PanelContainer.new()
	parent.add_child(panel)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _style(INK, EDGE, 10))
	panel.set_anchors_and_offsets_preset(preset)
	panel.offset_left = bounds.position.x
	panel.offset_top = bounds.position.y
	panel.offset_right = bounds.end.x
	panel.offset_bottom = bounds.end.y
	return panel

func _stack(parent: Control) -> VBoxContainer:
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 3)
	parent.add_child(stack)
	return stack

func _build_vitals() -> void:
	var panel := _panel(overlay, Control.PRESET_TOP_LEFT, Rect2(16, 14, 216, 0))
	var stack := _stack(panel)
	calendar = _label(17, AMBER)
	stack.add_child(calendar)
	health = _meter(stack, "生命", Color("#a9544d"))
	energy = _meter(stack, "体力", Color("#518270"))
	core = _label(13, MUTED)
	stack.add_child(core)

func _meter(parent: Control, caption: String, color: Color) -> ProgressBar:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	var name_label := _label(13)
	name_label.text = caption
	row.add_child(name_label)
	var bar := ProgressBar.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.custom_minimum_size.y = 17
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background", _style(Color("#313b33"), Color.TRANSPARENT, 0, 0))
	bar.add_theme_stylebox_override("fill", _style(color, Color.TRANSPARENT, 0, 0))
	row.add_child(bar)
	var value_label := _label(12)
	bar.add_child(value_label)
	value_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return bar

func _build_quest() -> void:
	var panel := _panel(overlay, Control.PRESET_TOP_RIGHT, Rect2(-294, 14, 278, 0))
	var stack := _stack(panel)
	quest_title = _label(17, AMBER)
	quest_detail = _label(14)
	for label in [quest_title, quest_detail]:
		stack.add_child(label)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _bottom_label(bottom: float, color: Color, font_size: int) -> Label:
	var label := _label(font_size, color)
	overlay.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	label.offset_left = 16
	label.offset_right = -16
	label.offset_top = bottom - 34
	label.offset_bottom = bottom
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_constant_override("outline_size", 5)
	label.add_theme_color_override("font_outline_color", INK)
	return label

func _build_status() -> void:
	raid_banner = _panel(overlay, Control.PRESET_CENTER_TOP, Rect2(-112, 14, 224, 0))
	raid_banner.add_theme_stylebox_override("panel", _style(Color("#432724ed"), Color("#b86852"), 6))
	raid_text = _label(16, DANGER)
	raid_banner.add_child(raid_text)
	raid_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	raid_banner.hide()
	hint = _bottom_label(-60, PAPER, 16)
	notice = _bottom_label(-90, AMBER, 16)
	slots = HBoxContainer.new()
	overlay.add_child(slots)
	slots.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	slots.offset_top = -54
	slots.offset_bottom = -13
	slots.alignment = BoxContainer.ALIGNMENT_CENTER
	slots.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _build_result() -> void:
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	panel.add_theme_stylebox_override("panel", _style(INK, AMBER, 28, 2))
	panel.custom_minimum_size.x = 410
	var stack := _stack(panel)
	stack.add_theme_constant_override("separation", 16)
	modal_title = _label(30, AMBER)
	stack.add_child(modal_title)
	modal_body = _label(16)
	stack.add_child(modal_body)
	modal_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal_button = Button.new()
	modal_button.custom_minimum_size.y = 40
	modal_button.add_theme_stylebox_override("normal", _style(Color("#344f42"), EDGE, 6))
	modal_button.add_theme_stylebox_override("hover", _style(Color("#496453"), AMBER, 6))
	stack.add_child(modal_button)
	modal_button.pressed.connect(_on_result_pressed)

func update_state(snapshot: Dictionary) -> void:
	var phase := str(snapshot.get("phase", "day"))
	var day := int(snapshot.get("day", 1))
	calendar.text = "第 %d 日   %s  %s" % [day, PHASE_NAMES.get(phase, phase), snapshot.get("time_text", "")]
	_update_meter(health, snapshot.get("hp", 100), snapshot.get("max_hp", 100))
	_update_meter(energy, snapshot.get("stamina", 100), snapshot.get("max_stamina", 100))
	core.text = "前哨核心   %d / %d" % [snapshot.get("core_hp", 300), snapshot.get("core_max_hp", 300)]
	quest_title.text = str(snapshot.get("quest_title", "安身立命"))
	quest_detail.text = str(snapshot.get("quest_detail", "到营地与矮人铁匠格林交谈。"))
	hint.text = str(snapshot.get("hint", ""))
	if hint.text.is_empty():
		hint.text = "WASD 移动   ·   E 交互   ·   1–8 选工具   ·   空格 挥砍"
	var remaining := int(snapshot.get("remaining_enemies", 0))
	raid_banner.visible = not bool(snapshot.get("finished", false)) and (phase == "dusk" or phase == "night")
	if phase == "dusk":
		raid_text.text = "黄昏警报   返回营地备战"
	elif phase == "night":
		raid_text.text = "夜袭警报   敌军 %d" % remaining
	_update_slots(snapshot.get("hotbar", []), int(snapshot.get("selected_slot", 0)))

func _update_meter(bar: ProgressBar, value: float, maximum: float) -> void:
	bar.max_value = maxf(maximum, 1)
	bar.value = value
	(bar.get_child(0) as Label).text = "%d / %d" % [roundi(value), roundi(maximum)]

func _update_slots(items: Array, active: int) -> void:
	if items != slot_names:
		for child in slots.get_children():
			slots.remove_child(child)
			child.queue_free()
		slot_names = items.duplicate()
		for i in items.size():
			var cell := PanelContainer.new()
			cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slots.add_child(cell)
			var slot_text := _label(14)
			cell.add_child(slot_text)
			slot_text.text = "%d  %s" % [i + 1, items[i]]
		selected_slot = -2
	if active != selected_slot:
		selected_slot = active
		for i in slots.get_child_count():
			var cell: PanelContainer = slots.get_child(i)
			cell.add_theme_stylebox_override("panel", selected_style if i == active else idle_style)

func notify(message: String) -> void:
	notice.text = message
	notice_left = 2.8

func show_result(victory: bool, detail: String = "") -> void:
	_clear_shake()
	won = victory
	modal_title.text = "边境凯歌" if won else "前哨失守"
	modal_title.add_theme_color_override("font_color", AMBER if won else DANGER)
	modal_body.text = detail
	if detail.is_empty():
		modal_body.text = "守住了第三夜。格林与你一同迎来清晨。" if won else "现有建筑予以保留。回到今天清晨，重新准备防线。"
	modal_button.text = "继续自由建造" if won else "返回当天清晨"
	shade.show()
	modal_button.grab_focus()

func _on_result_pressed() -> void:
	shade.hide()
	modal_button.release_focus()
	if won:
		continue_requested.emit()
	else:
		retry_requested.emit()

func _build_audio() -> void:
	sounds["swing"] = _sound(0.11, 440, 120, 0.75)
	sounds["hit"] = _sound(0.13, 230, 64, 0.40)
	sounds["hurt"] = _sound(0.24, 172, 54, 0.20)
	sounds["gather"] = _sound(0.12, 620, 325, 0.14)
	for i in 3:
		var player := AudioStreamPlayer.new()
		player.volume_db = -12
		add_child(player)
		channels.append(player)

func _sound(duration: float, start_hz: float, end_hz: float, noise_level: float) -> AudioStreamWAV:
	var noise := RandomNumberGenerator.new()
	noise.seed = roundi(start_hz)
	var samples := roundi(SOUND_RATE * duration)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var angle := 0.0
	for i in samples:
		var fraction := float(i) / samples
		angle += TAU * lerpf(start_hz, end_hz, fraction) / SOUND_RATE
		var wave := lerpf(sin(angle), noise.randf_range(-1.0, 1.0), noise_level)
		var envelope := minf(fraction * 20.0, 1.0) * pow(1.0 - fraction, 2)
		data.encode_s16(i * 2, roundi(wave * envelope * 25500.0))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = SOUND_RATE
	clip.data = data
	return clip

func feedback(kind: String) -> void:
	if not sounds.has(kind):
		return
	if DisplayServer.get_name() != "headless":
		var player := channels[channel_index]
		player.stream = sounds[kind]
		player.play()
		channel_index = (channel_index + 1) % channels.size()
	if kind == "hurt" and not shade.visible:
		_clear_shake()
		shaking_camera = get_viewport().get_camera_2d()
		shake_left = 0.18

func _process(delta: float) -> void:
	if notice_left > 0:
		notice_left -= delta
		if notice_left <= 0:
			notice.text = ""
	if shake_left > 0.0:
		shake_left -= delta
		if shake_left <= 0.0 or not is_instance_valid(shaking_camera):
			_clear_shake()
			return
		shaking_camera.offset -= shake_offset
		shake_offset = Vector2(sin(shake_left * 105.0), cos(shake_left * 86.0)) * 4.0 * shake_left / 0.18
		shaking_camera.offset += shake_offset

func _clear_shake() -> void:
	if is_instance_valid(shaking_camera):
		shaking_camera.offset -= shake_offset
	shaking_camera = null
	shake_left = 0.0
	shake_offset = Vector2.ZERO

func _exit_tree() -> void:
	_clear_shake()
