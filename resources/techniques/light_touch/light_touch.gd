extends StaffCard

## Pays after the cards: +3 Mult for each of the Turn's plays left unused.
const MULT_PER_UNUSED_PLAY := 3.0


func on_station_finished(ctx: StaffContext) -> void:
	ctx.add_mult(MULT_PER_UNUSED_PLAY * ctx.plays_left())
