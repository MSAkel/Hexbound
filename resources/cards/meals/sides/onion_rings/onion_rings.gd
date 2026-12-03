extends MealCard

## +15 Flavour for each extra trigger a Deep Fryer on its Station gives this Turn.
const FLAVOUR_PER_FRY := 15.0


func _meal_outputs(tile: Hex, preview: bool) -> Dictionary:
	return {
		"flavour": int(round(FLAVOUR_PER_FRY * float(_deep_fryer_triggers(tile, preview)))),
		"additive_mult": _get_production_amount(),
	}
