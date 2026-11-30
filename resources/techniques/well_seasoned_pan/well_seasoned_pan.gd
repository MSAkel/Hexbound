extends StaffCard

## At Day end every Kitchenware on the board gains +3 Flavour for the run (TileCard.add_run_flavour).
## The Flavour stays on that placed card and pays each time it triggers.
const FLAVOUR_PER_DAY := 3.0


func on_day_ended(ctx: StaffContext) -> void:
	if ctx.map == null:
		return
	for card: TileCard in ctx.map.get_all_placed_tile_cards(TileCard.TileCardType.KITCHENWARE):
		card.add_run_flavour(FLAVOUR_PER_DAY)
		var tile := ctx.map.get_hex_for_tile_card(card)
		if tile != null:
			tile.refresh_tile_card_visual_state()
		ctx.pulse(tile)
