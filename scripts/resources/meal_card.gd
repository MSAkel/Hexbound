class_name MealCard
extends TileCard

## Seated in a Meal slot at the end of a station. Its requirements count the cards on that
## station's regular spots. A served Meal pays its own output and counts toward the station's level.
## Serving itself pays no Gold; only Meals whose own text says so do. A Meal whose requirements are missing shows Failed.
## Subclasses describe their output in _meal_outputs so the chip and the payout share one formula.

const DEEP_FRYER_ID := "deep_fryer"

## When the Meal is served (Plan B, Dec 2026). Sets the course rule (MealRules), which works on every
## Station. This was the old menu category: values are saved in .tres files as ints, so append new
## courses at the end and never reorder. Retired values, leave them unused: 1 Meat, 2 Poultry,
## 3 Seafood, 4 Salad, 7 Sauce & Dip (Meat and Seafood are families now, Salad is the Vegetable
## family, Sauce & Dip became the Next Station Meals).
enum Course {
	NONE = 0,
	DESSERT = 5,
	SIDE = 6,
	BEVERAGE = 8,
	APPETIZER = 9,
	MAIN = 10,
}

## The Ingredient kind the Meal is built on. Sets its home Station (StationType.home_families) and
## its family rule (MealRules), which works only there; Grain works anywhere. Separate from
## ingredient_tags on purpose: kind queries such as "per Meat on its Station" read those tags and
## must not count Meals. Saved as ints: append only.
enum Family {
	NONE = 0,
	MEAT = 1,
	SEAFOOD = 2,
	VEGETABLE = 3,
	FRUIT = 4,
	SWEET = 5,
	DAIRY = 6,
	GRAIN = 7,
}

@export var course: Course = Course.NONE
@export var family: Family = Family.NONE
## Shows as "???" in the Collection until this Meal has been in the player's deck once
## (CollectionStats). Off for every Meal at launch.
@export var hidden_until_discovered: bool = false

## Station requirements, counted across the station's regular spots (plus Passed Ingredients).
@export var recipe_vegetable_count: int = 0
@export var recipe_fruit_count: int = 0
@export var recipe_meat_count: int = 0
@export var recipe_seafood_count: int = 0
@export var recipe_dairy_count: int = 0
@export var recipe_sweet_count: int = 0
@export var recipe_seasoning_count: int = 0
@export var recipe_grain_count: int = 0
## No Meal asks for Kitchenware since Kitchenware left recipes (Nov 2026). Kept so old content loads.
@export var recipe_kitchenware_count: int = 0
## Named Ingredients that must sit on the station, by id. One per entry, in recipe order.
@export var recipe_required_card_ids: Array[String] = []

## Fresh (Fruit family) repeats queued and not yet resolved, so a Fresh repeat does not repeat itself.
var _fresh_repeats_pending := 0


## Card faces and the inspect panel show "<Family> <Course>", such as Seafood Appetizer, instead of
## the Dish or Beverage tag. Falls back to the tags when neither is set.
func get_distinct_recipe_tag_label() -> String:
	var label := MealRules.header_label(self)
	if label.is_empty():
		return super.get_distinct_recipe_tag_label()
	return label


func is_family_rule_active(tile: Hex) -> bool:
	return MealRules.is_family_rule_active(self, tile)


## What one fire of this Meal produces. multiplicative_mult of 1.0 means none.
class Output:
	var flavour := 0
	var additive_mult := 0.0
	var multiplicative_mult := 1.0

	func has_additive_mult() -> bool:
		return not is_zero_approx(additive_mult)

	func has_multiplicative_mult() -> bool:
		return not is_equal_approx(multiplicative_mult, 1.0) and not is_zero_approx(multiplicative_mult)


func _on_activate_tile_card(tile: Hex) -> void:
	var is_fresh_repeat := _fresh_repeats_pending > 0
	if is_fresh_repeat:
		_fresh_repeats_pending -= 1
	if not is_recipe_ready(tile):
		failed_tile_card_text(tile)
		EventBus.meal_fired.emit(self, false)
		StaffManager.after_meal_failed(tile, self)
		return
	EventBus.meal_fired.emit(self, true)
	# activate_tile_card already folded station perks into this fire's output scale.
	var output := _read_output(tile, false, 1.0)
	if output.flavour > 0:
		add_flavour(tile, output.flavour)
	if output.has_additive_mult():
		add_additive_mult(tile, output.additive_mult)
	if output.has_multiplicative_mult():
		multiply_multiplicative_mult(tile, output.multiplicative_mult)
	_serve(tile)
	_after_served(tile, is_fresh_repeat)


## Family rules that act on a serve (Sweet Gold, Fruit's Fresh repeat) and the Meal's own gift to
## the next Station. A retrigger is a trigger, so every serve does this again.
func _after_served(tile: Hex, is_fresh_repeat: bool) -> void:
	if tile == null or tile.map == null:
		return
	if is_family_rule_active(tile):
		match family:
			Family.SWEET:
				_add_quiet_gold(tile, MealRules.SWEET_GOLD)
			Family.FRUIT:
				var cook_turn := MealRules.cook_turn_for_segment(tile.map, _get_segment_index(tile))
				if not is_fresh_repeat and cook_turn >= 1 and cook_turn <= MealRules.FRUIT_FRESH_LAST_TURN:
					var again: Array[TileCard] = [self]
					if tile.map.queue_tile_card_triggers(again, [], tile) > 0:
						_fresh_repeats_pending += 1
	_on_served(tile)
	var target := MealRules.next_station(tile.map, _get_segment_index(tile))
	if target >= 0:
		_leave_next_station_gift(tile, target)


## The Meal's own effect after each serve (Chicken Curry). Does nothing by default.
func _on_served(_tile: Hex) -> void:
	pass


## Another card on this Meal's Station triggered (card on card_tile). meal_tile is this Meal's spot.
## Does nothing by default.
func on_station_card_triggered(_meal_tile: Hex, _card_tile: Hex, _card: TileCard) -> void:
	pass


func reset_hour_product_snapshot() -> void:
	super.reset_hour_product_snapshot()
	_fresh_repeats_pending = 0


## Meal output for this fire. preview is true for chips, false when paying.
## Keys: flavour (int), additive_mult (float), multiplicative_mult (float, 1.0 = none).
func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	return {}


## _meal_outputs as an Output. scale multiplies Flavour and +Mult, the way an activation scale does.
## On xMult it boosts only the part above x1, matching multiply_multiplicative_mult.
## star_scale joins scale: stars follow the same rule.
func _read_output(tile: Hex, preview: bool, scale: float, star_scale: float = 1.0) -> Output:
	var raw := _meal_outputs(tile, preview)
	var total_scale := scale * star_scale
	var output := Output.new()
	var flavour := float(raw.get("flavour", 0)) + _rule_flavour(tile, preview)
	output.flavour = int(round(flavour * total_scale))
	# The chef's Meal bonus (Pitmaster), the Sweets on the station (kind rule), the family and course
	# rules and the +Mult other Meals give this one join the Meal's own +Mult before every
	# multiplier, so its Garnish and stars boost them too.
	var additive := float(raw.get("additive_mult", 0.0)) + GameManager.chef.meal_extra_mult(tile, self)
	additive += IngredientKindRules.sweet_meal_mult(self, tile)
	additive += _rule_additive_mult(tile, preview) + received_mult(tile)
	output.additive_mult = additive * total_scale
	output.multiplicative_mult = float(raw.get("multiplicative_mult", 1.0))
	if course == Course.BEVERAGE:
		output.multiplicative_mult *= MealRules.BEVERAGE_XMULT
	if output.has_multiplicative_mult():
		output.multiplicative_mult = scale_multiplicative_mult(output.multiplicative_mult, total_scale)
	return output


## Every served Meal adds a serving for its station. Gold only comes from a Meal's own effect.
func _serve(tile: Hex) -> void:
	var appetizer_bonus := 0.0
	if course == Course.APPETIZER:
		appetizer_bonus = MealRules.APPETIZER_MAIN_MULT * appetizer_bonus_scale(tile)
	RunLedger.record_dish_plated(self, _get_segment_index(tile), appetizer_bonus)
	if _missing_ingredient_count(tile) > 0:
		StaffManager.notify_dish_discount_used(tile)
	StationManager.record_serving(_get_segment_index(tile))
	StationManager.on_meal_served(tile, self)
	GameManager.chef.on_meal_served(tile, self)
	StaffManager.after_meal_served(tile, self)


## Meal Gold goes straight to the total. No float or sound on the Meal itself.
func _add_quiet_gold(tile: Hex, amount: int) -> void:
	if tile != null and tile.map != null:
		tile.map.add_turn_gold_for_tile(tile, amount)


## What the stars add right now: this Meal's output with its stars minus the same output at 1 star.
func get_star_bonus(tile: Hex = null) -> Dictionary:
	var bonus := {"flavour": 0, "mult": 0.0}
	if star_level <= 1:
		return bonus
	var scale := StationManager.output_scale_for(tile, self)
	var with_stars := _read_output(tile, true, scale, star_output_scale())
	var at_one_star := _read_output(tile, true, scale, 1.0)
	bonus["flavour"] = with_stars.flavour - at_one_star.flavour
	bonus["mult"] = with_stars.additive_mult - at_one_star.additive_mult
	return bonus


## Primary number is Flavour, else Mult. One extra slot shows Mult or xMult beside it.
func get_board_chip(tile: Hex = null) -> Dictionary:
	if tile != null and tile.map != null and not is_recipe_ready(tile):
		return _hidden_board_chip()
	# Idle in a locked second slot. It pays nothing until the station is level 3 again.
	if tile != null and StationManager.is_meal_slot_locked(tile.coordinates):
		return _hidden_board_chip()
	if tile != null and EventManager.is_card_blocked(tile):
		return _hidden_board_chip()
	var output := _read_output(tile, true, StationManager.output_scale_for(tile, self), star_output_scale())
	var chip: Dictionary
	if output.flavour > 0:
		chip = _amount_board_chip(output.flavour, ICON_FLAVOUR)
		if output.has_additive_mult():
			return _with_mult_extra(chip, CountingNumber.format_additive_mult(output.additive_mult), output.additive_mult)
	elif output.has_additive_mult():
		chip = _amount_board_chip_float(output.additive_mult, ICON_MULT)
	elif output.has_multiplicative_mult():
		return _multiplicative_mult_board_chip(output.multiplicative_mult)
	else:
		return _hidden_board_chip()
	if output.has_multiplicative_mult():
		var xmult_text := CountingNumber.format_multiplicative_mult(output.multiplicative_mult)
		return _with_mult_extra(chip, xmult_text, output.multiplicative_mult)
	return chip


func _with_mult_extra(chip: Dictionary, text: String, amount: float) -> Dictionary:
	chip["extra_text"] = text
	chip["extra_icon"] = ICON_MULT
	chip["extra_amount"] = amount
	return chip


func get_trigger_preview_coords(hover_tile: Hex) -> Array[Vector2i]:
	return get_trigger_preview_gold_coords(hover_tile)


## Station cards this Meal's requirements can use.
func get_trigger_preview_gold_coords(hover_tile: Hex) -> Array[Vector2i]:
	return _coords_for_placed_tile_cards(hover_tile, _matching_station_cards(hover_tile))


#region --- Requirements ---
## True when this Meal would be served if it fired now. Its requirements are met and it is not
## idle in a locked second Meal slot. A Failed or idle Meal does not count.
func is_serving(tile: Hex) -> bool:
	if tile == null or tile.map == null:
		return false
	if StationManager.is_meal_slot_locked(tile.coordinates):
		return false
	# Sealed Plates, 86'd and No Repeats.
	if EventManager.is_card_blocked(tile):
		return false
	return is_recipe_ready(tile)


## Number of cards the requirements ask for, before any staff discount.
func get_recipe_size() -> int:
	var total := recipe_required_card_ids.size()
	for count: int in _recipe_slot_counts().values():
		total += count
	return total


## Ingredient requirements staff let this Meal skip. Kitchenware and named cards are never waived.
func get_waived_ingredient_slots() -> int:
	var ingredient_slots := get_recipe_size() - recipe_kitchenware_count - recipe_required_card_ids.size()
	return clampi(StaffManager.dish_ingredient_discount(), 0, maxi(ingredient_slots, 0))


## True when the station holds everything this Meal asks for.
func is_recipe_ready(tile: Hex) -> bool:
	if get_recipe_size() <= 0:
		return true
	if tile == null or tile.map == null:
		return false
	var cards := _station_cards(tile)
	for card_id: String in recipe_required_card_ids:
		if not cards.any(func(card: TileCard) -> bool: return card.id == card_id):
			return false
	if _missing_for_tag(cards, TAG_KITCHENWARE) > 0:
		return false
	return _missing_ingredient_count(tile) <= get_waived_ingredient_slots()


## Cards the station still needs before this Meal is ready. 0 means ready.
func get_missing_card_count(tile: Hex) -> int:
	if get_recipe_size() <= 0:
		return 0
	if tile == null or tile.map == null:
		return get_recipe_size()
	var cards := _station_cards(tile)
	var missing := 0
	for card_id: String in recipe_required_card_ids:
		if not cards.any(func(card: TileCard) -> bool: return card.id == card_id):
			missing += 1
	missing += _missing_for_tag(cards, TAG_KITCHENWARE)
	missing += maxi(0, _missing_ingredient_count(tile) - get_waived_ingredient_slots())
	return missing


## Inspect copy for the hover panel. Lists the requirements only.
func get_inspect_recipe_text(_tile: Hex = null) -> String:
	var bag := _recipe_bag_text()
	if bag.is_empty():
		return ""
	var waived := get_waived_ingredient_slots()
	if waived > 0:
		bag = "%s (any %d Ingredient optional)" % [bag, waived]
	return "Recipe: %s" % bag


## One entry per requirement, in inspect text order, with how many of it the Meal's station
## already holds (same counting as is_recipe_ready, waived slots not applied). A null tile has none.
func get_recipe_requirements(tile: Hex) -> Array[StationType.Requirement]:
	var out: Array[StationType.Requirement] = []
	var cards: Array[TileCard] = _station_cards(tile)
	for card_id: String in recipe_required_card_ids:
		var template := GameManager.get_tile_card_by_id(card_id)
		var label := template.name if template != null else card_id.capitalize()
		var icon_texture: Texture2D = template.icon if template != null else null
		var have := 1 if cards.any(func(card: TileCard) -> bool: return card.id == card_id) else 0
		out.append(StationType.Requirement.new(label, icon_texture, 1, have))
	var counts := _recipe_slot_counts()
	for tag: StringName in counts:
		var count := int(counts[tag])
		if count <= 0:
			continue
		var label := GameTerms.get_ingredient_kind_label(tag)
		# Kitchenware and Seafood read the same singular and plural.
		if count > 1 and tag != TAG_KITCHENWARE and tag != TAG_SEAFOOD:
			label += "s"
		var have := count - _missing_for_tag(cards, tag)
		out.append(StationType.Requirement.new(
			"%d %s" % [count, label], FeastStatIcons.get_ingredient_kind_icon(tag), count, have
		))
	return out


## Hover tooltip copy for a Meal card: one recipe slot per line, each with its icon on the left
## ("Any Seafood" for an "any" slot). RecipeTooltip puts "<Family> <Course>" and "Recipe" above it.
func get_recipe_tooltip_bbcode(icon_size: int) -> String:
	var lines := _recipe_icon_parts(icon_size)
	if lines.is_empty():
		return ""
	var waived := get_waived_ingredient_slots()
	if waived > 0:
		lines.append("(any %d Ingredient optional)" % waived)
	return "\n".join(lines)


## One BBCode entry per recipe slot (icon, then the named card or "Any <kind>"), in recipe order.
func _recipe_icon_parts(icon_size: int) -> PackedStringArray:
	var parts: PackedStringArray = []
	for card_id: String in recipe_required_card_ids:
		var template := GameManager.get_tile_card_by_id(card_id)
		var label := template.name if template != null else card_id.capitalize()
		parts.append(_icon_bbcode(template.icon if template != null else null, icon_size) + label)
	var counts := _recipe_slot_counts()
	for tag: StringName in counts:
		for _i in int(counts[tag]):
			parts.append(_icon_bbcode(FeastStatIcons.get_ingredient_kind_icon(tag), icon_size) + any_slot_label(tag))
	return parts


## "Any Seafood": how a recipe names an "any" slot.
static func any_slot_label(tag: StringName) -> String:
	return "Any %s" % GameTerms.get_ingredient_kind_label(tag)


static func _icon_bbcode(texture: Texture2D, icon_size: int) -> String:
	return FeastStatIcons.inline_bbcode(texture, icon_size)


## One entry per required card, in inspect text order. Keys: icon (Texture2D), kind (StringName,
## empty for a named card). A count of 2 lists the kind twice.
func get_requirement_icons() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for card_id: String in recipe_required_card_ids:
		var template := GameManager.get_tile_card_by_id(card_id)
		var icon_texture: Texture2D = template.icon if template != null and template.icon != null else FeastStatIcons.PLACEHOLDER
		entries.append({"icon": icon_texture, "kind": &""})
	var counts := _recipe_slot_counts()
	for tag: StringName in counts:
		for _i in int(counts[tag]):
			entries.append({"icon": FeastStatIcons.get_ingredient_kind_icon(tag), "kind": tag})
	return entries


## Cards on this Meal's station regular spots, plus Ingredients a Cutting Board on the station
## above passed down to it (Passed). Requirements and "for each" effects read these.
## Meals never fill requirements.
func _station_cards(tile: Hex) -> Array[TileCard]:
	var cards := _own_station_cards(tile)
	cards.append_array(_passed_in_cards(tile))
	return cards


## Cards seated on this Meal's station regular spots only. Flavour reads use these, since a
## Passed Ingredient counts on this station but does not pay its Flavour here.
func _own_station_cards(tile: Hex) -> Array[TileCard]:
	if tile == null or tile.map == null:
		return []
	return tile.map.get_regular_tile_cards(_get_segment_index(tile))


## Ingredients passed down to this Meal's station by a Cutting Board on the station above.
func _passed_in_cards(tile: Hex) -> Array[TileCard]:
	var board := _board(tile)
	if board == null:
		return []
	return board.passed_into_segment(_get_segment_index(tile))


func _matching_station_cards(tile: Hex) -> Array[TileCard]:
	var matching: Array[TileCard] = []
	var counts := _recipe_slot_counts()
	for card: TileCard in _station_cards(tile):
		if card.id in recipe_required_card_ids:
			matching.append(card)
			continue
		for tag: StringName in counts:
			if int(counts[tag]) > 0 and matches_kind_filter(card, tag):
				matching.append(card)
				break
	return matching


## Ingredient kinds the recipe names: the printed kinds of its named cards and its "any" slots.
func get_recipe_kinds() -> Array[StringName]:
	var kinds: Array[StringName] = []
	for card_id: String in recipe_required_card_ids:
		var template := GameManager.get_tile_card_by_id(card_id)
		if template == null:
			continue
		for tag: StringName in template.ingredient_tags:
			if tag in RECIPE_INGREDIENT_TAGS and tag not in kinds:
				kinds.append(tag)
	var counts := _recipe_slot_counts()
	for tag: StringName in counts:
		if int(counts[tag]) > 0 and tag in RECIPE_INGREDIENT_TAGS and tag not in kinds:
			kinds.append(tag)
	return kinds


## Kind tag -> how many cards of that kind the recipe asks for (named cards not included).
func get_recipe_kind_counts() -> Dictionary:
	return _recipe_slot_counts()


func _recipe_slot_counts() -> Dictionary:
	return {
		TAG_VEGETABLE: recipe_vegetable_count,
		TAG_FRUIT: recipe_fruit_count,
		TAG_MEAT: recipe_meat_count,
		TAG_SEAFOOD: recipe_seafood_count,
		TAG_DAIRY: recipe_dairy_count,
		TAG_SWEET: recipe_sweet_count,
		TAG_SEASONING: recipe_seasoning_count,
		TAG_GRAIN: recipe_grain_count,
		TAG_KITCHENWARE: recipe_kitchenware_count,
	}


func _missing_for_tag(cards: Array[TileCard], tag: StringName) -> int:
	var needed := int(_recipe_slot_counts().get(tag, 0))
	if needed <= 0:
		return 0
	return maxi(needed - _filter_tile_cards_by_kind(_cards_left_for_kind_slots(cards, tag), tag).size(), 0)


## Station cards minus one copy of each named requirement printed with this kind. A named card
## never fills a kind slot of its own printed kind (Chocolate Cake still needs a second Sweet),
## but a kind a Kitchenware gave it can fill another slot (Seasoned Corn covers Grilled Corn).
func _cards_left_for_kind_slots(cards: Array[TileCard], tag: StringName) -> Array[TileCard]:
	if recipe_required_card_ids.is_empty():
		return cards
	var left: Array[TileCard] = cards.duplicate()
	for card_id: String in recipe_required_card_ids:
		for i in left.size():
			if left[i].id == card_id:
				if TileCard.matches_kind_filter(left[i], tag, false):
					left.remove_at(i)
				break
	return left


## Ingredient requirements the station does not cover. Staff discounts can waive these.
func _missing_ingredient_count(tile: Hex) -> int:
	var cards := _station_cards(tile)
	var missing := 0
	for tag: StringName in RECIPE_INGREDIENT_TAGS:
		missing += _missing_for_tag(cards, tag)
	return missing


func _recipe_bag_text() -> String:
	var parts: PackedStringArray = []
	for card_id: String in recipe_required_card_ids:
		var template := GameManager.get_tile_card_by_id(card_id)
		parts.append(template.name if template != null else card_id.capitalize())
	var counts := _recipe_slot_counts()
	for tag: StringName in counts:
		for _i in int(counts[tag]):
			parts.append(any_slot_label(tag))
	return ", ".join(parts)
#endregion --- Requirements ---


#region --- Family and course rules ---
## Flavour this Meal's family rule adds to its own output, before its scales.
func _rule_flavour(tile: Hex, preview: bool) -> float:
	if tile == null or tile.map == null or not is_family_rule_active(tile):
		return 0.0
	match family:
		Family.MEAT:
			var own := _own_station_cards(tile)
			var total := 0
			for card: TileCard in claimed_recipe_cards(tile):
				if card in own:
					total += _card_flavour(tile, card, preview)
			return MealRules.MEAT_RECIPE_FLAVOUR_SHARE * float(total)
		Family.VEGETABLE:
			return MealRules.VEGETABLE_FLAVOUR_PER_KIND * float(_station_ingredient_kinds(tile).size())
	return 0.0


## +Mult this Meal's course rule and family rule add to its own output, before its scales.
func _rule_additive_mult(tile: Hex, preview: bool) -> float:
	var mult := 0.0
	match course:
		Course.APPETIZER:
			mult += MealRules.APPETIZER_MULT * appetizer_bonus_scale(tile)
		Course.DESSERT:
			mult += MealRules.DESSERT_MULT_PER_COURSE * float(_courses_on_board(tile).size())
	if tile == null or tile.map == null or not is_family_rule_active(tile):
		return mult
	match family:
		Family.SEAFOOD:
			mult += MealRules.SEAFOOD_MULT_PER_GARNISH * float(_station_garnish_stacks(tile))
		Family.DAIRY:
			mult += MealRules.DAIRY_MULT_PER_KITCHENWARE_TRIGGER * float(_station_kitchenware_triggers(tile, preview))
		Family.GRAIN:
			mult += MealRules.GRAIN_MULT * floorf(float(_station_star_levels(tile)) / float(MealRules.GRAIN_STARS_PER_MULT))
	return mult


## +Mult other Meals give this one: the Side bonus of a Side on its Station, Appetizers served earlier
## today (Mains), the reach of Beverages on its Station or served earlier today on another Station, and
## gifts from the Station above (Soda, Shrimp Cocktail). It goes on this Meal, so its Garnish boosts it.
func received_mult(tile: Hex) -> float:
	if tile == null or tile.map == null:
		return 0.0
	var segment := _get_segment_index(tile)
	if segment < 0:
		return 0.0
	var total := 0.0
	for hex: Hex in MealRules.meals_on_segment(tile.map, segment):
		var other := hex.active_tile_card as MealCard
		if other == null or other == self or not other.is_serving(hex):
			continue
		if StationManager.meal_is_course(other, hex, Course.SIDE):
			total += other.side_bonus_amount(self, hex)
		total += other.reach_mult_for(self)
	for entry: Dictionary in RunLedger.get_serves_today():
		if course == Course.MAIN and int(entry.get("course", 0)) == Course.APPETIZER:
			total += float(entry.get("appetizer_bonus", 0.0))
		if int(entry.get("segment", -1)) == segment:
			continue
		var beverage := template_of(str(entry.get("id", "")))
		if beverage != null:
			total += beverage.reach_mult_for(self)
	for gift: Dictionary in RunLedger.get_next_station_gifts(segment, "meal"):
		var giver := template_of(str(gift.get("id", "")))
		if giver != null:
			total += giver.next_station_meal_mult_for(self)
	return total


## Multiplies this Appetizer's course rule (both parts). Ricotta overrides it.
func appetizer_bonus_scale(_tile: Hex) -> float:
	return 1.0


## +Mult this Side gives the other Meal on its Station. French Fries and Mashed Potatoes override it.
func side_bonus_amount(receiver: MealCard, _tile: Hex) -> float:
	if receiver != null and receiver.course == Course.MAIN:
		return MealRules.SIDE_MAIN_MULT
	return MealRules.SIDE_MULT


## +Mult a Beverage gives receiver on its own Station and on Stations that cook later today (Wine,
## Beer, Hot Chocolate). 0 for every other Meal.
func reach_mult_for(_receiver: MealCard) -> float:
	return 0.0


## True for Meals whose ability gives to the next Station (the old Sauce & Dip perks read it).
func gives_to_next_station() -> bool:
	return false


## Called on every serve when there is a Station below this one (board position). Next Station Meals
## leave their gift with RunLedger.add_next_station_gift.
func _leave_next_station_gift(_tile: Hex, _target: int) -> void:
	pass


## +Mult a "station" gift gives the Station at segment when it starts cooking, before scale.
func next_station_mult(_map: HexTileMap, _segment: int) -> float:
	return 0.0


## +Mult a "meal" gift gives receiver on the next Station.
func next_station_meal_mult_for(_receiver: MealCard) -> float:
	return 0.0


## True when a "garnish" gift Garnishes receiver on the next Station.
func next_station_garnishes(_receiver: MealCard) -> bool:
	return false


## The catalog copy of a Meal by id (giver lookups for ledger entries). Null for anything else.
static func template_of(meal_id: String) -> MealCard:
	if meal_id.is_empty():
		return null
	return GameManager.get_tile_card_by_id(meal_id) as MealCard


## The Turn (1-based) this Meal's Station cooks today, by cook order. -1 off the board.
func _cook_turn(tile: Hex) -> int:
	if tile == null or tile.map == null:
		return -1
	return MealRules.cook_turn_for_segment(tile.map, _get_segment_index(tile))


## Turns this Day before this Meal's Station cooks.
func _turns_before_cook(tile: Hex) -> int:
	if tile == null or tile.map == null:
		return 0
	return MealRules.turns_before_cook(tile.map, _get_segment_index(tile))


## Times a Meal matching filter (Callable taking the ledger entry) was served earlier today.
func _served_earlier_today(filter: Callable) -> int:
	var count := 0
	for entry: Dictionary in RunLedger.get_serves_today():
		if bool(filter.call(entry)):
			count += 1
	return count


func _served_earlier_today_by_id(meal_id: String) -> int:
	return _served_earlier_today(func(entry: Dictionary) -> bool: return str(entry.get("id", "")) == meal_id)
#endregion --- Family and course rules ---


#region --- Recipe claims ---
## The station cards that fill this Meal's recipe, one per slot: named cards first, then each "any"
## slot takes the first matching card in trigger order. The Meals on a Station claim in Meal slot
## order, and each prefers cards no earlier Meal claimed; two Meals share a card only when there is
## no second match. Incomplete recipes return what they could claim.
func claimed_recipe_cards(tile: Hex) -> Array[TileCard]:
	if tile == null or tile.map == null:
		return []
	var cards := _station_cards(tile)
	var taken := {}
	for hex: Hex in MealRules.meals_on_segment(tile.map, _get_segment_index(tile)):
		var meal := hex.active_tile_card as MealCard
		if meal == null:
			continue
		var claims := meal._claim_recipe_cards(cards, taken)
		if meal == self:
			return claims
		for card: TileCard in claims:
			taken[card] = true
	return _claim_recipe_cards(cards, taken)


func _claim_recipe_cards(cards: Array[TileCard], taken: Dictionary) -> Array[TileCard]:
	var claims: Array[TileCard] = []
	for card_id: String in recipe_required_card_ids:
		var pick := _first_claimable(cards, taken, claims, func(card: TileCard) -> bool: return card.id == card_id)
		if pick != null:
			claims.append(pick)
	var counts := _recipe_slot_counts()
	for tag: StringName in counts:
		for _i in int(counts[tag]):
			var pick := _first_claimable(cards, taken, claims, func(card: TileCard) -> bool:
				return matches_kind_filter(card, tag))
			if pick != null:
				claims.append(pick)
	return claims


## First card matching filter that this Meal has not claimed yet, preferring one no other Meal took.
static func _first_claimable(cards: Array[TileCard], taken: Dictionary, claims: Array[TileCard], filter: Callable) -> TileCard:
	var shared: TileCard = null
	for card: TileCard in cards:
		if card in claims or not bool(filter.call(card)):
			continue
		if not taken.has(card):
			return card
		if shared == null:
			shared = card
	return shared
#endregion --- Recipe claims ---


#region --- Station reads for dish formulas ---
## Station cards with a kind tag, Meals and Passed Ingredients included. Used by "per Fruit on
## the station" style effects.
func _count_station_cards_by_kind(tile: Hex, kind: StringName) -> int:
	return _cards_by_kind(tile, kind, QueryScope.SAME_SEGMENT).size() + _filter_tile_cards_by_kind(_passed_in_cards(tile), kind).size()


## Flavour paid this Hour by station cards of a kind. Before they fire, their chips stand in.
## Passed Ingredients are left out: they count on this station but pay their Flavour at home.
func _station_flavour_for_kind(tile: Hex, kind: StringName, preview: bool) -> int:
	var total := 0
	for card: TileCard in _own_station_cards(tile):
		if matches_kind_filter(card, kind):
			total += _card_flavour(tile, card, preview)
	return total


## Flavour a station card paid this Hour. Before it fires, its chip stands in (preview only).
func _card_flavour(tile: Hex, card: TileCard, preview: bool) -> int:
	if card.hour_flavour_produced != 0 or not preview:
		return card.hour_flavour_produced
	var chip: Dictionary = card.get_board_chip(_hex_for(tile, card))
	if int(chip.get("mode", BoardChipMode.HIDDEN)) == BoardChipMode.AMOUNT and card.product == Product.FLAVOUR:
		return int(round(float(chip.get("amount", 0.0))))
	return 0


## Different Ingredient kinds on this Meal's station (Passed Ingredients and lent kinds included).
func _station_ingredient_kinds(tile: Hex) -> Dictionary:
	var kinds := {}
	for card: TileCard in _station_cards(tile):
		if card.type != TileCardType.INGREDIENT:
			continue
		for tag: StringName in card.get_kind_tags():
			if tag in RECIPE_INGREDIENT_TAGS:
				kinds[tag] = true
	return kinds


## Garnish stacks on every card of this Meal's station, Meals included.
func _station_garnish_stacks(tile: Hex) -> int:
	var total := 0
	for card: TileCard in _get_all_tile_cards_on_same_segment(tile):
		total += card.garnish_stacks
	return total


## Star levels above the first on every card of this Meal's station, Meals included.
func _station_star_levels(tile: Hex) -> int:
	var total := 0
	for card: TileCard in _get_all_tile_cards_on_same_segment(tile):
		total += maxi(card.star_level - 1, 0)
	return total


## Times a Kitchenware triggered a card on this Meal's station this Turn. Before any has, a preview
## counts what the Kitchenware there would do.
func _station_kitchenware_triggers(tile: Hex, preview: bool) -> int:
	var total := 0
	var planned := 0
	for card: TileCard in _own_station_cards(tile):
		total += card.hour_times_prepared
		if card.type == TileCardType.KITCHENWARE and card.hour_prepared_count == 0:
			planned += card.get_planned_preparations(_hex_for(tile, card))
	if preview and total == 0:
		return planned
	return total


## Courses of the Meals placed anywhere on the board, this one included (course -> true).
func _courses_on_board(tile: Hex) -> Dictionary:
	var courses := {}
	if tile == null or tile.map == null:
		if course != Course.NONE:
			courses[course] = true
		return courses
	for card: TileCard in _get_all_placed_tile_cards(tile, TileCardType.MEAL):
		var meal := card as MealCard
		if meal != null and meal.course != Course.NONE:
			courses[meal.course] = true
	return courses


## Extra triggers the Deep Fryers on this Meal's station gave this Hour. Fried Meals read it,
## which keeps them tied to Fry now that their recipes no longer name the Deep Fryer.
## Before the Deep Fryers have triggered, a preview counts what they would give.
func _deep_fryer_triggers(tile: Hex, preview: bool) -> int:
	var total := 0
	if tile == null or tile.map == null:
		return total
	for card: TileCard in _own_station_cards(tile):
		if card.id != DEEP_FRYER_ID:
			continue
		if preview and card.hour_prepared_count == 0:
			total += card.get_planned_preparations(_hex_for(tile, card))
		else:
			total += card.hour_prepared_count
	return total


## Meat or Seafood family. Player text names both, never "Protein".
func is_meat_or_seafood() -> bool:
	return family in [Family.MEAT, Family.SEAFOOD]


## Meals seated on the stations either side of this one. serving_only skips Failed Meals and Meals
## idle in a locked slot, so chips and payouts agree whatever order the stations fire in.
func _neighbour_station_meals(tile: Hex, serving_only: bool = false) -> Array[MealCard]:
	var meals: Array[MealCard] = []
	if tile == null or tile.map == null:
		return meals
	var segment_index := _get_segment_index(tile)
	for side_index: int in [segment_index - 1, segment_index + 1]:
		if side_index < 0 or side_index >= _get_segment_count(tile):
			continue
		for hex: Hex in tile.map.get_hexes_in_segment(side_index):
			var meal := hex.active_tile_card as MealCard
			if meal == null:
				continue
			if serving_only and not meal.is_serving(hex):
				continue
			meals.append(meal)
	return meals


## Cards on this Meal's station, plus cards on Bars next to it whose Pairing perk shares their
## Beverages. Meals that check "a Beverage on its station" read this.
func _cards_on_beverage_stations(tile: Hex) -> Array[TileCard]:
	var cards: Array[TileCard] = []
	if tile == null or tile.map == null:
		return cards
	for seg: int in StationManager.beverage_source_segments(_get_segment_index(tile)):
		for hex: Hex in tile.map.get_hexes_in_segment(seg):
			if hex.active_tile_card != null:
				cards.append(hex.active_tile_card)
	return cards


## Meals being served anywhere on the board, this one included.
func _serving_meals_on_board(tile: Hex) -> Array[MealCard]:
	var meals: Array[MealCard] = []
	for card: TileCard in _get_all_placed_tile_cards(tile, TileCardType.MEAL):
		var meal := card as MealCard
		if meal != null and meal.is_serving(_hex_for(tile, card)):
			meals.append(meal)
	return meals


func _meals_as_tile_cards(meals: Array[MealCard]) -> Array[TileCard]:
	var cards: Array[TileCard] = []
	for meal: MealCard in meals:
		cards.append(meal)
	return cards
#endregion --- Station reads for dish formulas ---
