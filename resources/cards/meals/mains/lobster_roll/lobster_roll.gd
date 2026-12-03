extends MealCard

## +25 Flavour for each Garnish stack on the Ingredients of its Station.
const FLAVOUR_PER_STACK := 25.0


func _meal_outputs(tile: Hex, _preview: bool) -> Dictionary:
	var stacks := 0
	if tile != null:
		for card: TileCard in _own_station_cards(tile):
			if card.type == TileCardType.INGREDIENT:
				stacks += card.garnish_stacks
	return {"flavour": int(round(FLAVOUR_PER_STACK * float(stacks))), "additive_mult": _get_production_amount()}
