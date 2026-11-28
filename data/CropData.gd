extends Resource
class_name CropData

@export var crop_name: String = ""
@export var mature_seconds: float = 10.0
@export var output_item: String = ""
@export var output_amount: int = 1

func _init(p_crop_name: String = "", p_mature_seconds: float = 10.0, p_output_item: String = "", p_output_amount: int = 1) -> void:
    crop_name = p_crop_name
    mature_seconds = p_mature_seconds
    output_item = p_output_item
    output_amount = p_output_amount
