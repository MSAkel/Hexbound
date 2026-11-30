class_name StaffContext
extends RefCounted

## One hook call for one staff slot. Payouts, rolls, and feedback go through here so
## a copied effect is credited to the slot that owns it, not the slot it was copied from.

const FLAVOUR_COLOR := Color.AQUA
const MULT_COLOR := Color.PLUM
const GOLD_COLOR := Color(1.0, 0.85, 0.2, 1.0)

## Seat that owns this call: credit, rolls and the Technique's own feedback.
var slot: int = -1
## Station this Technique acts on: the one cooking this Turn. Seats are not tied to Stations.
var station: int = -1
## Card seated in the slot. Differs from effect when the slot holds a copy staff member.
var owner: StaffCard = null
## Staff whose hook is running.
var effect: StaffCard = null
## Null outside a run scene, for example in a headless Day hook.
var map: HexTileMap = null
## Scratch space for this slot, cleared when the Hour ends.
var hour_state: Dictionary = {}


func is_on_station(tile: Hex) -> bool:
	if tile == null or map == null:
		return false
	return map.get_segment_index(tile.coordinates) == station


## Every card seated on the cooking Station in fire order, including ones that cannot fire.
func station_cards(filter_type: Variant = null) -> Array[TileCard]:
	if map == null or map.query == null:
		return []
	return map.query.cards_from_hexes(
		map.query.hexes_in_segment(station), filter_type, HexBoardQuery.SeatFilter.SEATED
	)


#region Hand, plays and piles (PR 2 hooks). Plays are this Turn's, read after End Turn too.

## This Turn's plays, in order (RunLedger.turn_plays entries).
func plays_this_turn() -> Array:
	return RunLedger.turn_plays


## Plays not used this Turn.
func plays_left() -> int:
	return maxi(0, DeckManager.PLAYS_PER_HOUR - RunLedger.turn_plays.size())


## Hand discards (the Discard button) left today, and used today.
func discards_left() -> int:
	return DeckManager.discards_left


func discards_used_today() -> int:
	return maxi(0, DeckManager.discards_per_day() - DeckManager.discards_left)


func draw_pile_size() -> int:
	return DeckManager.draw_pile.size()


func deck_size() -> int:
	return DeckManager.deck_size()


## Retriggers so far this Turn, on every card.
func retriggers_this_turn() -> int:
	return RunLedger.retriggers_this_hour


## The spot a play landed on, or null when it holds nothing now.
func hex_of_play(play: Dictionary) -> Hex:
	if map == null:
		return null
	var at: Array = play.get("coords", [])
	if at.size() < 2:
		return null
	var hex: Hex = map.map_data.get(Vector2i(int(at[0]), int(at[1])))
	return hex

#endregion


## True while the firing card was triggered by a staff member. Reaction staff skip these to avoid loops.
func is_staff_caused_activation() -> bool:
	return map != null and map.turn_resolver != null and map.turn_resolver.is_resolving_staff_trigger()


## Fresh generator per roll. Same seed and same play replay the same result.
func rng(tag: String) -> RandomNumberGenerator:
	var roll_index := int(hour_state.get("_rolls", 0))
	hour_state["_rolls"] = roll_index + 1
	return RunRng.create_rng("staff:r%d:s%d:slot%d:%s:%s:n%d" % [
		GameManager.current_round,
		GameManager.turn_stamp,
		slot,
		effect.id if effect != null else "none",
		tag,
		roll_index,
	])


func add_flavour(amount: int) -> void:
	if map == null or amount == 0:
		return
	map.add_turn_flavour_for_segment(station, amount)
	_float("+%d" % amount, FLAVOUR_COLOR, TileCard.ICON_FLAVOUR)
	pulse()


func add_mult(amount: float) -> void:
	if map == null or is_zero_approx(amount):
		return
	# Head of Line: the leftmost Technique's +Mult is doubled.
	if slot == StaffManager.leftmost_seat():
		amount *= StaffManager.leftmost_mult_factor()
	map.add_turn_additive_mult_for_segment(station, amount)
	_float(CountingNumber.format_additive_mult(amount), MULT_COLOR, TileCard.ICON_MULT)
	pulse()


## Multiplies the running Mult. It folds into the shared pile, so later stations see the boost too.
func multiply_mult(factor: float) -> void:
	if map == null or is_equal_approx(factor, 1.0) or is_zero_approx(factor):
		return
	map.multiply_turn_multiplicative_mult_for_segment(station, factor)
	_float(CountingNumber.format_multiplicative_mult(factor), MULT_COLOR, TileCard.ICON_MULT)
	pulse()


func add_gold(amount: int) -> void:
	if amount <= 0:
		return
	EconomyManager.add(amount)
	if not GameManager.skip_presentation:
		AudioManager.play_sfx(UISounds.GOLD_GAINED)
	_float("+%d" % amount, GOLD_COLOR, TileCard.ICON_GOLD)
	pulse()


## Adds to a run-long counter on the effect. A Copycat Recipe runs its own shadow copy, so it grows
## its own counter.
func grow(key: String, amount: float, target: Hex = null) -> void:
	if effect == null:
		return
	effect.run_state[key] = float(effect.run_state.get(key, 0.0)) + amount
	pulse(target)


## Queues extra fires that resolve before the fire order moves on. Returns how many were queued.
func queue_triggers(cards: Array[TileCard]) -> int:
	if map == null or cards.is_empty():
		return 0
	var queued := map.turn_resolver.queue_staff_triggers(cards, slot)
	if queued > 0:
		pulse()
		for card: TileCard in cards:
			_fly_effect(TileCard.ICON_FIRE, map.get_hex_for_tile_card(card))
	return queued


## A Garnish this Technique just gave: the activation beat plus the Garnish icon flying from the
## Technique's slot to the card.
func garnish_landed(target: Hex) -> void:
	pulse(target)
	_fly_effect(TileCard.ICON_GARNISH, target)


## Flies an effect icon from this slot to target (Garnish and Retrigger feedback).
func _fly_effect(icon: Texture2D, target: Hex) -> void:
	if map == null or target == null or GameManager.skip_presentation:
		return
	map.create_effect_flight(map.get_staff_anchor_global(slot), map.floating_text_position_for_hex(target.coordinates), icon)


## Plays this slot's activation beat. Pass the affected spot to draw a bolt to it.
func pulse(target: Hex = null) -> void:
	hour_state["_acted"] = true
	if GameManager.skip_presentation:
		return
	if map != null and target != null:
		map.play_staff_bolt(slot, target)
	EventBus.staff_effect_triggered.emit(slot)


func _float(text: String, color: Color, icon: Texture2D) -> void:
	if map == null:
		return
	# Payout text shows at the cooking Station, not at the Technique's seat.
	map.create_floating_text(map.get_segment_float_anchor_global(station), text, color, icon)
