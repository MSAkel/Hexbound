extends TileCard

## +10 Flavour. Triggers the Following Ingredient twice.

const TRIGGERS := 2


func _on_activate_tile_card(tile: Hex) -> void:
	var next_cards := _effect_preview_cards(tile)
	if next_cards.is_empty():
		failed_tile_card_text(tile)
		_pay_kitchenware_output(tile)
		return
	var queued: Array[TileCard] = []
	for target: TileCard in next_cards:
		for _i in TRIGGERS:
			queued.append(target)
	var given := 0
	if _try_queue_tile_card_triggers(tile, queued):
		for target: TileCard in next_cards:
			_create_fired_floating_text(tile, target)
		given = queued.size()
	_pay_kitchenware_output(tile, given)


func get_planned_preparations(tile: Hex) -> int:
	return TRIGGERS * _effect_preview_cards(tile).size()


func _effect_preview_cards(tile: Hex) -> Array[TileCard]:
	# Double Time adds following Ingredients.
	var count := 1 + StaffManager.extra_retrigger_targets()
	return _get_next_tile_cards_in_trigger_order(tile, count, TileCard.PRODUCER_TYPE_FILTER)
