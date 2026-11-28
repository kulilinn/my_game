extends Node2D

# A stone hearth, rebuilt with a bronze rim and a living coal after the repair.
const PALETTE := {
	"#": Color("#273333"), "s": Color("#67706b"), "S": Color("#abb2a3"),
	"m": Color("#85956a"), "c": Color("#835339"), "C": Color("#d79b5d"),
	"r": Color("#d25838"), "o": Color("#ff974b"), "y": Color("#ffe182")
}
const BASE := [
	"    #############    ",
	"  ##SSSss#SSSSSss##  ",
	" #SSssss#####ssSSSs# ",
	" #sss###     ###sss# ",
	"##ss#           #ss##",
	"#SSs#           #SSs#",
	"#sss##         ##sss#",
	"##sss###########sss##",
	" #SSSsss#SSSss#SSss# ",
	" ##sssss#sssss#sss## ",
	"   ###############   "
]
const RUIN := ["  m##     #  ", "  ssm#   #s  ", " ##ssm###sS# ", "#ssm#ss#sss##", " ######  ### "]
const HEARTH := ["  Cc     cC  ", "  CoorryooC  ", " CCCCCCCCCCC ", " #ccccccccc# ", "  #########  "]
const FLAMES := [
	["    o   ", "    yo  ", " r oyoo ", " rooyyo ", "rooyyyoo", " oroyoor"],
	["   o    ", "  oo   o", "  oyo ro", " ooyyorr", "rooyyyo ", " oryyoor"]
]
var repaired := false
var burning := false
var flicker := 0.0
var flame_frame := 0

func _ready() -> void:
	global_position = get_node("../../Markers/CoreMarker").global_position
	set_process(false)

func set_state(core_repaired: bool, raid_active: bool) -> void:
	var lit := core_repaired and raid_active
	if repaired == core_repaired and burning == lit:
		return
	repaired = core_repaired
	burning = lit
	set_process(burning)
	queue_redraw()

func _process(delta: float) -> void:
	flicker += delta
	if flicker >= 0.16:
		flicker = fmod(flicker, 0.16)
		flame_frame = 1 - flame_frame
		queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(-19, 4, 40, 6), Color("#28352f"))
	_pixels(BASE, Vector2(-21, -14))
	_pixels(HEARTH if repaired else RUIN, Vector2(-13, -16))
	if burning:
		_pixels(FLAMES[flame_frame], Vector2(-8, -26))

func _pixels(rows: Array, origin: Vector2) -> void:
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			var pixel := row.substr(x, 1)
			if pixel != " ":
				draw_rect(Rect2(origin + Vector2(x, y) * 2, Vector2(2, 2)), PALETTE[pixel])
