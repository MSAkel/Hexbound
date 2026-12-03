extends Node

## Queryable tallies for payoff cards and end-of-run displays.
## Fires by kind/type, dishes plated, card consumes, and condiment uses are run-scoped.
## Only retriggers_this_hour resets each Hour. dishes_plated_today is the one Day tally: it follows
## GameManager.current_round, so it resets itself when the Day changes.
## Gold Day spend lives on EconomyManager. Day rating lives on GameManager round score.

## Total card fires this run. Game-over UI reads this through GameManager.total_rune_activations.
var total_fires: int = 0
var fires_by_kind: Dictionary = {}
var fires_by_type: Dictionary = {}
var dishes_plated: int = 0
## Meals served this Day (retriggered serves count). dishes_plated_day is the Day they belong to.
var dishes_plated_today: int = 0
var dishes_plated_day: int = -1
## Meal id -> serves this run, and the Meal served most (ties: the one that got there first).
var meal_serves: Dictionary = {}
var top_meal_id: String = ""
## Meal id -> serves today. Follows dishes_plated_day like dishes_plated_today.
var meal_serves_today: Dictionary = {}
## Every serve today, in order (retriggered serves included). Entries: id, course (int), family
## (int), segment, turn, appetizer_bonus (the +Mult each Main served later today gains from it).
## Follows dishes_plated_day. Meal rules read it for "earlier this Day".
var serves_today: Array = []
## Stars added to placed cards anywhere on the board today (Beurre Blanc Cod). Follows dishes_plated_day.
var stars_added_today: int = 0
## Gifts a served Meal left for the next Station down (board position). Entries: target (segment),
## id (giver Meal id), kind ("station", "meal" or "garnish"), scale (giver's output scale),
## applied (bool, station and garnish gifts are applied when the target starts cooking).
## Follows dishes_plated_day: whatever the target never cooked for is gone at Day end.
var next_station_gifts: Array = []
var cards_destroyed: int = 0
var condiments_used: int = 0
var retriggers_this_hour: int = 0
## Every card played this Turn, in order (TileCard.play_on). Entries: id, type (int), kinds (Array of
## String, first = primary kind), segment, coords ([x, y]), merged (bool). Cleared when a Turn starts,
## so the cooking Station still reads this Turn's plays after End Turn.
var turn_plays: Array = []
var retriggers_this_run: int = 0


func _ready() -> void:
	EventBus.turn_started.connect(_on_turn_started)


func reset_for_new_run() -> void:
	total_fires = 0
	fires_by_kind.clear()
	fires_by_type.clear()
	dishes_plated = 0
	dishes_plated_today = 0
	dishes_plated_day = -1
	meal_serves.clear()
	top_meal_id = ""
	meal_serves_today.clear()
	serves_today.clear()
	stars_added_today = 0
	next_station_gifts.clear()
	EventBus.next_station_gifts_changed.emit()
	cards_destroyed = 0
	condiments_used = 0
	retriggers_this_run = 0
	_reset_hour_counters()


func capture_run_state() -> Dictionary:
	return {
		"total_fires": total_fires,
		"fires_by_kind": fires_by_kind.duplicate(),
		"fires_by_type": fires_by_type.duplicate(),
		"dishes_plated": dishes_plated,
		"dishes_plated_today": dishes_plated_today,
		"dishes_plated_day": dishes_plated_day,
		"meal_serves": meal_serves.duplicate(),
		"top_meal_id": top_meal_id,
		"meal_serves_today": meal_serves_today.duplicate(),
		"serves_today": serves_today.duplicate(true),
		"stars_added_today": stars_added_today,
		"next_station_gifts": next_station_gifts.duplicate(true),
		"cards_destroyed": cards_destroyed,
		"condiments_used": condiments_used,
		"retriggers_this_hour": retriggers_this_hour,
		"turn_plays": turn_plays.duplicate(true),
		"retriggers_this_run": retriggers_this_run,
	}


func apply_run_state(state: Dictionary) -> void:
	total_fires = int(state.get("total_fires", 0))
	fires_by_kind = _string_int_dict(state.get("fires_by_kind", {}))
	fires_by_type = _string_int_dict(state.get("fires_by_type", {}))
	dishes_plated = int(state.get("dishes_plated", 0))
	dishes_plated_today = int(state.get("dishes_plated_today", 0))
	dishes_plated_day = int(state.get("dishes_plated_day", -1))
	meal_serves = _string_int_dict(state.get("meal_serves", {}))
	top_meal_id = str(state.get("top_meal_id", ""))
	meal_serves_today = _string_int_dict(state.get("meal_serves_today", {}))
	serves_today = (state.get("serves_today", []) as Array).duplicate(true)
	stars_added_today = int(state.get("stars_added_today", 0))
	next_station_gifts = (state.get("next_station_gifts", []) as Array).duplicate(true)
	cards_destroyed = int(state.get("cards_destroyed", 0))
	condiments_used = int(state.get("condiments_used", 0))
	retriggers_this_hour = int(state.get("retriggers_this_hour", 0))
	turn_plays = (state.get("turn_plays", []) as Array).duplicate(true)
	retriggers_this_run = int(state.get("retriggers_this_run", 0))


## Called from GameManager.register_tile_card_activation after this Hour's count is updated.
## is_retrigger is computed once from the Hour identity map, not scanned again here.
func record_card_fired(card: TileCard, is_retrigger: bool = false) -> void:
	if card == null:
		return
	total_fires += 1
	_bump(fires_by_type, _type_key(card.type))
	for tag: StringName in TileCard.queryable_kind_tags(card):
		_bump(fires_by_kind, String(tag))
	if is_retrigger:
		retriggers_this_hour += 1
		retriggers_this_run += 1


## A card from the hand landed on hex (placed or merged). Call after the board changed.
func record_card_played(card: TileCard, hex: Hex, merged: bool) -> void:
	if card == null or hex == null or hex.map == null:
		return
	var kinds: Array = []
	for tag: StringName in TileCard.queryable_kind_tags(card):
		kinds.append(String(tag))
	turn_plays.append({
		"id": card.id,
		"type": int(card.type),
		"kinds": kinds,
		"segment": hex.map.get_segment_index(hex.coordinates),
		"coords": [hex.coordinates.x, hex.coordinates.y],
		"merged": merged,
	})


func record_dish_plated(meal: TileCard = null, segment: int = -1, appetizer_bonus: float = 0.0) -> void:
	dishes_plated += 1
	_sync_plated_day()
	dishes_plated_today += 1
	if meal == null:
		return
	_bump(meal_serves, meal.id)
	_bump(meal_serves_today, meal.id)
	var as_meal := meal as MealCard
	serves_today.append({
		"id": meal.id,
		"course": int(as_meal.course) if as_meal != null else 0,
		"family": int(as_meal.family) if as_meal != null else 0,
		"segment": segment,
		"turn": GameManager.get_turn_number(),
		"appetizer_bonus": appetizer_bonus,
	})
	if top_meal_id != meal.id and int(meal_serves[meal.id]) > int(meal_serves.get(top_meal_id, 0)):
		top_meal_id = meal.id


## Times this Meal has been served today, the serve being recorded included.
func meal_serves_today_of(meal_id: String) -> int:
	_sync_plated_day()
	return int(meal_serves_today.get(meal_id, 0))


## Serves recorded today, oldest first. See serves_today.
func get_serves_today() -> Array:
	_sync_plated_day()
	return serves_today


## A placed card gained stars (CondimentBoardEffects.star_up_placed_at).
func record_stars_added(count: int = 1) -> void:
	_sync_plated_day()
	stars_added_today += maxi(count, 0)


func get_stars_added_today() -> int:
	_sync_plated_day()
	return stars_added_today


## A served Meal left a gift for the Station at target (board position). See next_station_gifts.
func add_next_station_gift(target: int, giver_id: String, kind: String, scale: float = 1.0) -> void:
	_sync_plated_day()
	next_station_gifts.append({
		"target": target,
		"id": giver_id,
		"kind": kind,
		"scale": scale,
		"applied": false,
	})
	EventBus.next_station_gifts_changed.emit()


## Gifts waiting for or given to the Station at target today. kind "" returns every kind.
func get_next_station_gifts(target: int, kind: String = "") -> Array:
	_sync_plated_day()
	var found: Array = []
	for gift: Dictionary in next_station_gifts:
		if int(gift.get("target", -1)) != target:
			continue
		if not kind.is_empty() and str(gift.get("kind", "")) != kind:
			continue
		found.append(gift)
	return found


## Different Meals served today.
func different_meals_today() -> int:
	_sync_plated_day()
	return meal_serves_today.size()


## Meals served so far this Day.
func get_dishes_plated_today() -> int:
	_sync_plated_day()
	return dishes_plated_today


func _sync_plated_day() -> void:
	if dishes_plated_day == GameManager.current_round:
		return
	dishes_plated_day = GameManager.current_round
	dishes_plated_today = 0
	meal_serves_today.clear()
	serves_today.clear()
	stars_added_today = 0
	next_station_gifts.clear()


func record_card_destroyed(card: TileCard) -> void:
	if card == null:
		return
	cards_destroyed += 1


func record_condiment_used() -> void:
	condiments_used += 1


func _on_turn_started() -> void:
	_reset_hour_counters()


## Hour keys only. Add new Hour maps here when a card needs this-Hour fires, not Day or run.
func _reset_hour_counters() -> void:
	retriggers_this_hour = 0
	turn_plays.clear()


func _bump(store: Dictionary, key: String, amount: int = 1) -> void:
	store[key] = int(store.get(key, 0)) + amount


func _type_key(card_type: TileCard.TileCardType) -> String:
	var key: Variant = TileCard.TileCardType.find_key(card_type)
	if key == null:
		return str(int(card_type))
	return String(key)


func _string_int_dict(value: Variant) -> Dictionary:
	var result := {}
	if not value is Dictionary:
		return result
	for entry_key: Variant in value.keys():
		result[String(entry_key)] = int(value[entry_key])
	return result
