extends StationPerk

## Fish & Chips: while a Fish Station is adjacent, Seafood meals on this station also count as Sides.
const FISH_TYPE_ID := "fish_station"


func meal_counts_as_course(seg: int, meal: MealCard, course: int) -> bool:
	return (
		course == MealCard.Course.SIDE
		and meal.family == MealCard.Family.SEAFOOD
		and StationManager.is_type_adjacent(seg, FISH_TYPE_ID)
	)
