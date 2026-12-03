extends StaffCard

## Pays after the station is done, so this Hour's Desserts count.
const MULT_PER_SWEET := 1.0
## Each Sweet pays this instead once a Dessert has been served on the station this Turn.
const MULT_PER_SWEET_WITH_DESSERT := 3.0


func on_meal_served(ctx: StaffContext, tile: Hex, meal: TileCard) -> void:
	if ctx.is_on_station(tile) and _is_dessert(meal, tile):
		ctx.hour_state["dessert"] = true


func on_station_finished(ctx: StaffContext) -> void:
	var sweets := 0
	for card: TileCard in ctx.station_cards(TileCard.TileCardType.INGREDIENT):
		if card.has_ingredient_tag(TileCard.TAG_SWEET):
			sweets += 1
	var per_sweet := MULT_PER_SWEET_WITH_DESSERT if bool(ctx.hour_state.get("dessert", false)) else MULT_PER_SWEET
	ctx.add_mult(per_sweet * sweets)


func _is_dessert(meal: TileCard, tile: Hex) -> bool:
	return meal is MealCard and StationManager.meal_is_course(meal as MealCard, tile, MealCard.Course.DESSERT)
