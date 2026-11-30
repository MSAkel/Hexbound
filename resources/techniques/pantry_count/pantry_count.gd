extends StaffCard

## Pays after the cards: +2 Flavour for each card in the draw pile.
const FLAVOUR_PER_CARD := 2


func on_station_finished(ctx: StaffContext) -> void:
	ctx.add_flavour(FLAVOUR_PER_CARD * ctx.draw_pile_size())
