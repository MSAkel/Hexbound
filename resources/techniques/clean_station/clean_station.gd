extends StaffCard

## Pays after the cards: +2 Mult for each hand discard left today.
const MULT_PER_DISCARD_LEFT := 2.0


func on_station_finished(ctx: StaffContext) -> void:
	ctx.add_mult(MULT_PER_DISCARD_LEFT * ctx.discards_left())
