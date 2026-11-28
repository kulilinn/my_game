extends Resource
class_name CropData

## Compatibility wrapper for the original farm data model.
## New systems can use crop_id and seed_item while old callers keep crop_name/output_item.
@export var crop_id: String = ""
@export var crop_name: String = ""
@export var mature_seconds: float = 10.0
@export var output_item: String = ""
@export var output_amount: int = 1
@export var seed_item: String = ""
@export var seed_return_amount: int = 1
@export var water_required: bool = true
@export var growth_stages: int = 1

func _init(p_crop_name: String = "", p_mature_seconds: float = 10.0, p_output_item: String = "", p_output_amount: int = 1) -> void:
    crop_id = p_output_item if p_output_item != "" else p_crop_name
    crop_name = p_crop_name
    mature_seconds = maxf(0.0, p_mature_seconds)
    output_item = p_output_item
    output_amount = maxi(1, p_output_amount)
    seed_item = "%s_seed" % crop_id if crop_id != "" else ""
