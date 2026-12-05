class_name MealRulePanel
extends VBoxContainer

## Bottom right of the screen while a Meal is hovered: its course rule (Plan B, Dec 2026). Family
## rules were dropped in Stations PR 1. The look lives in meal_rule_panel.tscn; this only fills the text.

@onready var _course_tooltip: Tooltip = $CourseTooltip

var _source: Object = null


func _ready() -> void:
	EventBus.meal_rules_hovered.connect(_on_meal_rules_hovered)
	hide()


func _on_meal_rules_hovered(meal: MealCard, _tile: Hex, source: Object) -> void:
	if meal == null:
		# A hover ending elsewhere does not close what another source is showing.
		if source != null and _source != null and source != _source:
			return
		_source = null
		hide()
		return
	_source = source
	_show_meal(meal)


func _show_meal(meal: MealCard) -> void:
	var course_text := _course_text(meal)
	if course_text.is_empty():
		hide()
		return
	_course_tooltip.configure_as_embedded(course_text)
	show()


static func _course_text(meal: MealCard) -> String:
	var title := MealRules.course_label(meal.course)
	if title.is_empty():
		return ""
	return title + String.chr(10) + CardKeywordGlossary.to_plain(MealRules.course_rule_text(meal.course))
