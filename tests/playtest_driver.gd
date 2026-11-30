extends SceneTree

var failures := 0

func check(ok: bool, description: String) -> void:
	print("PASS " if ok else "FAIL ", description)
	if not ok:
		failures += 1

func key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)

func click(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	root.push_input(motion, true)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)

func frames(count: int) -> void:
	for i in count:
		await process_frame

func button(parent: Node, caption: String) -> Button:
	for control in parent.find_children("*", "Button", true, false):
		if (control as Button).text.begins_with(caption):
			return control
	return null


func menu_click(caption: String) -> void:
	await frames(2) # Container layout settles after opening a previously hidden panel.
	var choice := button(root.get_node("ProductionOverlay").panel, caption)
	if choice == null:
		check(false, "missing " + caption)
		return
	(choice.get_parent().get_parent() as ScrollContainer).ensure_control_visible(choice)
	await frames(2)
	click(choice.get_global_rect().get_center())

func hold(code: Key, ticks: int) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		if down:
			for tick in ticks:
				await physics_frame
	await physics_frame

func wait_for_sounds(channels: Array) -> bool:
	# The audio mixer uses wall time even when simulation frames are accelerated.
	var deadline := Time.get_ticks_msec() + 2000
	var playing := func(channel: AudioStreamPlayer) -> bool: return channel.playing
	while channels.any(playing) and Time.get_ticks_msec() < deadline:
		await process_frame
	return not channels.any(playing)

func capture(label: String) -> void:
	var directory := OS.get_environment("FRONTIER_SCREENSHOTS")
	if directory.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := directory.path_join(label + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, "saved " + label)
