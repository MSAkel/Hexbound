extends RefCounted

## Decisions for one playtest bot. The runner owns the real day flow and calls these at the
## same points a player decides. Every method may await. Defaults do the least a player can.

## Bot id written to the report.
var id := "base"
## PlaytestRunner driving the run. Exposes map, sim, hand, legal_hexes(), and the action helpers.
var runner: Node


func on_run_started() -> void:
	pass


## Extra facts about this bot's run for the report (details.bot_profile).
func describe() -> Dictionary:
	return {}


## Decision state that changes during play, so --extra-hours can roll the bot back with the run.
func capture_state() -> Dictionary:
	return {}


func restore_state(_state: Dictionary) -> void:
	pass


## Start of a day, before the first Hour. Staff can be rearranged here.
func on_day_started() -> void:
	pass


## Index of the card to take, -1 to spend a reroll, or runner.SKIP_PICK (-2) to skip the pick.
## A picked card goes on top of the draw pile, so it is in the next Hour's hand.
func choose_offer(_offer: Array[TileCard], _is_reward: bool) -> int:
	return 0


## {"card": TileCard, "hex": Hex} to play, {"discard": true} to throw the hand away and draw a new
## one (DeckManager.discard_hand, no play used), or {"end": true} to end the Hour with plays left.
func choose_hand_action(hand: Array[TileCard]) -> Dictionary:
	for card: TileCard in hand:
		var hexes: Array[Hex] = runner.legal_hexes(card)
		if not hexes.is_empty():
			return {"card": card, "hex": hexes[0]}
	return {"end": true}


## Belt drinks before the Hour resolves. Call runner.drink_condiment().
func before_resolve() -> void:
	pass


## One merchant visit. visit is a PlaytestRunner.MerchantVisit.
func shop(_visit: RefCounted) -> void:
	pass


## Index into StationManager.get_type_options for a type choice. 0 keeps the current type, or takes
## the first type offered (untuned).
func choose_station_type(_segment_index: int) -> int:
	return 0


## Level 3 station pick. Called mid-Hour, so it must not await.
func choose_station_perk(_segment_index: int) -> int:
	return 0
