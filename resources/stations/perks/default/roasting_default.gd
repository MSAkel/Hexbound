extends StationPerk

## Roasting default perk: Meals here gain +Mult for each Turn this Day before this Station cooks
## (cook order, so Reverse Service counts).
@export var mult_per_turn_before: float = 2.0


func meal_additive_mult(seg: int, tile: Hex, _meal: MealCard, _preview: bool) -> float:
	if tile == null or tile.map == null:
		return 0.0
	return mult_per_turn_before * float(MealRules.turns_before_cook(tile.map, seg))
