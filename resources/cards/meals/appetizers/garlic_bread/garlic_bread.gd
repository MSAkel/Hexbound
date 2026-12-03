extends MealCard

## +1 Mult for each Seasoning on its Station; a Garlic counts twice.
const MULT_PER_SEASONING := 1.0
const GARLIC_ID := "garlic"


func _meal_outputs(tile: Hex, _preview: bool) -> Dictionary:
	var count := 0
	if tile != null:
		for card: TileCard in _filter_tile_cards_by_kind(_station_cards(tile), TAG_SEASONING):
			count += 2 if card.id == GARLIC_ID else 1
	return {"additive_mult": _get_production_amount() + MULT_PER_SEASONING * float(count)}


func get_trigger_preview_coords(hover_tile: Hex) -> Array[Vector2i]:
	var coords := super.get_trigger_preview_coords(hover_tile)
	coords.append_array(_coords_for_cards_by_kind(hover_tile, TAG_SEASONING, QueryScope.SAME_SEGMENT))
	return coords
