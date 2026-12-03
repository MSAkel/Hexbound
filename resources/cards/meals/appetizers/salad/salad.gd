extends MealCard

## Gains x0.75 of the Flavour the Vegetables on its Station paid this Turn.
const VEGETABLE_SHARE := 0.75


func _meal_outputs(tile: Hex, preview: bool) -> Dictionary:
	var vegetables := float(_station_flavour_for_kind(tile, TAG_VEGETABLE, preview)) if tile != null else 0.0
	return {
		"flavour": int(round(vegetables * VEGETABLE_SHARE)),
		"additive_mult": _get_production_amount(),
	}
