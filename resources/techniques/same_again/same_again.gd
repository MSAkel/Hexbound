extends StaffCard

## Pays after the cards: +2 Mult for each play this Turn sharing any kind with the play before it.
const MULT_PER_MATCH := 2.0


func on_station_finished(ctx: StaffContext) -> void:
	var plays := ctx.plays_this_turn()
	var matches := 0
	for i in range(1, plays.size()):
		var before: Array = (plays[i - 1] as Dictionary).get("kinds", [])
		for kind: Variant in (plays[i] as Dictionary).get("kinds", []):
			if kind in before:
				matches += 1
				break
	ctx.add_mult(MULT_PER_MATCH * matches)
