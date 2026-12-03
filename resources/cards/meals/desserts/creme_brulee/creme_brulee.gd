extends MealCard

## Needs Cream and Vanilla. +12 Mult (an exception to the Meal base rule).


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	return {"additive_mult": _get_production_amount()}
