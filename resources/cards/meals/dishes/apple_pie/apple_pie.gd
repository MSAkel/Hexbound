extends MealCard

## Needs Apple and Sugar. +2 Mult, plus +4 Mult while a Coffee is placed on any station.

const COFFEE_ID := "coffee"
const COFFEE_MULT := 4.0


func _meal_outputs(tile: Hex, _preview: bool) -> Dictionary:
	var mult := _get_production_amount()
	if _has_coffee(tile):
		mult += COFFEE_MULT
	return {"additive_mult": mult}


func get_trigger_preview_coords(hover_tile: Hex) -> Array[Vector2i]:
	var coords := super.get_trigger_preview_coords(hover_tile)
	coords.append_array(_coords_for_placed_tile_cards(hover_tile, _coffees(hover_tile)))
	return coords


func _has_coffee(tile: Hex) -> bool:
	return not _coffees(tile).is_empty()


func _coffees(tile: Hex) -> Array[TileCard]:
	var coffees: Array[TileCard] = []
	if tile == null or tile.map == null:
		return coffees
	for card: TileCard in _get_all_placed_tile_cards(tile, TileCardType.MEAL):
		if card.id == COFFEE_ID:
			coffees.append(card)
	return coffees
