extends StaffCard

## Pays after the cards: +2 Mult for each card on the board holding a Garnish.
const MULT_PER_GARNISHED := 2.0


func on_station_finished(ctx: StaffContext) -> void:
	if ctx.map == null:
		return
	var garnished := 0
	for card: TileCard in ctx.map.get_all_placed_tile_cards():
		if card.is_garnished:
			garnished += 1
	ctx.add_mult(MULT_PER_GARNISHED * garnished)
