extends MealCard

## If served on Turn 1 or 2, Seafood Meals on the next Station (board position) gain a Garnish when
## that Station starts cooking.
const LAST_TURN := 2


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	return {"additive_mult": _get_production_amount()}


func gives_to_next_station() -> bool:
	return true


func _leave_next_station_gift(_tile: Hex, target: int) -> void:
	if GameManager.get_turn_number() <= LAST_TURN:
		RunLedger.add_next_station_gift(target, id, "garnish")


func next_station_garnishes(receiver: MealCard) -> bool:
	return receiver != null and receiver.family == Family.SEAFOOD
