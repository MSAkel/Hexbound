extends StaffCard

## +4 Mult on a serve of a Meal already served earlier today (during the cards). RunLedger records the
## serve before Techniques hear it, so "earlier" means a count of 2 or more.
const MULT_ON_REPEAT := 4.0


func on_meal_served(ctx: StaffContext, _tile: Hex, meal: TileCard) -> void:
	if RunLedger.meal_serves_today_of(meal.id) >= 2:
		ctx.add_mult(MULT_ON_REPEAT)
