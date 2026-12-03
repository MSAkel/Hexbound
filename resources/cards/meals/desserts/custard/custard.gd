extends MealCard

## +1 Mult for each Sweet or Dairy card on its Station.
const MULT_PER_CARD := 1.0


func _meal_outputs(tile: Hex, _preview: bool) -> Dictionary:
	var count := 0
	if tile != null:
		count = _filter_tile_cards_by_kind(_station_cards(tile), [TAG_SWEET, TAG_DAIRY]).size()
	return {"additive_mult": _get_production_amount() + MULT_PER_CARD * float(count)}
