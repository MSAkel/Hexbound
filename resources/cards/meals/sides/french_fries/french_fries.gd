extends MealCard

## Needs Potato and a Seasoning. +1 Mult, plus +2 Mult for each Meat or Seafood dish being served
## on the stations either side of its own.

const MULT_PER_MEAT_OR_SEAFOOD := 2.0


func _meal_outputs(tile: Hex, _preview: bool) -> Dictionary:
	var mult := _get_production_amount() + MULT_PER_MEAT_OR_SEAFOOD * float(_serving_neighbour_meat_or_seafood(tile).size())
	return {"additive_mult": mult}


func get_trigger_preview_coords(hover_tile: Hex) -> Array[Vector2i]:
	var coords := super.get_trigger_preview_coords(hover_tile)
	coords.append_array(_coords_for_placed_tile_cards(hover_tile, _meals_as_tile_cards(_serving_neighbour_meat_or_seafood(hover_tile))))
	return coords


func _serving_neighbour_meat_or_seafood(tile: Hex) -> Array[MealCard]:
	var dishes: Array[MealCard] = []
	for meal: MealCard in _neighbour_station_meals(tile, true):
		if meal.is_meat_or_seafood():
			dishes.append(meal)
	return dishes
