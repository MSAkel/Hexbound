class_name RecipeTooltip
extends PanelContainer

## A Meal's recipe, shown centred above its card, or beside it on the merchant shelf. Family and course show on the card and in
## MealRulePanel, not here. The look lives in recipe_tooltip.tscn.

const GAP := 10.0

@export var icon_size := 28

@onready var _recipe_label: RichTextLabel = $Rows/Recipe


func show_above(meal: MealCard, element_rect: Rect2) -> void:
	await _show_at(meal, element_rect, false)


## Right of the card, top-aligned (left if there is no room), so it clears the buy row below.
func show_beside(meal: MealCard, element_rect: Rect2) -> void:
	await _show_at(meal, element_rect, true)


func _show_at(meal: MealCard, element_rect: Rect2, beside: bool) -> void:
	var recipe := meal.get_recipe_tooltip_bbcode(icon_size)
	if recipe.is_empty():
		hide()
		return
	_recipe_label.text = "[center]%s[/center]" % recipe
	# Stay invisible until the label has reflowed and the panel is placed.
	modulate.a = 0.0
	show()
	await get_tree().process_frame
	reset_size()
	var viewport_size := get_viewport_rect().size
	var target := Vector2(
		element_rect.get_center().x - size.x * 0.5,
		element_rect.position.y - size.y - GAP
	)
	if beside:
		target = Vector2(element_rect.end.x + GAP, element_rect.position.y)
		if target.x + size.x > viewport_size.x:
			target.x = element_rect.position.x - size.x - GAP
	position = target.clamp(Vector2.ZERO, (viewport_size - size).max(Vector2.ZERO))
	modulate.a = 1.0
