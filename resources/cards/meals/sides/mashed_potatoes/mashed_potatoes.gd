extends MealCard

## Its Side bonus gains +1 Mult for each Turn this Day before its Station cooks (cook order).
const MULT_PER_TURN := 1.0


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	return {"additive_mult": _get_production_amount()}


func side_bonus_amount(receiver: MealCard, tile: Hex) -> float:
	return super.side_bonus_amount(receiver, tile) + MULT_PER_TURN * float(_turns_before_cook(tile))
