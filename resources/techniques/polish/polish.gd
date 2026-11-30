extends StaffCard

## Pays after the cards: +1 Mult for each card on the board that has stars (star level 2 or more).
## One per card however many stars it has, so merging one card many times does not run away.
const MULT_PER_STARRED_CARD := 1.0


func on_station_finished(ctx: StaffContext) -> void:
	if ctx.map == null:
		return
	var starred := 0
	for card: TileCard in ctx.map.get_all_placed_tile_cards():
		if card.star_level > 1:
			starred += 1
	ctx.add_mult(MULT_PER_STARRED_CARD * starred)
