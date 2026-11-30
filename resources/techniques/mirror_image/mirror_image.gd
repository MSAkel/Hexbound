extends StaffCard

## The first card played this Turn onto the cooking Station triggers one extra time, the first time it
## fires. The extra trigger is a full trigger (a retrigger is a trigger).


func on_card_activated(ctx: StaffContext, tile: Hex, card: TileCard) -> void:
	if ctx.hour_state.get("done", false) or not ctx.is_on_station(tile):
		return
	var first := _first_play_hex(ctx)
	if first == null or first != tile:
		return
	ctx.hour_state["done"] = true
	var again: Array[TileCard] = [card]
	ctx.queue_triggers(again)


func _first_play_hex(ctx: StaffContext) -> Hex:
	for play: Dictionary in ctx.plays_this_turn():
		if int(play.get("segment", -1)) == ctx.station:
			return ctx.hex_of_play(play)
	return null
