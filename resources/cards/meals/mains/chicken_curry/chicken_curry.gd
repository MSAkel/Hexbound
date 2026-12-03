extends MealCard

## When served, every Seasoning on its Station triggers again; Chili Flakes triggers twice.
const CHILI_ID := "chili_flakes"


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	return {"additive_mult": _get_production_amount()}


func _on_served(tile: Hex) -> void:
	var again: Array[TileCard] = []
	for card: TileCard in _filter_tile_cards_by_kind(_own_station_cards(tile), TAG_SEASONING):
		if not card.is_active:
			continue
		again.append(card)
		if card.id == CHILI_ID:
			again.append(card)
	if not again.is_empty():
		tile.map.queue_tile_card_triggers(again, [], tile)


func get_trigger_preview_coords(hover_tile: Hex) -> Array[Vector2i]:
	var coords := super.get_trigger_preview_coords(hover_tile)
	coords.append_array(_coords_for_cards_by_kind(hover_tile, TAG_SEASONING, QueryScope.SAME_SEGMENT))
	return coords
