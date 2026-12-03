extends MealCard

## +60 Flavour (an exception to the Meal base rule). On every trigger with its recipe complete it
## Garnishes itself once for a Salt on its Station and once more if a Wine was served earlier this Day.
## A retrigger is a trigger, so it Garnishes again; the Garnish stack cap still applies.
const SALT_ID := "salt"
const WINE_ID := "wine"


func _before_trigger(tile: Hex) -> void:
	if not is_recipe_ready(tile):
		return
	for _i in _garnish_sources(tile):
		if not add_garnish():
			break


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	return {"flavour": int(round(_get_production_amount()))}


func _garnish_sources(tile: Hex) -> int:
	var sources := 0
	if _station_cards(tile).any(func(card: TileCard) -> bool: return card.id == SALT_ID):
		sources += 1
	if _served_earlier_today_by_id(WINE_ID) > 0:
		sources += 1
	return sources
