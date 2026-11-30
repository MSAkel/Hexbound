extends StaffCard

## Pays after the cards: +3 Mult for each other seated Technique with Brigade's rarity (Uncommon).
const MULT_PER_MATCH := 3.0


func on_station_finished(ctx: StaffContext) -> void:
	var matches := 0
	for seat in StaffManager.SLOT_COUNT:
		var other := StaffManager.get_staff(seat)
		if seat != ctx.slot and other != null and other.rarity == rarity:
			matches += 1
	ctx.add_mult(MULT_PER_MATCH * matches)
