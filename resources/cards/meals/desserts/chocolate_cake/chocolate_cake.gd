extends MealCard

## +2 Mult for each different Sweet card on its Station.
const MULT_PER_SWEET := 2.0


func _meal_outputs(tile: Hex, _preview: bool) -> Dictionary:
	var ids := {}
	if tile != null:
		for card: TileCard in _filter_tile_cards_by_kind(_station_cards(tile), TAG_SWEET):
			ids[card.id] = true
	return {"additive_mult": _get_production_amount() + MULT_PER_SWEET * float(ids.size())}
