extends StaffCard

## Pays after the cards: +1 Mult for each hand discard used today.
const MULT_PER_DISCARD_USED := 1.0


func on_station_finished(ctx: StaffContext) -> void:
	ctx.add_mult(MULT_PER_DISCARD_USED * ctx.discards_used_today())
