extends StaffCard

## Counts Condiments used this Turn (before End Turn); after the cards +4 Mult for each.
const MULT_PER_CONDIMENT := 4.0


func on_condiment_used(ctx: StaffContext, _condiment: Condiment) -> void:
	ctx.hour_state["condiments"] = int(ctx.hour_state.get("condiments", 0)) + 1
	ctx.pulse()


func on_station_finished(ctx: StaffContext) -> void:
	ctx.add_mult(MULT_PER_CONDIMENT * int(ctx.hour_state.get("condiments", 0)))
