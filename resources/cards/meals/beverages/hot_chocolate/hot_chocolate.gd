extends MealCard

## Desserts on its Station, and Desserts on Stations that cook after it served today, gain +2 Mult.
## Every 4th serve this run also pays +1 Gold.
const DESSERT_MULT := 2.0
const GOLD_EVERY := 4
const BONUS_GOLD := 1


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	return {"additive_mult": _get_production_amount()}


func reach_mult_for(receiver: MealCard) -> float:
	return DESSERT_MULT if receiver != null and receiver.course == Course.DESSERT else 0.0


func _on_served(tile: Hex) -> void:
	var serves := int(RunLedger.meal_serves.get(id, 0))
	if serves > 0 and serves % GOLD_EVERY == 0:
		_add_quiet_gold(tile, BONUS_GOLD)
