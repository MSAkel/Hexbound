extends MealCard

## +1 Mult for each different course served earlier this Day.
const MULT_PER_COURSE := 1.0


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	var courses := {}
	for entry: Dictionary in RunLedger.get_serves_today():
		var served_course := int(entry.get("course", 0))
		if served_course != Course.NONE:
			courses[served_course] = true
	return {"additive_mult": _get_production_amount() + MULT_PER_COURSE * float(courses.size())}
