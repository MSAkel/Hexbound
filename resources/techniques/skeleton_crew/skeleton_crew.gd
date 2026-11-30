extends StaffCard

## After the cards: x(1 + 0.25 for each empty Technique seat), additive like every "for each" xMult
## (one empty seat x1.25, two x1.5, three x1.75).
const XMULT_PER_EMPTY := 0.25


func on_station_finished(ctx: StaffContext) -> void:
	var empty := 0
	for seat in StaffManager.SLOT_COUNT:
		if StaffManager.get_staff(seat) == null:
			empty += 1
	if empty > 0:
		ctx.multiply_mult(1.0 + XMULT_PER_EMPTY * empty)
