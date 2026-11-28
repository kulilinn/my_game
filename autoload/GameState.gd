extends Node

## Shared match state. Mutating methods are intended to run on the host.
enum Phase {
    CAMP,
    DUNGEON,
    BATTLE,
}

signal farm_changed(farm_state: Array[Dictionary])
signal inventory_changed(items: Dictionary)
signal phase_changed(new_phase: int)
signal party_changed(slots: Array[Dictionary])
signal loot_changed(items: Array[Dictionary])
signal world_state_changed(state: Dictionary)

# P0 frontier runtime state. The original camp, dungeon and battle fields
# remain below for backwards compatibility with the existing multiplayer demo.
var day: int = 1
var time: float = 0.0
var world_phase: String = "morning"
var player_state: Dictionary = {
    "health": 100.0,
    "max_health": 100.0,
    "stamina": 100.0,
    "max_stamina": 100.0,
    "facing": Vector2.DOWN,
    "selected_tool": "wood_club",
}
var resource_nodes: Array[Dictionary] = []
var placed_buildings: Array[Dictionary] = []
var raid_state: Dictionary = {
    "night": 0,
    "active": false,
    "enemies_remaining": 0,
    "core_health": 300,
}
var quest_flags: Dictionary = {}

var phase: int = Phase.CAMP
var farm_plots: Array[Dictionary] = []
var inventory: Dictionary = {
	"wood": 0,
	"stone": 0,
	"ore": 0,
	"fish": 0,
	"meat": 0,
	"pelt": 0,
	"essence": 0,
	"wheat": 0,
	"herb": 0,
	"wheat_seed": 0,
	"herb_seed": 0,
    "healing_herb": 0,
    "mana_mushroom": 0,
    "lure_fruit": 0,
}
var loot: Array[Dictionary] = []
var party_slots: Array[Dictionary] = []
var battle_state: Dictionary = {
    "turn": 0,
    "active_enemy": 0,
    "enemies": [],
    "logs": [],
}

var crops: Dictionary = {}
var equipment: Dictionary = {}
var monsters: Dictionary = {}
var _sync_elapsed: float = 0.0

func _ready() -> void:
    _build_demo_data()
    _initialize_farm()
    _initialize_party()
    _emit_world_state()

func set_world_clock(new_day: int, new_time: float, new_phase: String) -> void:
    if not _is_authority():
        return
    day = maxi(1, new_day)
    time = maxf(0.0, new_time)
    world_phase = new_phase
    _emit_world_state()

func update_player_state(values: Dictionary) -> void:
    if not _is_authority():
        return
    for key: String in values.keys():
        player_state[key] = values[key]
    _emit_world_state()

func set_raid_state(values: Dictionary) -> void:
    if not _is_authority():
        return
    for key: String in values.keys():
        raid_state[key] = values[key]
    _emit_world_state()

func set_quest_flag(flag: String, value: Variant = true) -> void:
    if not _is_authority() or flag.is_empty():
        return
    quest_flags[flag] = value
    _emit_world_state()

func _emit_world_state() -> void:
    world_state_changed.emit({
        "day": day,
        "time": time,
        "phase": world_phase,
        "player_state": player_state.duplicate(true),
        "resource_nodes": resource_nodes.duplicate(true),
        "placed_buildings": placed_buildings.duplicate(true),
        "raid_state": raid_state.duplicate(true),
        "quest_flags": quest_flags.duplicate(true),
    })

func _process(delta: float) -> void:
    if not _is_authority():
        return
    _sync_elapsed += delta
    var changed: bool = false
    var now: float = _now_seconds()
    for index in farm_plots.size():
        var plot: Dictionary = farm_plots[index]
        if String(plot.get("status", "empty")) == "growing" and now >= float(plot.get("ready_at", 0.0)):
            plot["status"] = "ready"
            farm_plots[index] = plot
            changed = true
    if changed:
        _broadcast_farm_state()
    if _sync_elapsed >= 1.0:
        _sync_elapsed = 0.0
        _broadcast_farm_state()

func _is_authority() -> bool:
    return multiplayer.multiplayer_peer == null or multiplayer.is_server()

func _now_seconds() -> float:
    return float(Time.get_ticks_msec()) / 1000.0

func _build_demo_data() -> void:
    crops = {
        "healing_herb": CropData.new("回血草", 10.0, "healing_herb", 1),
        "mana_mushroom": CropData.new("魔力菇", 18.0, "mana_mushroom", 1),
        "lure_fruit": CropData.new("诱捕果", 24.0, "lure_fruit", 1),
    }
    equipment = {
        "sword_shield": EquipData.new("剑盾", "坚守", 7, 100, true),
        "twin_blades": EquipData.new("双刃", "连击", 9, 90, true),
        "staff": EquipData.new("法杖", "奥术", 8, 80, false),
        "holy_icon": EquipData.new("圣徽", "祈告", 6, 110, false),
    }
    monsters = {
        "goblin": MonsterData.new("哥布林", 30, 11, 2, 12, false),
        "slime": MonsterData.new("史莱姆", 36, 9, 3, 13, false),
        "mimic": MonsterData.new("拟态怪", 48, 13, 4, 15, false),
        "young_owlbear": MonsterData.new("幼年枭熊", 90, 15, 6, 18, true),
    }

func _initialize_farm() -> void:
    farm_plots.clear()
    for index in 9:
        farm_plots.append({
            "index": index,
            "status": "empty",
            "crop_key": "",
            "planted_at": 0.0,
            "ready_at": 0.0,
        })

func _initialize_party() -> void:
    party_slots.clear()
    for index in 4:
        party_slots.append({
            "slot": index,
            "peer_id": 0,
            "name": "空位",
            "is_pet": false,
            "hp": 0,
            "max_hp": 0,
            "weapon": "sword_shield",
            "weapon_durability": 100,
        })

func interact_farm(index: int, peer_id: int, crop_key: String = "healing_herb") -> Dictionary:
    if not _is_authority():
        return {"ok": false, "message": "Host authority required"}
    if index < 0 or index >= farm_plots.size():
        return {"ok": false, "message": "Invalid plot"}
    var plot: Dictionary = farm_plots[index]
    var status: String = String(plot.get("status", "empty"))
    if status == "empty":
        var crop: CropData = crops.get(crop_key, crops["healing_herb"]) as CropData
        var now: float = _now_seconds()
        plot["status"] = "growing"
        plot["crop_key"] = crop_key
        plot["planted_at"] = now
        plot["ready_at"] = now + crop.mature_seconds
        farm_plots[index] = plot
        _broadcast_farm_state()
        return {"ok": true, "action": "planted", "index": index, "seconds": crop.mature_seconds, "peer_id": peer_id}
    if status == "growing" and _now_seconds() >= float(plot.get("ready_at", 0.0)):
        status = "ready"
        plot["status"] = status
    if status == "ready":
        var ready_crop: CropData = crops.get(String(plot.get("crop_key", "healing_herb")), crops["healing_herb"]) as CropData
        var item_key: String = ready_crop.output_item
        inventory[item_key] = int(inventory.get(item_key, 0)) + ready_crop.output_amount
        plot["status"] = "empty"
        plot["crop_key"] = ""
        plot["planted_at"] = 0.0
        plot["ready_at"] = 0.0
        farm_plots[index] = plot
        _broadcast_farm_state()
        _broadcast_inventory()
        return {"ok": true, "action": "harvested", "index": index, "item": item_key, "amount": ready_crop.output_amount, "peer_id": peer_id}
    var remaining: int = maxi(0, int(ceil(float(plot.get("ready_at", 0.0)) - _now_seconds())))
    return {"ok": false, "action": "growing", "index": index, "remaining": remaining}

@rpc("any_peer", "reliable")
func request_farm_interaction(index: int, crop_key: String = "healing_herb") -> void:
    if not _is_authority():
        return
    interact_farm(index, multiplayer.get_remote_sender_id(), crop_key)

func get_plot(index: int) -> Dictionary:
    if index < 0 or index >= farm_plots.size():
        return {}
    return farm_plots[index].duplicate(true)

func get_crop(crop_key: String) -> CropData:
    return crops.get(crop_key, crops["healing_herb"]) as CropData

func add_loot(item_key: String, amount: int = 1) -> void:
    if not _is_authority():
        return
    if amount <= 0:
        return
    loot.append({"item": item_key, "amount": amount})
    _broadcast_loot()

func clear_loot() -> void:
    if not _is_authority():
        return
    loot.clear()
    _broadcast_loot()

func return_to_camp_with_loot() -> void:
    if not _is_authority():
        return
    for entry: Dictionary in loot:
        var item_key: String = String(entry.get("item", ""))
        inventory[item_key] = int(inventory.get(item_key, 0)) + int(entry.get("amount", 0))
    loot.clear()
    _broadcast_inventory()
    _broadcast_loot()
    set_phase(Phase.CAMP)

func apply_defeat_penalty() -> void:
    if not _is_authority():
        return
    loot.clear()
    _broadcast_loot()
    for slot: Dictionary in party_slots:
        var current: int = int(slot.get("weapon_durability", 100))
        slot["weapon_durability"] = maxi(0, int(floor(float(current) * 0.7)))
    _broadcast_party()
    set_phase(Phase.CAMP)

func set_phase(new_phase: int) -> void:
    if not _is_authority():
        return
    phase = new_phase
    phase_changed.emit(phase)
    if multiplayer.multiplayer_peer != null:
        rpc("rpc_apply_phase", phase)

@rpc("authority", "call_local", "reliable")
func rpc_apply_phase(new_phase: int) -> void:
    phase = new_phase
    phase_changed.emit(phase)

func register_party_member(peer_id: int, player_name: String, is_pet: bool = false, hp: int = 30, max_hp: int = 30) -> int:
    if not _is_authority():
        return -1
    for index in party_slots.size():
        if int(party_slots[index].get("peer_id", 0)) == peer_id and not is_pet:
            party_slots[index]["name"] = player_name
            party_slots[index]["hp"] = hp
            party_slots[index]["max_hp"] = max_hp
            _broadcast_party()
            return index
    for index in party_slots.size():
        if int(party_slots[index].get("peer_id", 0)) == 0:
            party_slots[index] = {
                "slot": index,
                "peer_id": peer_id,
                "name": player_name,
                "is_pet": is_pet,
                "hp": hp,
                "max_hp": max_hp,
                "weapon": "sword_shield",
                "weapon_durability": 100,
            }
            _broadcast_party()
            return index
    return -1

func add_pet_to_party(pet_name: String, hp: int, max_hp: int) -> int:
    return register_party_member(-1, pet_name, true, hp, max_hp)

func damage_player_durability(peer_id: int, amount: int) -> void:
    if not _is_authority() or amount <= 0:
        return
    for slot: Dictionary in party_slots:
        if int(slot.get("peer_id", 0)) == peer_id:
            slot["weapon_durability"] = maxi(0, int(slot.get("weapon_durability", 100)) - amount)
    _broadcast_party()

func _broadcast_farm_state() -> void:
    farm_changed.emit(farm_plots)
    if multiplayer.multiplayer_peer != null and multiplayer.is_server():
        var snapshot: Array[Dictionary] = []
        var now: float = _now_seconds()
        for plot: Dictionary in farm_plots:
            var copy: Dictionary = plot.duplicate(true)
            if String(copy.get("status", "empty")) == "growing":
                copy["remaining"] = maxf(0.0, float(copy.get("ready_at", 0.0)) - now)
            snapshot.append(copy)
        rpc("rpc_apply_farm_state", snapshot)

@rpc("authority", "call_local", "reliable")
func rpc_apply_farm_state(state: Array[Dictionary]) -> void:
    farm_plots.clear()
    var now: float = _now_seconds()
    for entry: Dictionary in state:
        var copy: Dictionary = entry.duplicate(true)
        if copy.has("remaining") and String(copy.get("status", "empty")) == "growing":
            copy["ready_at"] = now + float(copy.get("remaining", 0.0))
        farm_plots.append(copy)
    farm_changed.emit(farm_plots)

func _broadcast_inventory() -> void:
    inventory_changed.emit(inventory)
    if multiplayer.multiplayer_peer != null and multiplayer.is_server():
        rpc("rpc_apply_inventory", inventory)

@rpc("authority", "call_local", "reliable")
func rpc_apply_inventory(items: Dictionary) -> void:
    inventory = items.duplicate(true)
    inventory_changed.emit(inventory)

func _broadcast_loot() -> void:
    loot_changed.emit(loot)
    if multiplayer.multiplayer_peer != null and multiplayer.is_server():
        rpc("rpc_apply_loot", loot.duplicate(true))

@rpc("authority", "call_local", "reliable")
func rpc_apply_loot(items: Array[Dictionary]) -> void:
    loot.clear()
    for entry: Dictionary in items:
        loot.append(entry.duplicate(true))
    loot_changed.emit(loot)

func _broadcast_party() -> void:
    party_changed.emit(party_slots)
    if multiplayer.multiplayer_peer != null and multiplayer.is_server():
        rpc("rpc_apply_party", party_slots.duplicate(true))

@rpc("authority", "call_local", "reliable")
func rpc_apply_party(slots: Array[Dictionary]) -> void:
    party_slots.clear()
    for entry: Dictionary in slots:
        party_slots.append(entry.duplicate(true))
    party_changed.emit(party_slots)

