extends MealCard

## +3 Mult. On every trigger with its recipe complete it Garnishes itself once for each different
## Seafood on its Station (the Garnish stack cap still applies).
const BONUS_MULT := 3.0


func _before_trigger(tile: Hex) -> void:
	if not is_recipe_ready(tile):
		return
	for _i in _different_seafood(tile):
		if not add_garnish():
			break


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	return {"additive_mult": _get_production_amount() + BONUS_MULT}


func _different_seafood(tile: Hex) -> int:
	var ids := {}
	for card: TileCard in _filter_tile_cards_by_kind(_station_cards(tile), TAG_SEAFOOD):
		ids[card.id] = true
	return ids.size()
