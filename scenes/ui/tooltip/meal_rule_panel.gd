class_name MealRulePanel
extends VBoxContainer

## Bottom right of the screen while a Meal is hovered: its family rule above its course rule
## (Plan B, Dec 2026). The family tooltip says where the rule works and, for a Meal on the board,
## whether it is Active. The look lives in meal_rule_panel.tscn; this only fills the text.

@onready var _family_tooltip: Tooltip = $FamilyTooltip
@onready var _course_tooltip: Tooltip = $CourseTooltip

var _source: Object = null


func _ready() -> void:
	EventBus.meal_rules_hovered.connect(_on_meal_rules_hovered)
	hide()


func _on_meal_rules_hovered(meal: MealCard, tile: Hex, source: Object) -> void:
	if meal == null:
		# A hover ending elsewhere does not close what another source is showing.
		if source != null and _source != null and source != _source:
			return
		_source = null
		hide()
		return
	_source = source
	_show_meal(meal, tile)


func _show_meal(meal: MealCard, tile: Hex) -> void:
	var family_text := _family_text(meal, tile)
	var course_text := _course_text(meal)
	_family_tooltip.visible = not family_text.is_empty()
	_course_tooltip.visible = not course_text.is_empty()
	if family_text.is_empty() and course_text.is_empty():
		hide()
		return
	if _family_tooltip.visible:
		_family_tooltip.configure_as_embedded(family_text)
	if _course_tooltip.visible:
		_course_tooltip.configure_as_embedded(course_text)
	show()


## "Seafood", where it works, the rule, then Active / Not on its home Station on the board.
static func _family_text(meal: MealCard, tile: Hex) -> String:
	var title := MealRules.family_label(meal.family)
	if title.is_empty():
		return ""
	var lines: PackedStringArray = [
		title,
		MealRules.family_home_text(meal.family),
		CardKeywordGlossary.to_plain(MealRules.family_rule_text(meal.family)),
	]
	if tile != null and tile.map != null:
		lines.append(MealRules.family_status_text(meal, tile))
	return String.chr(10).join(lines)


static func _course_text(meal: MealCard) -> String:
	var title := MealRules.course_label(meal.course)
	if title.is_empty():
		return ""
	return title + String.chr(10) + CardKeywordGlossary.to_plain(MealRules.course_rule_text(meal.course))
