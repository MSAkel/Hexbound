extends StaffCard

## When a card is destroyed (on the board or by the removal service), its Flavour (base plus any run
## growth) goes to a random Ingredient or Kitchenware on the board for the run (add_run_flavour).


func on_card_destroyed(ctx: StaffContext, _tile: Hex, card: TileCard) -> void:
	if ctx.map == null:
		return
	var amount := _flavour_of(card)
	if amount <= 0:
		return
	var targets: Array[TileCard] = []
	for other: TileCard in ctx.map.get_all_placed_tile_cards():
		if other == card:
			continue
		if other.type == TileCard.TileCardType.INGREDIENT or other.type == TileCard.TileCardType.KITCHENWARE:
			targets.append(other)
	if targets.is_empty():
		return
	var picked := RunRng.pick_random_placed_tile_card(targets, ctx.rng("rendering"), ctx.map)
	picked.add_run_flavour(amount)
	var target_tile := ctx.map.get_hex_for_tile_card(picked)
	if target_tile != null:
		target_tile.refresh_tile_card_visual_state()
	ctx.pulse(target_tile)


func _flavour_of(card: TileCard) -> int:
	var base := 0
	if card.type == TileCard.TileCardType.KITCHENWARE or (card.type == TileCard.TileCardType.INGREDIENT and card.product == TileCard.Product.FLAVOUR):
		base = card.base_production_amount
	return base + card.run_flavour_growth()
