class_name MealRules
extends RefCounted

## Meal family and course rules (Plan B, Dec 2026). Every Meal has one family (the Ingredient kind it
## is built on, MealCard.Family) and one course (when it is served, MealCard.Course).
## A family rule works only while the Meal sits on its home Station (StationType.home_families);
## Grain has no home and works anywhere. Course rules work on every Station.
## The rules themselves are paid by MealCard; this file holds their numbers, the player text and the
## board reads they share. Player text: the "Player-Facing Text (Meals Rework)" project doc.
## All numbers untuned.

#region --- Numbers ---
const MEAT_RECIPE_FLAVOUR_SHARE := 0.5
const SEAFOOD_MULT_PER_GARNISH := 1.0
const VEGETABLE_FLAVOUR_PER_KIND := 10.0
## Fruit triggers again when its Station cooks on one of the first FRUIT_FRESH_LAST_TURN Turns.
const FRUIT_FRESH_LAST_TURN := 2
const SWEET_GOLD := 1
const DAIRY_MULT_PER_KITCHENWARE_TRIGGER := 1.0
const GRAIN_STARS_PER_MULT := 3
const GRAIN_MULT := 1.0

const APPETIZER_MULT := 2.0
const APPETIZER_MAIN_MULT := 1.0
const MAIN_INGREDIENT_FLAVOUR := 10.0
const SIDE_MULT := 2.0
const SIDE_MAIN_MULT := 4.0
const DESSERT_MULT_PER_COURSE := 1.0
const BEVERAGE_XMULT := 1.10
#endregion --- Numbers ---

const COURSES: Array[int] = [
	MealCard.Course.APPETIZER,
	MealCard.Course.MAIN,
	MealCard.Course.SIDE,
	MealCard.Course.DESSERT,
	MealCard.Course.BEVERAGE,
]

const FAMILIES: Array[int] = [
	MealCard.Family.MEAT,
	MealCard.Family.SEAFOOD,
	MealCard.Family.VEGETABLE,
	MealCard.Family.FRUIT,
	MealCard.Family.SWEET,
	MealCard.Family.DAIRY,
	MealCard.Family.GRAIN,
]


#region --- Labels and text ---
static func course_label(course: int) -> String:
	match course:
		MealCard.Course.APPETIZER:
			return "Appetizer"
		MealCard.Course.MAIN:
			return "Main"
		MealCard.Course.SIDE:
			return GameTerms.SIDE
		MealCard.Course.DESSERT:
			return GameTerms.DESSERT
		MealCard.Course.BEVERAGE:
			return GameTerms.BEVERAGE
	return ""


static func family_label(family: int) -> String:
	match family:
		MealCard.Family.MEAT:
			return GameTerms.MEAT
		MealCard.Family.SEAFOOD:
			return GameTerms.SEAFOOD
		MealCard.Family.VEGETABLE:
			return GameTerms.VEGETABLE
		MealCard.Family.FRUIT:
			return GameTerms.FRUIT
		MealCard.Family.SWEET:
			return GameTerms.SWEET
		MealCard.Family.DAIRY:
			return GameTerms.DAIRY
		MealCard.Family.GRAIN:
			return GameTerms.GRAIN
	return ""


## "Seafood Appetizer": the first line of a Meal's recipe tooltip.
static func header_label(meal: MealCard) -> String:
	if meal == null:
		return ""
	var parts: PackedStringArray = []
	var family := family_label(meal.family)
	if not family.is_empty():
		parts.append(family)
	var course := course_label(meal.course)
	if not course.is_empty():
		parts.append(course)
	return " ".join(parts)


static func family_rule_text(family: int) -> String:
	match family:
		MealCard.Family.MEAT:
			return "Gains half the {flavour} of the Ingredients in its recipe."
		MealCard.Family.SEAFOOD:
			return "+%d {mult} for each {garnish} stack on its Station." % int(SEAFOOD_MULT_PER_GARNISH)
		MealCard.Family.VEGETABLE:
			return "+%d {flavour} for each different Ingredient kind on its Station." % int(VEGETABLE_FLAVOUR_PER_KIND)
		MealCard.Family.FRUIT:
			return "Triggers again if its Station cooks on Turn 1 or 2."
		MealCard.Family.SWEET:
			return "+%d Gold when served." % SWEET_GOLD
		MealCard.Family.DAIRY:
			return "+%d {mult} each time a Kitchenware triggers a card on its Station this Turn." % int(DAIRY_MULT_PER_KITCHENWARE_TRIGGER)
		MealCard.Family.GRAIN:
			return "+%d {mult} for every %d star levels on its Station." % [int(GRAIN_MULT), GRAIN_STARS_PER_MULT]
	return ""


## "Works on a Grilling Station." Read from the Stations' home_families, so it follows the data.
static func family_home_text(family: int) -> String:
	if family == MealCard.Family.GRAIN:
		return "Works on any Station."
	var names: PackedStringArray = []
	for station_type: StationType in StationManager.get_station_types():
		if family in station_type.home_families:
			names.append("a %s" % station_type.display_name)
	if names.is_empty():
		return "Has no home Station."
	return "Works on %s." % " or ".join(names)


static func course_rule_text(course: int) -> String:
	match course:
		MealCard.Course.APPETIZER:
			return "+%d {mult} when served. Mains served later this Day gain +%d {mult}." % [int(APPETIZER_MULT), int(APPETIZER_MAIN_MULT)]
		MealCard.Course.MAIN:
			return "Ingredients that complete its recipe gain +%d {flavour}." % int(MAIN_INGREDIENT_FLAVOUR)
		MealCard.Course.SIDE:
			return side_bonus_text()
		MealCard.Course.DESSERT:
			return "+%d {mult} for each different course on the board." % int(DESSERT_MULT_PER_COURSE)
		MealCard.Course.BEVERAGE:
			return "x%.2f {mult} when served." % BEVERAGE_XMULT
	return ""


## The Side course rule, also the "Side bonus" keyword tooltip.
static func side_bonus_text() -> String:
	return "The other Meal on its Station gains +%d {mult}, or +%d {mult} if it is a Main." % [int(SIDE_MULT), int(SIDE_MAIN_MULT)]


static func family_status_text(meal: MealCard, tile: Hex) -> String:
	return "Active" if is_family_rule_active(meal, tile) else "Not on its home Station"
#endregion --- Labels and text ---


#region --- Board reads ---
## True when the Meal's family rule works where it sits: its Station is one of the family's homes.
## Grain works everywhere. Off the board (hand, Merchant) a non-Grain rule is not active.
static func is_family_rule_active(meal: MealCard, tile: Hex) -> bool:
	if meal == null or meal.family == MealCard.Family.NONE:
		return false
	if meal.family == MealCard.Family.GRAIN:
		return true
	if tile == null or tile.map == null:
		return false
	var station_type := StationManager.get_station_type(tile.map.get_segment_index(tile.coordinates))
	return station_type != null and meal.family in station_type.home_families


## The Turn (1-based) on which the Station at segment cooks today: cook order, so Reverse Service
## counts too. -1 when it does not cook today.
static func cook_turn_for_segment(map: HexTileMap, segment: int) -> int:
	if map == null or segment < 0:
		return -1
	for hour in range(1, GameManager.get_max_turns_per_round() + 1):
		if map.get_cooking_segment_for_hour(hour) == segment:
			return hour
	return -1


## Turns this Day before the Station at segment cooks (0 on Turn 1).
static func turns_before_cook(map: HexTileMap, segment: int) -> int:
	return maxi(cook_turn_for_segment(map, segment) - 1, 0)


## The next Station down by board position, also during Reverse Service. -1 for the last one.
static func next_station(map: HexTileMap, segment: int) -> int:
	if map == null or segment < 0 or segment + 1 >= map.get_segment_count():
		return -1
	return segment + 1


## Placed Meals on a Station (both Meal slots).
static func meals_on_segment(map: HexTileMap, segment: int) -> Array[Hex]:
	var hexes: Array[Hex] = []
	if map == null or segment < 0:
		return hexes
	for hex: Hex in map.get_hexes_in_segment(segment):
		if hex.active_tile_card is MealCard:
			hexes.append(hex)
	return hexes


## A card triggered: the Meals on its Station hear about it (Ceviche's Lemon, Honey-Glazed Salmon).
static func after_station_card_triggered(tile: Hex, card: TileCard) -> void:
	if tile == null or tile.map == null or card == null:
		return
	for hex: Hex in meals_on_segment(tile.map, tile.map.get_segment_index(tile.coordinates)):
		var meal := hex.active_tile_card as MealCard
		if meal != null and meal != card:
			meal.on_station_card_triggered(hex, tile, card)
#endregion --- Board reads ---


#region --- Next Station gifts ---
## +Mult waiting for the Station at segment from Meals served on the Station above it (Guacamole,
## Tapenade). Read for the rating panel and the Station chip before it cooks. Not yet applied only.
static func waiting_station_mult(map: HexTileMap, segment: int) -> float:
	var total := 0.0
	for gift: Dictionary in RunLedger.get_next_station_gifts(segment, "station"):
		if bool(gift.get("applied", false)):
			continue
		total += _station_gift_amount(map, segment, gift)
	return total


## The Station at segment starts cooking: gifts waiting for it land now. Station +Mult goes on the
## Station (no Garnish); Garnish gifts go on its matching Meals.
static func apply_next_station_gifts(map: HexTileMap, segment: int) -> void:
	if map == null or segment < 0:
		return
	for gift: Dictionary in RunLedger.get_next_station_gifts(segment):
		if bool(gift.get("applied", false)):
			continue
		match str(gift.get("kind", "")):
			"station":
				gift["applied"] = true
				var amount := _station_gift_amount(map, segment, gift)
				if not is_zero_approx(amount):
					map.add_turn_additive_mult_for_segment(segment, amount)
			"garnish":
				gift["applied"] = true
				var giver := _giver(gift)
				if giver == null:
					continue
				for hex: Hex in meals_on_segment(map, segment):
					var meal := hex.active_tile_card as MealCard
					if meal != null and giver.next_station_garnishes(meal):
						meal.add_garnish()
	EventBus.next_station_gifts_changed.emit()


static func _station_gift_amount(map: HexTileMap, segment: int, gift: Dictionary) -> float:
	var giver := _giver(gift)
	if giver == null:
		return 0.0
	return giver.next_station_mult(map, segment) * float(gift.get("scale", 1.0))


static func _giver(gift: Dictionary) -> MealCard:
	return GameManager.get_tile_card_by_id(str(gift.get("id", ""))) as MealCard
#endregion --- Next Station gifts ---
