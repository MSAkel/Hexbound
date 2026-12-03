extends StationPerk

## Sauce level 3: each time a Meal that gives to the next Station is served on this station, it
## Garnishes a random Meal matching the perk's Meal targets anywhere on the board, stacks times.
@export var stacks: int = 1


func on_meal_served(seg: int, meal_seg: int, tile: Hex, meal: MealCard) -> void:
	if meal_seg != seg or not StationManager.meal_gives_to_next_station(meal):
		return
	var candidates: Array[Hex] = []
	for other_seg in StationManager.get_station_count():
		for hex: Hex in StationManager.meal_hexes(other_seg):
			var target := hex.active_tile_card as MealCard
			if target == meal or target.garnish_stacks >= StaffManager.max_garnish_stacks_for(target):
				continue
			if matches_meal(target, hex):
				candidates.append(hex)
	if candidates.is_empty():
		return
	var pick := candidates[meal._effect_rng(tile, "sauce_garnish").randi_range(0, candidates.size() - 1)]
	StationManager.sauce_garnish(tile, meal, pick, pick.active_tile_card, stacks)
