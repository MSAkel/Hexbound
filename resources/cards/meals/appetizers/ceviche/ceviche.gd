extends MealCard

## While its recipe is complete, each time the Lemon on its Station triggers it Garnishes the next two
## Seafood after it in trigger order on that Station. A retrigger is a trigger, so it Garnishes again.
const LEMON_ID := "lemon"
const SEAFOOD_TARGETS := 2


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	return {"additive_mult": _get_production_amount()}


func on_station_card_triggered(meal_tile: Hex, card_tile: Hex, card: TileCard) -> void:
	if card.id != LEMON_ID or not is_serving(meal_tile):
		return
	var garnished := 0
	var own := _own_station_cards(meal_tile)
	for target: TileCard in card._get_next_tile_cards_in_trigger_order(card_tile, 99):
		if garnished >= SEAFOOD_TARGETS:
			break
		if target not in own:
			continue
		if target.type != TileCardType.INGREDIENT or not target.has_ingredient_tag(TAG_SEAFOOD):
			continue
		if StationManager.garnish_from(card_tile, card, target):
			garnished += 1


func get_trigger_preview_coords(hover_tile: Hex) -> Array[Vector2i]:
	var coords := super.get_trigger_preview_coords(hover_tile)
	coords.append_array(_coords_for_cards_by_kind(hover_tile, TAG_SEAFOOD, QueryScope.SAME_SEGMENT))
	return coords
