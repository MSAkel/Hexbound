extends MealCard

## +10 Flavour for each Grain or Dairy card on its Station.
const FLAVOUR_PER_CARD := 10.0


func _meal_outputs(tile: Hex, _preview: bool) -> Dictionary:
	var count := 0
	if tile != null:
		count = _filter_tile_cards_by_kind(_station_cards(tile), [TAG_GRAIN, TAG_DAIRY]).size()
	return {"flavour": int(round(FLAVOUR_PER_CARD * float(count))), "additive_mult": _get_production_amount()}


func get_trigger_preview_coords(hover_tile: Hex) -> Array[Vector2i]:
	var coords := super.get_trigger_preview_coords(hover_tile)
	coords.append_array(_coords_for_cards_by_kind(hover_tile, [TAG_GRAIN, TAG_DAIRY], QueryScope.SAME_SEGMENT))
	return coords
