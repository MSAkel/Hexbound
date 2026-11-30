extends StaffCard

## After the cards: x1.25 for each empty Technique seat, one after another (two empty seats x1.5625).
const XMULT_PER_EMPTY := 1.25


func on_station_finished(ctx: StaffContext) -> void:
	var empty := 0
	for seat in StaffManager.SLOT_COUNT:
		if StaffManager.get_staff(seat) == null:
			empty += 1
	if empty > 0:
		ctx.multiply_mult(pow(XMULT_PER_EMPTY, empty))
