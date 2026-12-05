class_name StationType
extends Resource

## A station specialisation. A base station turns into this type when its regular spots hold the
## required cards (StationManager: forming, broken setups and switching). The default perk works as
## soon as it forms; the flat level perks grow with the station level. Levels 3 and 6 offer a choice.

## Tag counted by required_counts that matches any Ingredient (Fry Station). Listed in distinct_tags,
## it counts different kinds of Ingredient (Vegetable, Meat, Seasoning...) instead of different cards.
const TAG_ANY_INGREDIENT := &"ingredient"
const INGREDIENT_KIND_TAGS: Array[StringName] = [
	TileCard.TAG_VEGETABLE, TileCard.TAG_FRUIT, TileCard.TAG_MEAT, TileCard.TAG_SEAFOOD,
	TileCard.TAG_DAIRY, TileCard.TAG_SWEET, TileCard.TAG_SEASONING, TileCard.TAG_GRAIN,
]

@export var id: String = ""
@export var display_name: String = ""
@export var icon: Texture2D
## Badge, row tint and perk float colour.
@export var color: Color = Color.WHITE
## Tag -> card count the station needs. TAG_KITCHENWARE counts Kitchenware cards,
## TAG_ANY_INGREDIENT counts any Ingredient.
@export var required_counts: Dictionary = {}
## Tags in required_counts that must be filled by different cards (two different Meats).
@export var distinct_tags: Array[StringName] = []
## Specific cards the station needs, by id (Fry Station needs a Deep Fryer).
@export var required_card_ids: Array[String] = []
## "N cards from these kinds": pooled_count cards in all that carry any of pooled_tags (Bar: 4 from
## Fruit and Sweet). Tags also listed in required_counts still need their own count ("at least 1 of
## each"); the pool counts those cards too. 0 for no pool.
@export var pooled_tags: Array[StringName] = []
@export var pooled_count: int = 0
## Works from the moment the Station forms, on top of the level perk and the picks (Stations PR 1).
@export var default_perk: StationPerk
## Perk active at levels 1 to 6. Index 0 is level 1. Each one replaces the previous level's perk.
@export var level_perks: Array[StationPerk] = []
## Two options offered at level 3. The pick stays for the rest of the run, on top of the level perk.
@export var choice_options: Array[StationPerk] = []
## Two options offered at level 6. The pick stays on top of the level perk and the level 3 pick.
@export var capstone_options: Array[StationPerk] = []


## True when cards (the station's regular spots) satisfy every requirement.
func is_satisfied_by(cards: Array[TileCard]) -> bool:
	return missing_counts(cards).is_empty()


## Key missing_counts uses for the pooled requirement.
const POOL_KEY := &"pool"


## Tag (or card id) -> how many more cards the station needs. Empty when the requirements are met.
## The pooled requirement shows under POOL_KEY.
func missing_counts(cards: Array[TileCard]) -> Dictionary:
	var missing := {}
	var left: Array[TileCard] = cards.duplicate()
	for card_id: String in required_card_ids:
		var found := -1
		for i in left.size():
			if left[i].id == card_id:
				found = i
				break
		if found < 0:
			missing[StringName(card_id)] = 1
		else:
			left.remove_at(found)
	for tag: StringName in required_counts:
		var needed := int(required_counts[tag])
		var have := _count_for_tag(left, tag)
		if have < needed:
			missing[tag] = needed - have
	if pooled_count > 0:
		var pooled := _count_pooled(left)
		if pooled < pooled_count:
			missing[POOL_KEY] = pooled_count - pooled
	return missing


## Cards carrying any of pooled_tags.
func _count_pooled(cards: Array[TileCard]) -> int:
	var count := 0
	for card: TileCard in cards:
		for tag: StringName in pooled_tags:
			if TileCard.matches_kind_filter(card, tag, false):
				count += 1
				break
	return count


## Cards the pool needs beyond the kinds' own counts ("2 more Fruits or Sweets").
func _pool_extra_needed() -> int:
	var own := 0
	for tag: StringName in pooled_tags:
		own += int(required_counts.get(tag, 0))
	return maxi(pooled_count - own, 0)


## Kind labels that read the same in the plural ("2 Seafood").
const UNCOUNTABLE_LABELS: Array[String] = [GameTerms.SEAFOOD, GameTerms.DAIRY, GameTerms.KITCHENWARE]


## One thing the station needs, for display: a named card, or a count of one kind.
class Requirement:
	## "2 different Meats", or the card's name.
	var text: String
	## The card's icon or the kind icon. Null for "any Ingredient".
	var icon: Texture2D
	var needed: int
	## How many of needed the cards passed to get_requirements already cover.
	var have: int

	func _init(p_text: String, p_icon: Texture2D, p_needed: int, p_have: int) -> void:
		text = p_text
		icon = p_icon
		needed = p_needed
		have = p_have


## Named cards first, then kinds. covered_by is a station's regular-spot cards.
func get_requirements(covered_by: Array[TileCard] = []) -> Array[Requirement]:
	var missing := missing_counts(covered_by)
	var out: Array[Requirement] = []
	for card_id: String in required_card_ids:
		var template := GameManager.get_tile_card_by_id(card_id)
		var name_text := template.name if template != null else card_id.capitalize()
		var card_icon: Texture2D = template.icon if template != null else null
		out.append(Requirement.new(name_text, card_icon, 1, 1 - int(missing.get(StringName(card_id), 0))))
	for tag: StringName in required_counts:
		var count := int(required_counts[tag])
		var label := "Ingredient" if tag == TAG_ANY_INGREDIENT else GameTerms.get_ingredient_kind_label(tag)
		if label.is_empty():
			label = String(tag).capitalize()
		if count > 1 and not label in UNCOUNTABLE_LABELS:
			label += "s"
		if tag == TAG_ANY_INGREDIENT:
			label = "different kinds of Ingredient" if tag in distinct_tags else "any %s" % label
		elif tag in distinct_tags and count > 1:
			label = "different %s" % label
		var kind_icon: Texture2D = null
		if tag != TAG_ANY_INGREDIENT:
			kind_icon = FeastStatIcons.get_ingredient_kind_icon(tag)
		out.append(Requirement.new("%d %s" % [count, label], kind_icon, count, count - int(missing.get(tag, 0))))
	var extra := _pool_extra_needed()
	if pooled_count > 0 and extra > 0:
		var covered := 0
		for tag: StringName in pooled_tags:
			covered += mini(_count_for_tag(covered_by, tag), int(required_counts.get(tag, 0)))
		var have := clampi(_count_pooled(covered_by) - covered, 0, extra)
		var pool_icon: Texture2D = null
		if not pooled_tags.is_empty():
			pool_icon = FeastStatIcons.get_ingredient_kind_icon(pooled_tags[0])
		out.append(Requirement.new("%d more %s" % [extra, pool_label(extra)], pool_icon, extra, have))
	return out


## "Fruits or Sweets": the pool's kinds, plural when count is above 1.
func pool_label(count: int) -> String:
	var labels: PackedStringArray = []
	for tag: StringName in pooled_tags:
		var label := GameTerms.get_ingredient_kind_label(tag)
		if label.is_empty():
			label = String(tag).capitalize()
		if count > 1 and not label in UNCOUNTABLE_LABELS:
			label += "s"
		labels.append(label)
	return " or ".join(labels)


## Player-facing requirements, e.g. "2 different Vegetables · 1 Fruit · 1 Kitchenware".
func get_requirements_text(separator: String = " · ") -> String:
	var parts: PackedStringArray = []
	for requirement: Requirement in get_requirements():
		parts.append(requirement.text)
	return separator.join(parts)


## Every perk a station of this type can hold: default, level perks, level 3 and level 6 options.
func all_perks() -> Array[StationPerk]:
	var perks: Array[StationPerk] = []
	if default_perk != null:
		perks.append(default_perk)
	perks.append_array(level_perks)
	perks.append_array(choice_options)
	perks.append_array(capstone_options)
	return perks


## Perk for a level, or null below level 1.
func perk_for_level(level: int) -> StationPerk:
	if level <= 0 or level_perks.is_empty():
		return null
	return level_perks[mini(level, level_perks.size()) - 1]


## What a level's perk adds to the level before: its sentences that are new, with {tokens} intact.
## Empty when the perk text does not change.
func get_level_upgrade_text(level: int) -> String:
	var perk := perk_for_level(level)
	if perk == null:
		return ""
	var previous := perk_for_level(level - 1)
	var previous_sentences := _sentences(previous.description) if previous != null else PackedStringArray()
	var added: PackedStringArray = []
	for sentence: String in _sentences(perk.description):
		if not sentence in previous_sentences:
			added.append(sentence)
	return ". ".join(added) + "." if not added.is_empty() else ""


func _sentences(text: String) -> PackedStringArray:
	return text.trim_suffix(".").split(". ")


func _count_for_tag(cards: Array[TileCard], tag: StringName) -> int:
	if tag == TAG_ANY_INGREDIENT and tag in distinct_tags:
		return _count_ingredient_kinds(cards)
	var ids := {}
	var count := 0
	for card: TileCard in cards:
		if tag == TAG_ANY_INGREDIENT:
			if card.type != TileCard.TileCardType.INGREDIENT:
				continue
		elif not TileCard.matches_kind_filter(card, tag, false):
			continue
		if tag in distinct_tags:
			ids[card.id] = true
		else:
			count += 1
	if tag in distinct_tags:
		return ids.size()
	return count


## Different Ingredient kinds among cards. A card with two kind tags still counts as one kind.
func _count_ingredient_kinds(cards: Array[TileCard]) -> int:
	var kinds := {}
	for card: TileCard in cards:
		if card.type != TileCard.TileCardType.INGREDIENT:
			continue
		for kind: StringName in INGREDIENT_KIND_TAGS:
			if card.has_authored_ingredient_tag(kind) and not kinds.has(kind):
				kinds[kind] = true
				break
	return kinds.size()
