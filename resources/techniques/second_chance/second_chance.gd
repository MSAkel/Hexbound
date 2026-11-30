extends StaffCard

## When a Meal fails (fires without its recipe), it is Garnished, so its next trigger is boosted.


func on_meal_failed(ctx: StaffContext, tile: Hex, meal: TileCard) -> void:
	if meal.add_garnish():
		ctx.garnish_landed(tile)
