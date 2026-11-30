extends StaffCard

## Makes its own stars, so it works without Star Anise or duplicates. Pays after the cards.
const MULT_PER_EXTRA_STAR := 1.0


func on_station_finished(ctx: StaffContext) -> void:
	var extra_stars := 0
	for card: TileCard in ctx.station_cards():
		extra_stars += maxi(card.star_level - 1, 0)
	ctx.add_mult(MULT_PER_EXTRA_STAR * extra_stars)


## At Day end one random card anywhere on the board gains a star.
func on_day_ended(ctx: StaffContext) -> void:
	if ctx.map == null:
		return
	var cards := ctx.map.get_all_placed_tile_cards()
	if cards.is_empty():
		return
	var picked := RunRng.pick_random_placed_tile_card(cards, ctx.rng("haute_cuisine"), ctx.map)
	var tile := ctx.map.get_hex_for_tile_card(picked)
	if tile == null:
		return
	CondimentBoardEffects.star_up_placed_at(tile)
	ctx.pulse(tile)
