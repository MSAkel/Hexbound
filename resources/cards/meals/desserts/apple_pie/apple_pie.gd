extends MealCard

## +1 Gold when served if a Hot Chocolate was served earlier this Day.
const HOT_CHOCOLATE_ID := "hot_chocolate"
const BONUS_GOLD := 1


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	return {"additive_mult": _get_production_amount()}


func _on_served(tile: Hex) -> void:
	if _served_earlier_today_by_id(HOT_CHOCOLATE_ID) > 0:
		_add_quiet_gold(tile, BONUS_GOLD)
