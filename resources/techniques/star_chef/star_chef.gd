extends StaffCard

## Pays after the cards: +3 Mult for each merge played this Turn.
const MULT_PER_MERGE := 3.0


func on_station_finished(ctx: StaffContext) -> void:
	var merges := 0
	for play: Dictionary in ctx.plays_this_turn():
		if bool(play.get("merged", false)):
			merges += 1
	ctx.add_mult(MULT_PER_MERGE * merges)
