extends StaffCard

## After the cards: x1.5 when a Meal served this Turn is the one served most this run.
const XMULT := 1.5


func on_meal_served(ctx: StaffContext, _tile: Hex, meal: TileCard) -> void:
	var served: Dictionary = ctx.hour_state.get_or_add("served", {})
	served[meal.id] = true


func on_station_finished(ctx: StaffContext) -> void:
	var served: Dictionary = ctx.hour_state.get("served", {})
	if served.has(RunLedger.top_meal_id):
		ctx.multiply_mult(XMULT)
