extends StaffCard

## Pays after the cards: +1 Mult for each star on the board. A card shows stars from its second (a
## 1-star card has none), so each card counts star_level - 1.
const MULT_PER_STAR := 1.0


func on_station_finished(ctx: StaffContext) -> void:
	if ctx.map == null:
		return
	var stars := 0
	for card: TileCard in ctx.map.get_all_placed_tile_cards():
		stars += maxi(card.star_level - 1, 0)
	ctx.add_mult(MULT_PER_STAR * stars)
