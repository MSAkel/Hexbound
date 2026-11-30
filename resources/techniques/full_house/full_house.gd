extends StaffCard

## x1.5 Mult after the cards when this Turn's plays are 3 cards whose primary kinds all differ
## (an Ingredient's first kind, Kitchenware, a Dish or a Beverage).
const PLAYS_NEEDED := 3
const XMULT := 1.5


func on_station_finished(ctx: StaffContext) -> void:
	var plays := ctx.plays_this_turn()
	if plays.size() != PLAYS_NEEDED:
		return
	var kinds: Dictionary = {}
	for play: Dictionary in plays:
		var play_kinds: Array = play.get("kinds", [])
		if not play_kinds.is_empty():
			kinds[play_kinds[0]] = true
	if kinds.size() == PLAYS_NEEDED:
		ctx.multiply_mult(XMULT)
