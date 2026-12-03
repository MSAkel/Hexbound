extends MealCard

## +2 Mult for each Turn this Day before its Station cooks (cook order).
const MULT_PER_TURN := 2.0


func _meal_outputs(tile: Hex, _preview: bool) -> Dictionary:
	return {"additive_mult": _get_production_amount() + MULT_PER_TURN * float(_turns_before_cook(tile))}
