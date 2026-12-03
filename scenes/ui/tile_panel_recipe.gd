class_name TilePanelRecipe
extends HFlowContainer

## A board Meal's recipe in the tile panel: one chip per requirement, marked when the Meal's
## Station already covers it (the Station menu's chips). The look lives in tile_panel.tscn and
## tile_panel_recipe_chip.tscn.

@export var chip_scene: PackedScene

@onready var _optional: Label = $Optional


## Hides itself when the Meal has no recipe. tile is the Meal's spot.
func show_meal(meal: MealCard, tile: Hex) -> void:
	for child: Node in get_children():
		if child is StationMenuIngredient:
			remove_child(child)
			child.queue_free()
	var requirements := meal.get_recipe_requirements(tile)
	if requirements.is_empty():
		hide()
		return
	for requirement: StationType.Requirement in requirements:
		var chip := chip_scene.instantiate() as StationMenuIngredient
		add_child(chip)
		move_child(chip, _optional.get_index())
		chip.setup(requirement)
	var waived := meal.get_waived_ingredient_slots()
	_optional.visible = waived > 0
	_optional.text = "(any %d Ingredient optional)" % waived
	show()
