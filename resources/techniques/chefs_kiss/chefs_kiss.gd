extends StaffCard

## After the cards: x(1 + 0.1 for each level across every Station on the board).
const XMULT_PER_LEVEL := 0.1


func on_station_finished(ctx: StaffContext) -> void:
	if ctx.map == null:
		return
	var levels := 0
	for segment in ctx.map.get_segment_count():
		levels += StationManager.get_level(segment)
	ctx.multiply_mult(1.0 + XMULT_PER_LEVEL * levels)
