extends Node

## Shared deterministic rules for all checks. The host is the only caller during a match.
enum RollOutcome {
    CRIT_FAIL,
    FAIL,
    SUCCESS,
    CRIT_SUCCESS,
}

func check_d20(mod: int, dc: int, advantage: int = 0) -> Dictionary:
    var first_roll: int = randi_range(1, 20)
    var raw: int = first_roll
    if advantage > 0:
        var second_roll: int = randi_range(1, 20)
        raw = maxi(first_roll, second_roll)
    elif advantage < 0:
        var second_roll: int = randi_range(1, 20)
        raw = mini(first_roll, second_roll)

    return resolve_raw(raw, mod, dc)

func resolve_raw(raw: int, mod: int, dc: int) -> Dictionary:
    var total: int = raw + mod
    var outcome: RollOutcome
    if raw == 1:
        outcome = RollOutcome.CRIT_FAIL
    elif raw == 20:
        outcome = RollOutcome.CRIT_SUCCESS
    elif total >= dc:
        outcome = RollOutcome.SUCCESS
    else:
        outcome = RollOutcome.FAIL
    return {
        "raw": raw,
        "mod": mod,
        "total": total,
        "dc": dc,
        "outcome": outcome,
    }

func calc_damage(weapon_base: int, main_stat: int, target_def: int, outcome: RollOutcome, is_broken: bool) -> int:
    if outcome == RollOutcome.CRIT_FAIL or outcome == RollOutcome.FAIL:
        return 0
    var crit_mult: float = 1.5 if outcome == RollOutcome.CRIT_SUCCESS else 1.0
    var dura_mult: float = 0.5 if is_broken else 1.0
    var rolled_damage: float = float(weapon_base + main_stat * 2 + randi_range(1, 4)) * crit_mult * dura_mult
    var final_def: int = 0 if outcome == RollOutcome.CRIT_SUCCESS else maxi(0, target_def)
    return maxi(1, int(floor(rolled_damage)) - final_def)

func calc_capture_dc(base_dc: int, current_hp: int, max_hp: int, has_status: bool) -> int:
    var hp_ratio: float = clampf(float(current_hp) / maxf(1.0, float(max_hp)), 0.0, 1.0)
    return base_dc + int(round(8.0 * hp_ratio)) - (2 if has_status else 0)

func outcome_name(outcome: RollOutcome) -> String:
    match outcome:
        RollOutcome.CRIT_FAIL:
            return "大失败"
        RollOutcome.FAIL:
            return "失败"
        RollOutcome.SUCCESS:
            return "成功"
        RollOutcome.CRIT_SUCCESS:
            return "大成功"
    return "失败"