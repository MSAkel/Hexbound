extends MealCard

## Needs Sausage and a Vegetable. +1 Mult, plus +3 Mult for each Garnish stack it has when served.

const MULT_PER_GARNISH_STACK := 3.0


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	# Garnish stays on the card for the whole Turn, so the stacks still read here while it pays.
	return {"additive_mult": _get_production_amount() + MULT_PER_GARNISH_STACK * float(garnish_stacks)}
