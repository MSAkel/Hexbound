extends MealCard

## +3 Mult if its Station cooks on Turn 1 (cook order).
const BONUS_MULT := 3.0


func _meal_outputs(tile: Hex, _preview: bool) -> Dictionary:
	var mult := _get_production_amount()
	if _cook_turn(tile) == 1:
		mult += BONUS_MULT
	return {"additive_mult": mult}
