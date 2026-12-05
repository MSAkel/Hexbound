extends StationPerk

## Grilling default perk: Meals here gain a share of the Flavour their recipe Ingredients on this
## Station paid this Turn (their chips before they fire). Was the Meat family rule.
@export var recipe_flavour_share: float = 0.5


func meal_flavour(_seg: int, tile: Hex, meal: MealCard, preview: bool) -> float:
	var own := meal._own_station_cards(tile)
	var total := 0
	for card: TileCard in meal.claimed_recipe_cards(tile):
		if card in own:
			total += meal._card_flavour(tile, card, preview)
	return recipe_flavour_share * float(total)
