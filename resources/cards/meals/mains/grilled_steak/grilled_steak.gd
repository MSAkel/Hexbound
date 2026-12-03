extends MealCard

## +60 Flavour (an exception to the Meal base rule). On every trigger with its recipe complete it
## Garnishes itself once for a Salt on its Station and once more if a Wine was served earlier this Day.
## A retrigger is a trigger, so it Garnishes again; the Garnish stack cap still applies.
const SALT_ID := "salt"
const WINE_ID := "wine"


func _before_trigger(tile: Hex) -> void:
	if not is_recipe_ready(tile):
		return
	var salt := _station_salt(tile)
	var sources := 0
	if salt != null:
		sources += 1
	if _served_earlier_today_by_id(WINE_ID) > 0:
		sources += 1
	for i in sources:
		if not add_garnish():
			break
		# The Salt's Garnish icon flies from the Salt card.
		if i == 0 and salt != null:
			var salt_hex := _hex_for(tile, salt)
			if salt_hex != null:
				salt._create_garnish_floating_text(salt_hex, self)


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	return {"flavour": int(round(_get_production_amount()))}


## The first Salt on its Station, or null.
func _station_salt(tile: Hex) -> TileCard:
	for card: TileCard in _station_cards(tile):
		if card.id == SALT_ID:
			return card
	return null
