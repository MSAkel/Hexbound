extends MealCard

## +1 Mult for each Meat on its Station.
const MULT_PER_MEAT := 1.0


func _meal_outputs(tile: Hex, _preview: bool) -> Dictionary:
	var meats := _count_station_cards_by_kind(tile, TAG_MEAT) if tile != null else 0
	return {"additive_mult": _get_production_amount() + MULT_PER_MEAT * float(meats)}


func get_trigger_preview_coords(hover_tile: Hex) -> Array[Vector2i]:
	var coords := super.get_trigger_preview_coords(hover_tile)
	coords.append_array(_coords_for_cards_by_kind(hover_tile, TAG_MEAT, QueryScope.SAME_SEGMENT))
	return coords
