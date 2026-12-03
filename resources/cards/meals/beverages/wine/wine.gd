extends MealCard

## Mains on its Station, and Mains on Stations that cook after it served today, gain +2 Mult.
const MAIN_MULT := 2.0


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	return {"additive_mult": _get_production_amount()}


func reach_mult_for(receiver: MealCard) -> float:
	return MAIN_MULT if receiver != null and receiver.course == Course.MAIN else 0.0
