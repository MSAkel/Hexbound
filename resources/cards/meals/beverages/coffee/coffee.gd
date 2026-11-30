extends MealCard

## +1 Mult for each Meal served earlier this Day (RunLedger's Day tally, retriggered serves included).

const MULT_PER_EARLIER_MEAL := 1.0


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	# Read before this serve is recorded, so the count is the Meals served before it.
	return {"additive_mult": _get_production_amount() + MULT_PER_EARLIER_MEAL * float(RunLedger.get_dishes_plated_today())}
