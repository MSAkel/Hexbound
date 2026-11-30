extends StaffCard

## Counts Kitchenware triggers this Turn (retriggers included); after the cards x(1 + 0.05 each).
const XMULT_PER_TRIGGER := 0.05


func on_card_activated(ctx: StaffContext, _tile: Hex, card: TileCard) -> void:
	if card.type == TileCard.TileCardType.KITCHENWARE:
		ctx.hour_state["kitchenware"] = int(ctx.hour_state.get("kitchenware", 0)) + 1


func on_station_finished(ctx: StaffContext) -> void:
	ctx.multiply_mult(1.0 + XMULT_PER_TRIGGER * int(ctx.hour_state.get("kitchenware", 0)))
