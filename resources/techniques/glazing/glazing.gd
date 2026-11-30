extends StaffCard

## At the end of each Turn, every card on the board holding a Garnish it did not use this Turn (it
## never triggered with it) gains one more stack, up to its cap. Runs before the Turn's Garnish
## clean-up, so the stack is there for the next Turn.


func on_turn_ended(ctx: StaffContext) -> void:
	if ctx.map == null:
		return
	for card: TileCard in ctx.map.get_all_placed_tile_cards():
		if card.garnish_stacks <= 0 or card.hour_was_garnished:
			continue
		if card.add_garnish():
			ctx.garnish_landed(ctx.map.get_hex_for_tile_card(card))
