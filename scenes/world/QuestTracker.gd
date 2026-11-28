extends Node

signal changed
signal reward_granted(items: Dictionary)

# Keep lifetime action counts so work finished before a quest unlocks still counts.
const STAGES := [
	["安身立命", [
		["talk/dwarf", 1, "在核心西侧与格林交谈"], ["build/workbench", 1, "建造工作台"],
		["craft/stone_axe", 1, "制作石斧"], ["craft/stone_pickaxe", 1, "制作石镐"], ["craft/wood_club", 1, "制作木棒"]]],
	["填饱肚子", [
		["craft/fishing_rod", 1, "用木材和兽皮制作鱼竿"], ["catch/fish", 1, "在南岸钓一条鱼"],
		["eat/cooked_fish", 1, "在核心烤鱼并食用"]]],
	["废墟拾遗", [["collect/essence", 2, "从东部废墟收集魔法精华"]]],
	["重燃前哨", [["repair/camp_core", 1, "交付木材 10、石材 8、精华 2 修复核心"]]],
	["开垦与狩猎", [
		["harvest", 1, "浇水后收获一批作物"], ["kill/wild_boar", 1, "在西北森林猎杀野猪"],
		["craft/heal_potion", 1, "用两份草药制作止血药水"]]],
	["构筑防线", [
		["craft/short_sword", 1, "制作铁短剑"], ["build/storage", 1, "建造仓库"],
		["build/wood_wall", 4, "建造木墙"], ["build/wood_gate", 1, "建造木门"], ["build/watchtower", 1, "建造箭塔"]]],
	["熬过初夜", [["night/1", 1, "守住第一夜"], ["night/2", 1, "守住第二夜"]]],
	["边境凯歌", [["night/3", 1, "守住第三夜的魔族总攻"]]],
]

var stage := 0
var counts: Dictionary = {}

func record(event: String, id: String = "", amount: int = 1) -> void:
	if amount <= 0 or stage >= STAGES.size():
		return
	var key := event if event == "harvest" or id.is_empty() else "%s/%s" % [event, id]
	counts[key] = int(counts.get(key, 0)) + amount
	var previous_stage := stage
	while stage < STAGES.size() and _next_requirement().is_empty():
		stage += 1
	if previous_stage == 0 and stage > 0:
		reward_granted.emit({"wheat_seed": 3, "herb_seed": 2})
	changed.emit()

func _next_requirement() -> Array:
	for requirement: Array in STAGES[stage][1]:
		if int(counts.get(requirement[0], 0)) < int(requirement[1]):
			return requirement
	return []

func summary() -> String:
	if stage >= STAGES.size():
		return "八项主线已完成 · 可继续经营前哨"
	var requirement := _next_requirement()
	var progress := ""
	if int(requirement[1]) > 1:
		progress = "（%d/%d）" % [int(counts.get(requirement[0], 0)), requirement[1]]
	return "%d/8　%s\n%s%s" % [stage + 1, STAGES[stage][0], requirement[2], progress]
