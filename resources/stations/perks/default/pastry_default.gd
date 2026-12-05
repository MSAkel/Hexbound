extends StationPerk

## Pastry default perk: each Meal served here gives Gold. Was the Sweet family rule.
@export var gold_per_serve: int = 1


func on_meal_served(seg: int, meal_seg: int, tile: Hex, meal: MealCard) -> void:
	if meal_seg != seg or gold_per_serve <= 0:
		return
	meal.add_gold(tile, gold_per_serve, false)
