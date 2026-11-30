extends StaffCard

## Each time a card triggers, 1 in ONE_IN chance it gains a star. Every trigger rolls, retriggers and
## Technique-caused triggers included (a retrigger is a trigger). Only the cooking Station's cards fire.
const ONE_IN := 10


func on_card_activated(ctx: StaffContext, tile: Hex, _card: TileCard) -> void:
	if not ctx.is_on_station(tile):
		return
	if ctx.rng("flambe").randi_range(1, ONE_IN) != 1:
		return
	CondimentBoardEffects.star_up_placed_at(tile)
	ctx.pulse(tile)
