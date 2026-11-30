extends StaffCard

## A play that completes a Meal's recipe on its Station Garnishes that Meal.


func on_card_played(ctx: StaffContext, _tile: Hex, _merged: bool, completed_meals: Array[Hex]) -> void:
	for meal_hex: Hex in completed_meals:
		if meal_hex.active_tile_card != null and meal_hex.active_tile_card.add_garnish():
			ctx.garnish_landed(meal_hex)
