class_name StationPerk
extends Resource

## One passive a typed station grants at a level. Plain perks match cards seated on that station
## by tag, id, Meal course or Meal family, then add flat Flavour to their base and/or scale their whole output.
## Perks with more behaviour (level 3 and level 6 picks) extend this script and override the hooks.
## seg is always the row of the station that owns the perk. StationManager calls every hook.

## State key (hour_ prefixed, so it clears every Turn) for give_station_mult.
const STATION_MULT_STATE_KEY := "hour_station_mult_%d"

@export_multiline var description: String = ""
## Matches cards carrying any of these tags. TAG_KITCHENWARE matches by card type.
@export var target_tags: Array[StringName] = []
## Matches these card ids exactly, for perks such as "Steak Flavour is tripled".
@export var target_card_ids: Array[String] = []
## Matches Meals of any of these courses (MealCard.Course values).
@export var target_meal_courses: Array[int] = []
## Matches Meals of any of these families (MealCard.Family values).
@export var target_meal_families: Array[int] = []
## Matches the Meals whose ability gives to the next Station (the old Sauce & Dip Meals).
@export var target_next_station_meals: bool = false
## Flat Flavour added to a matching Ingredient's base amount, before every multiplier.
@export var flat_flavour: int = 0
## Multiplies a matching card's output for the whole activation. 1.0 means no change.
@export var output_scale: float = 1.0


func matches(card: TileCard) -> bool:
	if card == null:
		return false
	if card.id in target_card_ids:
		return true
	for tag: StringName in target_tags:
		if TileCard.matches_kind_filter(card, tag):
			return true
	var meal := card as MealCard
	if meal != null:
		if int(meal.course) in target_meal_courses or int(meal.family) in target_meal_families:
			return true
		if target_next_station_meals and meal.gives_to_next_station():
			return true
	return false


## True when meal matches this perk's Meal targets (course, family or Next Station Meal). Courses a
## perk on the Meal's station adds count (Fish & Chips).
func matches_meal(meal: MealCard, tile: Hex) -> bool:
	if meal == null:
		return false
	for course: int in target_meal_courses:
		if StationManager.meal_is_course(meal, tile, course):
			return true
	if int(meal.family) in target_meal_families:
		return true
	return target_next_station_meals and meal.gives_to_next_station()


#region --- Hooks (override in perk scripts) ---

## Flat Flavour for a card seated on this perk's own station.
func flat_flavour_on_station(_seg: int, _tile: Hex, card: TileCard) -> int:
	return flat_flavour if matches(card) else 0


## Output scale for a card seated on this perk's own station.
func output_scale_on_station(_seg: int, _tile: Hex, card: TileCard) -> float:
	return output_scale if matches(card) else 1.0


## Flat Flavour this station lends to a card on another station (card_seg != seg).
func flat_flavour_elsewhere(_seg: int, _card_seg: int, _tile: Hex, _card: TileCard) -> int:
	return 0


## Output scale this station lends to a card on another station (card_seg != seg).
func output_scale_elsewhere(_seg: int, _card_seg: int, _tile: Hex, _card: TileCard) -> float:
	return 1.0


## Right before a card on this station triggers, before its output is worked out.
func before_card_triggers(_seg: int, _tile: Hex, _card: TileCard) -> void:
	pass


## Right after a card on this station has triggered.
func after_card_triggered(_seg: int, _tile: Hex, _card: TileCard) -> void:
	pass


## A Meal was served on any station (meal_seg may differ from seg). Called while the Meal resolves.
func on_meal_served(_seg: int, _meal_seg: int, _tile: Hex, _meal: MealCard) -> void:
	pass


## Before the first card of the Hour triggers.
func on_hour_started(_seg: int) -> void:
	pass


func on_day_started(_seg: int) -> void:
	pass


## After the last Hour of the Day, before Garnishes are cleared.
func on_day_ended(_seg: int) -> void:
	pass


## Extra Garnish stacks a Garnish given to a card on this station by a Next Station Meal counts for.
func extra_sauce_garnish_stacks(_seg: int, _source_seg: int) -> int:
	return 0


## True when a Meal on this station counts as an extra course (Fish & Chips: Seafood counts as Side).
func meal_counts_as_course(_seg: int, _meal: MealCard, _course: int) -> bool:
	return false


## True when the Deep Fryer triggers this Ingredient on this station once more (Tempura).
func gets_extra_fryer_trigger(_seg: int, _card: TileCard) -> bool:
	return false


## True when Beverages on this station also count as served on the station at other_seg (Pairing).
func shares_beverages_with(_seg: int, _other_seg: int) -> bool:
	return false


## Flavour a Meal on this station adds to its own output, before its scales (Grilling, Cold).
## preview is true for chips and the Station menu, false when paying.
func meal_flavour(_seg: int, _tile: Hex, _meal: MealCard, _preview: bool) -> float:
	return 0.0


## +Mult a Meal on this station adds to its own output, before its scales (Fish, Roasting).
func meal_additive_mult(_seg: int, _tile: Hex, _meal: MealCard, _preview: bool) -> float:
	return 0.0


## A card on this station was just triggered again by something (a retrigger), after it paid.
func on_card_retriggered(_seg: int, _tile: Hex, _card: TileCard) -> void:
	pass


## Extra +Mult this perk gave the Station itself this Turn (Fry), for the Station menu breakdown.
func station_mult_this_turn(seg: int) -> float:
	return float(StationManager.get_state(seg).get(STATION_MULT_STATE_KEY % get_instance_id(), 0.0))


## Adds +Mult to the cooking Station (not Garnished, like Next Station gifts) and remembers it for
## the Station menu breakdown.
func give_station_mult(seg: int, tile: Hex, amount: float) -> void:
	if tile == null or tile.map == null or is_zero_approx(amount):
		return
	tile.map.add_turn_additive_mult_for_segment(seg, amount)
	var state := StationManager.get_state(seg)
	var key := STATION_MULT_STATE_KEY % get_instance_id()
	state[key] = float(state.get(key, 0.0)) + amount


#endregion --- Hooks ---
