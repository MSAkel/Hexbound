extends MealCard

## +1 Mult for each different Vegetable or Fruit card on its Station.
const MULT_PER_CARD := 1.0


func _meal_outputs(tile: Hex, _preview: bool) -> Dictionary:
	var ids := {}
	if tile != null:
		for card: TileCard in _filter_tile_cards_by_kind(_station_cards(tile), [TAG_VEGETABLE, TAG_FRUIT]):
			ids[card.id] = true
	return {"additive_mult": _get_production_amount() + MULT_PER_CARD * float(ids.size())}
