extends StaffCard

## The Meal served most this run (RunLedger.top_meal_id; ties go to the one that got there first)
## has x1.5 output wherever it sits. An output scale, so its chip shows it too.
const SCALE := 1.5


func output_scale_for(_ctx: StaffContext, _tile: Hex, card: TileCard) -> float:
	if card.type != TileCard.TileCardType.MEAL or RunLedger.top_meal_id.is_empty():
		return 1.0
	return SCALE if card.id == RunLedger.top_meal_id else 1.0


func get_progress_text() -> String:
	if RunLedger.top_meal_id.is_empty():
		return ""
	var meal := GameManager.get_tile_card_by_id(RunLedger.top_meal_id)
	return meal.name if meal != null else RunLedger.top_meal_id
