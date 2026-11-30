extends StaffCard

## Pays gold each time any card is destroyed.
const GOLD_PER_DESTROY := 2


func on_card_destroyed(ctx: StaffContext, _tile: Hex, _card: TileCard) -> void:
	ctx.add_gold(GOLD_PER_DESTROY)
