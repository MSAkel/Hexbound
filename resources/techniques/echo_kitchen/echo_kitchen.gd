extends StaffCard

## Pays after the cards: +1 Mult for each retrigger this Turn.
const MULT_PER_RETRIGGER := 1.0


func on_station_finished(ctx: StaffContext) -> void:
	ctx.add_mult(MULT_PER_RETRIGGER * ctx.retriggers_this_turn())
