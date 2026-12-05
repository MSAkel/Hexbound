extends StationPerk

## Bar default perk: when this Station cooks on Turn 1 or 2 (cook order), each Fruit Ingredient here
## triggers once more after it triggers. The repeat does not repeat itself.
@export var last_turn: int = 2

## Per-Turn state: coords key -> repeats queued and not yet started / the repeat now resolving.
const PENDING_KEY := "hour_bar_default_pending"
const ACTIVE_KEY := "hour_bar_default_active"


func before_card_triggers(seg: int, tile: Hex, card: TileCard) -> void:
	if not _is_fruit(card):
		return
	var state := StationManager.get_state(seg)
	var pending: Dictionary = state.get(PENDING_KEY, {})
	var key := _key(tile)
	if int(pending.get(key, 0)) <= 0:
		return
	pending[key] = int(pending[key]) - 1
	var active: Dictionary = state.get(ACTIVE_KEY, {})
	active[key] = true
	state[ACTIVE_KEY] = active


func after_card_triggered(seg: int, tile: Hex, card: TileCard) -> void:
	if not _is_fruit(card) or tile == null or tile.map == null:
		return
	var state := StationManager.get_state(seg)
	var key := _key(tile)
	var active: Dictionary = state.get(ACTIVE_KEY, {})
	if bool(active.get(key, false)):
		active.erase(key)
		return
	var cook_turn := MealRules.cook_turn_for_segment(tile.map, seg)
	if cook_turn < 1 or cook_turn > last_turn:
		return
	var again: Array[TileCard] = [card]
	if tile.map.queue_tile_card_triggers(again, [], tile) <= 0:
		return
	var pending: Dictionary = state.get(PENDING_KEY, {})
	pending[key] = int(pending.get(key, 0)) + 1
	state[PENDING_KEY] = pending


func _is_fruit(card: TileCard) -> bool:
	return card != null and card.type == TileCard.TileCardType.INGREDIENT \
		and TileCard.matches_kind_filter(card, TileCard.TAG_FRUIT, false)


func _key(tile: Hex) -> String:
	return "%d,%d" % [tile.coordinates.x, tile.coordinates.y]
