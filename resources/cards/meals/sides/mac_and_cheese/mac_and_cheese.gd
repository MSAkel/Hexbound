extends MealCard

## +10 Flavour for each star level above the first on the Cheese on its Station.
const CHEESE_ID := "cheese"
const FLAVOUR_PER_STAR := 10.0


func _meal_outputs(tile: Hex, _preview: bool) -> Dictionary:
	var stars := 0
	if tile != null:
		for card: TileCard in _own_station_cards(tile):
			if card.id == CHEESE_ID:
				stars += maxi(card.star_level - 1, 0)
	return {"flavour": int(round(FLAVOUR_PER_STAR * float(stars))), "additive_mult": _get_production_amount()}
