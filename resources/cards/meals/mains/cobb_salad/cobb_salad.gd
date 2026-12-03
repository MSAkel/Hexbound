extends MealCard

## +1 Mult for each different Ingredient kind on its Station, plus the kinds the other Meal on its
## Station names in its recipe (named cards by their kind, "any" slots by theirs).
const MULT_PER_KIND := 1.0


func _meal_outputs(tile: Hex, _preview: bool) -> Dictionary:
	if tile == null or tile.map == null:
		return {"additive_mult": _get_production_amount()}
	var kinds := _station_ingredient_kinds(tile)
	for hex: Hex in MealRules.meals_on_segment(tile.map, _get_segment_index(tile)):
		var other := hex.active_tile_card as MealCard
		if other == null or other == self:
			continue
		for tag: StringName in other.get_recipe_kinds():
			kinds[tag] = true
	return {"additive_mult": _get_production_amount() + MULT_PER_KIND * float(kinds.size())}
