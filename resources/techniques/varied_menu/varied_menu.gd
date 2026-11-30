extends StaffCard

## Pays after the cards: +2 Mult for each different Meal served today, this Turn's included.
const MULT_PER_MEAL := 2.0


func on_station_finished(ctx: StaffContext) -> void:
	ctx.add_mult(MULT_PER_MEAL * RunLedger.different_meals_today())
