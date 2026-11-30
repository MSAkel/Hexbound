extends StaffCard

## After the cards: x1.5 on the Day's last Turn.
const XMULT := 1.5


func on_station_finished(ctx: StaffContext) -> void:
	if GameManager.get_turn_number() >= GameManager.get_max_turns_per_round():
		ctx.multiply_mult(XMULT)
