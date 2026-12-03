extends MealCard

## Its Side bonus is doubled if a Soda was served earlier this Day.
const SODA_ID := "soda"
const SODA_SCALE := 2.0


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	return {"additive_mult": _get_production_amount()}


func side_bonus_amount(receiver: MealCard, tile: Hex) -> float:
	var amount := super.side_bonus_amount(receiver, tile)
	if _served_earlier_today_by_id(SODA_ID) > 0:
		amount *= SODA_SCALE
	return amount
