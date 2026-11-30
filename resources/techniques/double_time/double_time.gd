extends StaffCard

## Chef's Knife, Skillet and Deep Fryer each target one more following Ingredient. The extra trigger is
## a full trigger: it applies every effect a trigger causes and can chain.


func extra_retrigger_targets() -> int:
	return 1
