extends StaffCard

## After the cards: x(1 + 0.2 for each card on the cooking Station holding a Garnish).
const XMULT_PER_GARNISHED := 0.2


func on_station_finished(ctx: StaffContext) -> void:
	var garnished := 0
	for card: TileCard in ctx.station_cards():
		if card.is_garnished:
			garnished += 1
	ctx.multiply_mult(1.0 + XMULT_PER_GARNISHED * garnished)
