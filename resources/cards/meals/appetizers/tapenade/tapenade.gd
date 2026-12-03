extends MealCard

## Each serve leaves the next Station (board position) +1 Mult for each different Ingredient kind on
## it, added to that Station when it starts cooking. It goes on the Station, not on a Meal.
const MULT_PER_KIND := 1.0


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	return {"additive_mult": _get_production_amount()}


func gives_to_next_station() -> bool:
	return true


func _leave_next_station_gift(_tile: Hex, target: int) -> void:
	RunLedger.add_next_station_gift(target, id, "station", _activation_output_scale)


func next_station_mult(map: HexTileMap, segment: int) -> float:
	var kinds := {}
	for card: TileCard in map.get_regular_tile_cards(segment):
		if card.type != TileCardType.INGREDIENT:
			continue
		for tag: StringName in card.get_kind_tags():
			if tag in RECIPE_INGREDIENT_TAGS:
				kinds[tag] = true
	return MULT_PER_KIND * float(kinds.size())
