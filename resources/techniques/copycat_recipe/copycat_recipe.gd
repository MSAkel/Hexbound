extends StaffCard

## Copies the Technique in the next seat (to its right) and works exactly like a second copy of it,
## no exceptions: every hook runs, Day-end effects included, and growing Techniques grow their own
## counter. Placed last, or before an empty seat, it copies nothing (no wrap-around).
## Each copied Technique gets its own shadow instance whose run_state lives in this card's
## run_state["copies"][id], so the counters are saved with this seat and come back if the same
## Technique sits next to it again.

## id -> shadow StaffCard. Rebuilt on demand; the saved part is run_state["copies"].
var _shadows: Dictionary = {}


func resolve_effect(manager: Node, slot: int, depth: int) -> StaffCard:
	var next: StaffCard = manager.resolve_effect_at(slot + 1, depth + 1)
	if next == null:
		return null
	return _shadow_for(next)


func _shadow_for(template: StaffCard) -> StaffCard:
	var shadow: StaffCard = _shadows.get(template.id)
	var copies: Dictionary = run_state.get_or_add("copies", {})
	var state: Dictionary = copies.get_or_add(template.id, {})
	if shadow == null or shadow.get_script() != template.get_script():
		shadow = template.duplicate(true)
		_shadows[template.id] = shadow
	# Same Dictionary object, so the shadow's growth lands in this seat's save.
	shadow.run_state = state
	return shadow
