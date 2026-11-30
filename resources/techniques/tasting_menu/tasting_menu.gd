extends StaffCard

## After the cards, this Turn's different card types played (Ingredient, Kitchenware, Meal) join a Day
## tally; it pays x(1 + 0.1 per type in the tally). The tally resets each Day.
const XMULT_PER_TYPE := 0.1


func on_station_finished(ctx: StaffContext) -> void:
	if int(run_state.get("day", -1)) != GameManager.current_round:
		run_state["day"] = GameManager.current_round
		run_state["types"] = 0
	var types: Dictionary = {}
	for play: Dictionary in ctx.plays_this_turn():
		types[int(play.get("type", -1))] = true
	run_state["types"] = int(run_state.get("types", 0)) + types.size()
	ctx.multiply_mult(1.0 + XMULT_PER_TYPE * float(run_state["types"]))


func get_progress_text() -> String:
	if int(run_state.get("day", -1)) != GameManager.current_round:
		return "x1.0 {mult}"
	return "x%.1f {mult}" % (1.0 + XMULT_PER_TYPE * float(run_state.get("types", 0)))
