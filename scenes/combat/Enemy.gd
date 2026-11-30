extends CharacterBody2D

const ART_LIBRARY: GDScript = preload("res://art/ArtLibrary.gd")

signal died

## HP, damage to player, damage to structures, speed.
const STATS := {
	"wild_boar": [45, 10, 0, 80],
	"skeleton": [40, 10, 12, 95],
	"orc_scout": [85, 15, 24, 70],
	"demon_elite": [260, 22, 36, 65],
}
const CAMP := Rect2(18 * 32, 16 * 32, 20 * 32, 18 * 32)
const CHASE_DISTANCE := 180.0

# Body silhouettes in the same local coordinates as the artwork. Shadows,
# carried weapons and the health bar are outside the melee target.
static var _body_outlines: Dictionary[String, PackedVector2Array] = {
	"wild_boar": PackedVector2Array([
		Vector2(-12, -6), Vector2(-7, -9), Vector2(0, -9), Vector2(14, -3),
		Vector2(14, 4), Vector2(7, 9), Vector2(-8, 9), Vector2(-12, 7)
	]),
	"skeleton": PackedVector2Array([
		Vector2(-6, -16), Vector2(6, -16), Vector2(6, 0), Vector2(5, 9),
		Vector2(-5, 9), Vector2(-6, -2)
	]),
	"orc_scout": PackedVector2Array([
		Vector2(-9, -9), Vector2(-5, -16), Vector2(6, -16), Vector2(9, -9),
		Vector2(9, 6), Vector2(7, 9), Vector2(-8, 9), Vector2(-9, 6)
	]),
	"demon_elite": PackedVector2Array([
		Vector2(-13, -12), Vector2(-10, -26), Vector2(10, -26), Vector2(13, -12),
		Vector2(13, 8), Vector2(11, 11), Vector2(-10, 11), Vector2(-13, 8)
	])
}
static var _skeleton_sprite_body := PackedVector2Array([
	Vector2(-4, -7), Vector2(4, -7), Vector2(6, -3), Vector2(5, 3),
	Vector2(3, 7), Vector2(-4, 7), Vector2(-5, 2), Vector2(-5, -3)
])

var kind := "skeleton"
var is_raid := false
var hp := 40
var combat: Node2D
var player: CharacterBody2D
var core: Node2D
var route := PackedVector2Array()
var route_index := 0
var home: Vector2
var patrol_target: Vector2
var patrol_phase := 0
var aggro := false
var cooldown := 0.0
var fire_cooldown := 4.0
var windup := 0.0
var heavy_target: Node2D
var heavy_point: Vector2
var knock_velocity := Vector2.ZERO
var flash := 0.0
var face := 1.0
var walk_time := 0.0
var dead := false
var _art_sprite: AnimatedSprite2D

func setup(controller: Node2D, enemy_kind: String, raid: bool, path: PackedVector2Array) -> void:
	combat = controller
	player = controller.get("player") as CharacterBody2D
	core = controller.get("core") as Node2D
	kind = enemy_kind
	is_raid = raid
	route = path
	hp = int(STATS[kind][0])
	home = global_position
	patrol_target = home
	patrol_phase = randi_range(0, 3)
	_build_art_sprite()

func take_hit(amount: int, source: Node2D = null, knockback: float = 0.0) -> void:
	if dead or amount <= 0:
		return
	hp = maxi(0, hp - amount)
	flash = 0.13
	if source == player and source != null:
		aggro = true
		knock_velocity = source.global_position.direction_to(global_position) * knockback
	if hp == 0:
		dead = true
		set_physics_process(false)
		remove_from_group("frontier_enemies")
		queue_free()
		combat.call("enemy_fell", self)
		died.emit()
	queue_redraw()

func drops() -> Dictionary:
	match kind:
		"wild_boar": return {"meat": 2, "pelt": 1}
		"orc_scout": return {"ore": 1, "meat": 1}
		"demon_elite": return {"essence": 3}
		_: return {"essence": 1} if randf() < 0.5 else {"stone": 1}

func _physics_process(delta: float) -> void:
	if dead or not is_instance_valid(player) or not is_instance_valid(core):
		return
	flash = maxf(0.0, flash - delta)
	cooldown = maxf(0.0, cooldown - delta)
	fire_cooldown = maxf(0.0, fire_cooldown - delta)
	queue_redraw()
	if windup > 0.0:
		windup = maxf(0.0, windup - delta)
		if windup == 0.0 and is_instance_valid(heavy_target) and not heavy_target.is_queued_for_deletion():
			if heavy_point.distance_to(heavy_target.global_position) <= 32.0 and global_position.distance_to(heavy_target.global_position) <= 58.0:
				_strike(heavy_target)
		return
	if knock_velocity.length_squared() > 16.0:
		velocity = knock_velocity
		move_and_slide()
		knock_velocity = knock_velocity.move_toward(Vector2.ZERO, delta * 850.0)
		return

	var distance := global_position.distance_to(player.global_position)
	if distance > CHASE_DISTANCE or (not is_raid and CAMP.has_point(player.global_position)):
		aggro = false
	elif distance <= (110.0 if kind == "wild_boar" else 90.0):
		aggro = true
	if kind == "demon_elite" and fire_cooldown == 0.0 and aggro:
		combat.call("launch_fireball", global_position, player.global_position)
		fire_cooldown = 4.0

	var target: Node2D
	var destination: Vector2
	if aggro:
		target = player
		destination = target.global_position
	elif is_raid:
		if route_index < route.size() and global_position.distance_to(route[route_index]) <= 9.0:
			route_index += 1
		if route_index < route.size():
			destination = route[route_index]
		else:
			target = core
			destination = core.global_position
	else:
		if global_position.distance_to(patrol_target) < 5.0:
			patrol_phase = (patrol_phase + 1) % 4
			patrol_target = home + Vector2.RIGHT.rotated(patrol_phase * PI / 2.0) * 32.0
		destination = patrol_target

	var direction := global_position.direction_to(destination)
	var blocker := combat.call("barrier_ahead", global_position, direction) as Node2D
	if blocker != null:
		if is_raid:
			_begin_strike(blocker)
		else:
			patrol_target = home
		return
	var reach := 27.0 if target == core else 24.0
	if target != null and global_position.distance_to(destination) <= reach:
		_begin_strike(target)
		return
	velocity = direction * float(STATS[kind][3]) * (0.4 if not is_raid and not aggro else 1.0)
	walk_time += delta * (10.0 if is_raid or aggro else 5.0)
	if absf(direction.x) > 0.1:
		face = signf(direction.x)
	move_and_slide()
	_update_art_animation()
	if not is_raid and get_slide_collision_count() > 0 and not aggro:
		patrol_target = global_position

func _begin_strike(target: Node2D) -> void:
	if cooldown > 0.0 or target.is_queued_for_deletion():
		return
	cooldown = 1.35 if kind == "demon_elite" else 1.0
	if kind == "demon_elite":
		heavy_target = target
		heavy_point = target.global_position
		windup = 0.6
	else:
		_strike(target)

func _strike(target: Node2D) -> void:
	if target == player:
		combat.call("hit_player", int(STATS[kind][1]), global_position.direction_to(player.global_position))
	elif int(STATS[kind][2]) > 0:
		combat.emit_signal("structure_damaged", target, int(STATS[kind][2]))


func _body_transform() -> Transform2D:
	return Transform2D(0.0, Vector2(face, 1), 0.0, Vector2(0, roundf(sin(walk_time) * 1.3)))

func melee_body_outline() -> PackedVector2Array:
	if is_instance_valid(_art_sprite):
		var mirror := Transform2D.FLIP_X if _art_sprite.flip_h else Transform2D.IDENTITY
		return _art_sprite.global_transform * mirror * _skeleton_sprite_body
	var outline := _body_outlines[kind]
	return (global_transform * _body_transform()) * outline

func _draw() -> void:
	draw_set_transform(Vector2.ZERO)
	if windup > 0.0:
		var point := to_local(heavy_point)
		draw_circle(point, 32.0, Color(0.98, 0.18, 0.10, 0.20))
		draw_arc(point, 32, 0.0, TAU, 28, Color("ff7661"), 2)
		draw_arc(point, lerpf(7.0, 32.0, 1.0 - windup / 0.6), 0, TAU, 24, Color("ffac61"))
	draw_rect(Rect2(-10, 5, 22, 4), Color(0.12, 0.08, 0.10, 0.36))
	if ART_LIBRARY.external_art_enabled() and is_instance_valid(_art_sprite):
		draw_set_transform(Vector2.ZERO)
		_draw_health_bar()
		return
	draw_set_transform_matrix(_body_transform())
	var ink := Color("302a37") if flash <= 0 else Color.WHITE
	var ivory := Color("e9d6a3")
	match kind:
		"wild_boar":
			draw_rect(Rect2(-12, -6, 22, 13), ink)
			draw_rect(Rect2(-11, -5, 18, 9), _pigment("925d40"))
			draw_rect(Rect2(-7, -9, 7, 4), _pigment("674332"))
			draw_rect(Rect2(5, -3, 9, 7), _pigment("b67b53"))
			draw_rect(Rect2(10, 1, 2, 5), ivory)
			draw_rect(Rect2(8, -3, 2, 2), ink)
			draw_rect(Rect2(-8, 5, 3, 4), ink)
			draw_rect(Rect2(4, 5, 3, 4), ink)
		"skeleton":
			draw_rect(Rect2(-6, -16, 12, 10), ink)
			draw_rect(Rect2(-5, -15, 10, 7), _pigment("ede0ba"))
			draw_rect(Rect2(1, -12, 4, 2), ink)
			draw_rect(Rect2(-5, -5, 9, 8), _pigment("aa987a"))
			draw_rect(Rect2(-4, -2, 7, 1), ink)
			draw_rect(Rect2(-5, 4, 3, 5), ivory)
			draw_rect(Rect2(2, 4, 3, 5), ivory)
			draw_line(Vector2(8, 1), Vector2(11, -12), _pigment("adbbbf"), 2)
		"orc_scout":
			draw_rect(Rect2(-9, -9, 18, 15), ink)
			draw_rect(Rect2(-7, -8, 14, 12), _pigment("945536"))
			draw_rect(Rect2(-5, -16, 11, 10), _pigment("82934f"))
			draw_rect(Rect2(3, -10, 2, 4), ivory)
			draw_rect(Rect2(-7, -1, 14, 3), ink)
			draw_rect(Rect2(-8, 5, 4, 4), ink)
			draw_rect(Rect2(4, 5, 4, 4), ink)
			draw_rect(Rect2(10, -17, 2, 24), _pigment("c9a560"))
		"demon_elite":
			draw_rect(Rect2(-13, -12, 26, 20), ink)
			draw_rect(Rect2(-10, -12, 21, 15), _pigment("a64249"))
			draw_rect(Rect2(-8, -22, 17, 15), _pigment("ce6354"))
			draw_rect(Rect2(-10, -26, 4, 9), ivory)
			draw_rect(Rect2(6, -26, 4, 9), ivory)
			draw_rect(Rect2(0, -17, 9, 3), Color("ffd366"))
			draw_rect(Rect2(-10, 6, 5, 5), ink)
			draw_rect(Rect2(5, 6, 5, 5), ink)
	draw_set_transform(Vector2.ZERO)
	_draw_health_bar()

func _draw_health_bar() -> void:
	if hp < int(STATS[kind][0]) or kind == "demon_elite":
		draw_rect(Rect2(-13, -30, 26, 3), Color("3a2630"))
		draw_rect(Rect2(-13, -30, 26.0 * hp / float(STATS[kind][0]), 3), Color("fa8975"))

func _build_art_sprite() -> void:
	if not ART_LIBRARY.external_art_enabled() or kind != "skeleton" or is_instance_valid(_art_sprite):
		return
	var sheet: Texture2D = ART_LIBRARY.entity_sheet("skeleton")
	if sheet == null:
		return
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	_add_sheet_animation(frames, sheet, "idle", 0, 4.0)
	_add_sheet_animation(frames, sheet, "walk", 3, 8.0)
	_add_sheet_animation(frames, sheet, "attack", 5, 10.0, false)
	_art_sprite = AnimatedSprite2D.new()
	_art_sprite.name = "PixelArt"
	_art_sprite.sprite_frames = frames
	_art_sprite.animation = "idle"
	_art_sprite.autoplay = "idle"
	_art_sprite.scale = Vector2.ONE
	_art_sprite.position = Vector2(0, -4)
	_art_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_art_sprite.z_index = 1
	add_child(_art_sprite)

func _add_sheet_animation(frames: SpriteFrames, sheet: Texture2D, animation_name: String, row: int, fps: float, looped := true) -> void:
	frames.add_animation(animation_name)
	frames.set_animation_speed(animation_name, fps)
	frames.set_animation_loop(animation_name, looped)
	for column in 4:
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet
		atlas.region = Rect2(column * 16, row * 16, 16, 16)
		frames.add_frame(animation_name, atlas)

func _update_art_animation() -> void:
	if not is_instance_valid(_art_sprite):
		return
	_art_sprite.flip_h = face < 0.0
	var next := "attack" if windup > 0.0 else ("walk" if velocity.length_squared() > 4.0 else "idle")
	if _art_sprite.animation != next:
		_art_sprite.play(next)

func _pigment(code: String) -> Color:
	return Color.WHITE if flash > 0 else Color(code)
