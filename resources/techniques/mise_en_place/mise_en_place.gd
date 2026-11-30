extends StaffCard

## Pays after the cards: +20 Flavour for each card played this Turn.
const FLAVOUR_PER_PLAY := 20


func on_station_finished(ctx: StaffContext) -> void:
	ctx.add_flavour(FLAVOUR_PER_PLAY * ctx.plays_this_turn().size())
