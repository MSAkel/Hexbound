extends MealCard

## +1 Mult for each Meal served earlier this Day (every serve counts, retriggers included).
const MULT_PER_SERVE := 1.0


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	var serves := RunLedger.get_serves_today().size()
	return {"additive_mult": _get_production_amount() + MULT_PER_SERVE * float(serves)}
