extends MealCard

## Each serve leaves +2 Mult for every Meal on the next Station (board position). It goes on those
## Meals, so their Garnish boosts it.
const MEAL_MULT := 2.0


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	return {"additive_mult": _get_production_amount()}


func gives_to_next_station() -> bool:
	return true


func _leave_next_station_gift(_tile: Hex, target: int) -> void:
	RunLedger.add_next_station_gift(target, id, "meal")


func next_station_meal_mult_for(receiver: MealCard) -> float:
	return MEAL_MULT if receiver != null else 0.0
