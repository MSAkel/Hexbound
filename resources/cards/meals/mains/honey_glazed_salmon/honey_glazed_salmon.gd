extends MealCard

## +2 Mult for each time a Honey on its Station triggered this Turn. Before any has, the preview
## counts one trigger for each Honey there.
const HONEY_ID := "honey"
const MULT_PER_HONEY := 2.0

var _hour_honey_triggers := 0


func reset_hour_product_snapshot() -> void:
	super.reset_hour_product_snapshot()
	_hour_honey_triggers = 0


func on_station_card_triggered(_meal_tile: Hex, _card_tile: Hex, card: TileCard) -> void:
	if card.id == HONEY_ID:
		_hour_honey_triggers += 1


func _meal_outputs(tile: Hex, preview: bool) -> Dictionary:
	var triggers := _hour_honey_triggers
	if preview and triggers == 0 and tile != null:
		triggers = _own_station_cards(tile).filter(func(card: TileCard) -> bool: return card.id == HONEY_ID).size()
	return {"additive_mult": _get_production_amount() + MULT_PER_HONEY * float(triggers)}
