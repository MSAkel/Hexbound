extends StaffCard

## +2 Flavour on each Beverage served, paid on the Meal (during the cards). Retriggered serves count.
const FLAVOUR_PER_BEVERAGE := 2


func on_meal_served(ctx: StaffContext, _tile: Hex, meal: TileCard) -> void:
	if meal.has_ingredient_tag(TileCard.TAG_BEVERAGE):
		ctx.add_flavour(FLAVOUR_PER_BEVERAGE)
