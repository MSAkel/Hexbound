extends MealCard

## Each serve leaves +3 Mult for every Side on the next Station (board position). It goes on those
## Meals, so their Garnish boosts it.
const SIDE_MULT := 3.0


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	return {"additive_mult": _get_production_amount()}


func gives_to_next_station() -> bool:
	return true


func _leave_next_station_gift(_tile: Hex, target: int) -> void:
	RunLedger.add_next_station_gift(target, id, "meal")


func next_station_meal_mult_for(receiver: MealCard) -> float:
	return SIDE_MULT if receiver != null and receiver.course == Course.SIDE else 0.0
