extends StaffCard

## After the cards: x(1 + 0.1 for each card the deck is below DECK_TARGET).
const DECK_TARGET := 30
const XMULT_PER_CARD := 0.1


func on_station_finished(ctx: StaffContext) -> void:
	ctx.multiply_mult(1.0 + XMULT_PER_CARD * maxi(0, DECK_TARGET - ctx.deck_size()))
