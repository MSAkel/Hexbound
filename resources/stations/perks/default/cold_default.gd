extends StationPerk

## Cold default perk: Meals here gain Flavour for each different Ingredient kind on this Station.
## Was the Vegetable family rule.
@export var flavour_per_kind: float = 10.0


func meal_flavour(_seg: int, tile: Hex, meal: MealCard, _preview: bool) -> float:
	return flavour_per_kind * float(meal._station_ingredient_kinds(tile).size())
