extends StationPerk

## Fish default perk: Meals here gain +Mult for each Garnish stack on this Station (Meals included).
## Was the Seafood family rule.
@export var mult_per_garnish: float = 1.0


func meal_additive_mult(_seg: int, tile: Hex, meal: MealCard, _preview: bool) -> float:
	return mult_per_garnish * float(meal._station_garnish_stacks(tile))
