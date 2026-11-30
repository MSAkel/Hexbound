extends MealCard

## Needs 2 Seasonings. +3 Mult for each Salad served on the stations either side of its own.

const MULT_PER_SALAD := 3.0


func _meal_outputs(tile: Hex, _preview: bool) -> Dictionary:
	return {"additive_mult": _get_production_amount() + MULT_PER_SALAD * float(_neighbour_salads(tile).size())}


func get_trigger_preview_coords(hover_tile: Hex) -> Array[Vector2i]:
	var coords := super.get_trigger_preview_coords(hover_tile)
	coords.append_array(_coords_for_placed_tile_cards(hover_tile, _neighbour_salads(hover_tile)))
	return coords


func _neighbour_salads(tile: Hex) -> Array[TileCard]:
	var salads: Array[TileCard] = []
	for meal: MealCard in _neighbour_station_meals(tile, true):
		if meal.meal_category == MealCategory.SALAD:
			salads.append(meal)
	return salads
