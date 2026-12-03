extends MealCard

## +1 Mult for each star added to a placed card anywhere on the board this Day.
const MULT_PER_STAR := 1.0


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	return {"additive_mult": _get_production_amount() + MULT_PER_STAR * float(RunLedger.get_stars_added_today())}
