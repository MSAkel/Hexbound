extends StationPerk

## Sauce default perk: the first Kitchenware to trigger here each Turn gives a Garnish to a Meal on
## the next Station (board position): the first one in Meal slot order that can take one.
@export var stacks: int = 1

const DONE_KEY := "hour_sauce_default_done"


func after_card_triggered(seg: int, tile: Hex, card: TileCard) -> void:
	if card == null or card.type != TileCard.TileCardType.KITCHENWARE or tile == null or tile.map == null:
		return
	var state := StationManager.get_state(seg)
	if bool(state.get(DONE_KEY, false)):
		return
	state[DONE_KEY] = true
	var target_seg := MealRules.next_station(tile.map, seg)
	if target_seg < 0:
		return
	for hex: Hex in MealRules.meals_on_segment(tile.map, target_seg):
		var meal := hex.active_tile_card as MealCard
		if meal == null or meal.garnish_stacks >= StaffManager.max_garnish_stacks_for(meal):
			continue
		StationManager.garnish_from(tile, card, meal, stacks)
		return
