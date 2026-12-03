extends MealCard

## Its Appetizer course rule (its own +Mult and what later Mains gain) is doubled while a Meal whose
## recipe names Pasta is placed anywhere on the board.
const PASTA_ID := "pasta"
const PASTA_SCALE := 2.0


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	return {"additive_mult": _get_production_amount()}


func appetizer_bonus_scale(tile: Hex) -> float:
	return PASTA_SCALE if not _pasta_meals(tile).is_empty() else 1.0


func get_trigger_preview_coords(hover_tile: Hex) -> Array[Vector2i]:
	var coords := super.get_trigger_preview_coords(hover_tile)
	coords.append_array(_coords_for_placed_tile_cards(hover_tile, _pasta_meals(hover_tile)))
	return coords


func _pasta_meals(tile: Hex) -> Array[TileCard]:
	var found: Array[TileCard] = []
	if tile == null or tile.map == null:
		return found
	for card: TileCard in _get_all_placed_tile_cards(tile, TileCardType.MEAL):
		var meal := card as MealCard
		if meal != null and PASTA_ID in meal.recipe_required_card_ids:
			found.append(card)
	return found
