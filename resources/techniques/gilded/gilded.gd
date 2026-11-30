extends StaffCard

## Each Garnish stack boosts its card by +100% instead of TileCard.GARNISH_SCALE_PER_STACK (+75%).
const SCALE_PER_STACK := 1.0


func garnish_scale_per_stack() -> float:
	return SCALE_PER_STACK
