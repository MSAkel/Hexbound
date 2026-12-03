extends MealCard

## +3 Mult if its Station cooks on Turn 1 or 2 (cook order).
const BONUS_MULT := 3.0
const LAST_TURN := 2


func _meal_outputs(tile: Hex, _preview: bool) -> Dictionary:
	var mult := _get_production_amount()
	var turn := _cook_turn(tile)
	if turn >= 1 and turn <= LAST_TURN:
		mult += BONUS_MULT
	return {"additive_mult": mult}
