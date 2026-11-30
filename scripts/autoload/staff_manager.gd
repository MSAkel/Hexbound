extends Node

# Preload staff scripts so typed arrays resolve during autoload parse.
const _StaffCardScript := preload("res://scripts/resources/staff_card.gd")
const _StaffContextScript := preload("res://scripts/resources/staff_context.gd")
const _StaffCatalogScript := preload("res://scripts/helpers/staff_catalog.gd")

## Run-long staff column. Owns the seated staff and fans engine events out to their hooks.

## One slot per station on the shared board.
const SLOT_COUNT := 4

## Seated staff by slot. Null means empty. Slot index equals the linked station index.
var slots: Array[StaffCard] = []
## Per-slot scratch space for the current Hour.
var _hour_state: Array[Dictionary] = []
## Live board. HexTileMap registers itself, so headless boards work without the main scene.
var _board: HexTileMap = null


func _ready() -> void:
	slots.resize(SLOT_COUNT)
	_reset_hour_state()
	StaffCatalog.ensure_loaded()
	EventBus.gold_spent.connect(_on_gold_spent)


## Called by HexTileMap when it enters the tree.
func bind_board(board: HexTileMap) -> void:
	_board = board


## Called by HexTileMap when it leaves the tree. A newer board keeps its binding.
func unbind_board(board: HexTileMap) -> void:
	if _board == board:
		_board = null


func reset_for_new_run() -> void:
	for i in SLOT_COUNT:
		slots[i] = null
	_reset_hour_state()
	EventBus.staff_roster_changed.emit()


#region --- Roster ---

func get_staff(slot: int) -> StaffCard:
	if slot < 0 or slot >= SLOT_COUNT:
		return null
	return slots[slot]


func first_free_slot() -> int:
	for i in SLOT_COUNT:
		if slots[i] == null:
			return i
	return -1


func has_free_slot() -> bool:
	return first_free_slot() >= 0


func owned_ids() -> Array[String]:
	var ids: Array[String] = []
	for staff: StaffCard in slots:
		if staff != null:
			ids.append(staff.id)
	return ids


## Seats a copy of template in the first empty slot. Returns that slot, or -1 when full.
func add_staff(template: StaffCard) -> int:
	return add_staff_to_slot(template, first_free_slot())


## Seats a copy of template in slot, replacing whatever was there.
func add_staff_to_slot(template: StaffCard, slot: int) -> int:
	if template == null or slot < 0 or slot >= SLOT_COUNT:
		return -1
	# Each slot needs its own instance. Shop and catalog cards share one .tres reference.
	slots[slot] = template.duplicate(true)
	_hour_state[slot] = {}
	EventBus.staff_added.emit(slot)
	_notify_roster_changed()
	return slot


## Staff stay put while the Hour is firing, and for the whole Day under Shift Swap.
func can_rearrange() -> bool:
	return not GameManager.is_processing_turn and not EventManager.is_staff_locked()


## Moves a staff member into to_slot. An occupied target swaps the two.
func move_staff(from_slot: int, to_slot: int) -> bool:
	if not can_rearrange() or from_slot == to_slot:
		return false
	if get_staff(from_slot) == null or to_slot < 0 or to_slot >= SLOT_COUNT:
		return false
	var moved := slots[from_slot]
	slots[from_slot] = slots[to_slot]
	slots[to_slot] = moved
	var moved_state := _hour_state[from_slot]
	_hour_state[from_slot] = _hour_state[to_slot]
	_hour_state[to_slot] = moved_state
	EventBus.staff_moved.emit(from_slot, to_slot)
	_notify_roster_changed()
	return true


## Removes the staff member and pays its sell value. Returns the gold paid, or -1 when nothing sold.
func sell_staff(slot: int) -> int:
	var staff := get_staff(slot)
	if staff == null or not can_rearrange():
		return -1
	var value := staff.get_sell_value()
	slots[slot] = null
	_hour_state[slot] = {}
	EconomyManager.add(value)
	EventBus.staff_sold.emit(slot)
	_notify_roster_changed()
	return value


## Shift Swap. Every staff member moves steps seats down (negative: up), wrapping around.
func rotate_slots(steps: int) -> void:
	var moved_slots: Array[StaffCard] = []
	moved_slots.resize(SLOT_COUNT)
	var moved_state: Array[Dictionary] = []
	moved_state.resize(SLOT_COUNT)
	for i in SLOT_COUNT:
		var target := posmod(i + steps, SLOT_COUNT)
		moved_slots[target] = slots[i]
		moved_state[target] = _hour_state[i]
	for i in SLOT_COUNT:
		slots[i] = moved_slots[i]
		_hour_state[i] = moved_state[i]
	_notify_roster_changed()


func _notify_roster_changed() -> void:
	EventBus.staff_roster_changed.emit()
	RunSaveManager.request_autosave()

#endregion --- Roster ---


#region --- Effect resolution ---

## Staff whose effect applies at slot, following copy staff. depth guards copy chains.
## An off-shift staff member has no effect, and copy staff pointing at them copy nothing.
func resolve_effect_at(slot: int, depth: int = 0) -> StaffCard:
	var staff := get_staff(slot)
	if staff == null or depth > SLOT_COUNT:
		return null
	return staff.resolve_effect(self, slot, depth)


func _context_for(slot: int, map: HexTileMap = null) -> StaffContext:
	var effect := resolve_effect_at(slot)
	if effect == null:
		return null
	var ctx := StaffContext.new()
	ctx.slot = slot
	ctx.owner = slots[slot]
	ctx.effect = effect
	ctx.map = map if map != null else _tile_map()
	# Station-bound Techniques act on whichever Station cooks this Turn.
	ctx.station = ctx.map.get_cooking_segment() if ctx.map != null else slot
	ctx.hour_state = _hour_state[slot]
	return ctx


## Every slot with a live effect, top to bottom.
func _contexts(map: HexTileMap = null) -> Array[StaffContext]:
	var resolved_map := map if map != null else _tile_map()
	var contexts: Array[StaffContext] = []
	for slot in SLOT_COUNT:
		var ctx := _context_for(slot, resolved_map)
		if ctx != null:
			contexts.append(ctx)
	return contexts

#endregion --- Effect resolution ---


#region --- Engine hooks ---

## Turn phases (Global Techniques Rework, Nov 2026):
## 1. Before the cards (on_station_started): Garnish givers only.
## 2. During the cards (on_card_activated, on_meal_served, ...): retriggers right after the card they
##    repeat, per-card payouts and growth ticks. Station perks, chefs and Meals finish here too.
## 3. After the cards (on_station_finished), strictly left to right: every +Mult and xMult Technique
##    and every "this Turn" counter. xMult folds into the running Mult at once, so seat order matters.

## Fire order reached a new station. Phase 1, seat order. Returns true when one of them did something visible.
func station_started(map: HexTileMap, segment_index: int) -> bool:
	var acted := false
	for ctx: StaffContext in _contexts(map):
		if ctx.station != segment_index:
			continue
		ctx.hour_state.erase("_acted")
		ctx.effect.on_station_started(ctx)
		acted = bool(ctx.hour_state.get("_acted", false)) or acted
	return acted


## Fire order left a station, retriggers included. Phase 3 for one seat: the resolver calls the
## seats left to right and paces them one after another. Returns true when it did something visible.
func station_finished_at(map: HexTileMap, segment_index: int, slot: int) -> bool:
	var ctx := _context_for(slot, map)
	if ctx == null or ctx.station != segment_index:
		return false
	ctx.hour_state.erase("_acted")
	ctx.effect.on_station_finished(ctx)
	return bool(ctx.hour_state.get("_acted", false))


func after_card_activated(tile: Hex, card: TileCard) -> void:
	if tile == null or card == null:
		return
	for ctx: StaffContext in _contexts(tile.map):
		ctx.effect.on_card_activated(ctx, tile, card)


## Product of every seated Technique's output scale for card on tile (House Special).
func output_scale_for(tile: Hex, card: TileCard) -> float:
	if tile == null or card == null:
		return 1.0
	var scale := 1.0
	for ctx: StaffContext in _contexts(tile.map):
		scale *= ctx.effect.output_scale_for(ctx, tile, card)
	return scale


## Garnish scale per stack: the highest a seated Technique sets (Gilded), else default.
func garnish_scale_per_stack(default: float) -> float:
	var step := default
	for slot in SLOT_COUNT:
		var effect := resolve_effect_at(slot)
		if effect != null:
			step = maxf(step, effect.garnish_scale_per_stack())
	return step


## Extra targets for Kitchenware retrigger effects, summed over seated Techniques (Double Time).
func extra_retrigger_targets() -> int:
	var extra := 0
	for slot in SLOT_COUNT:
		var effect := resolve_effect_at(slot)
		if effect != null:
			extra += effect.extra_retrigger_targets()
	return extra


## Seat of the leftmost Technique, or -1 when none is seated.
func leftmost_seat() -> int:
	for slot in SLOT_COUNT:
		if slots[slot] != null:
			return slot
	return -1


## Factor on the leftmost Technique's +Mult: every seated Head of Line doubles it.
func leftmost_mult_factor() -> float:
	var factor := 1.0
	for slot in SLOT_COUNT:
		var effect := resolve_effect_at(slot)
		if effect != null:
			factor *= effect.leftmost_mult_factor()
	return factor


## Garnish stack cap for this seated card, including staff bonuses.
func max_garnish_stacks_for(card: TileCard) -> int:
	var cap := TileCard.MAX_GARNISH_STACKS
	var map := _tile_map()
	if map == null or card == null:
		return cap
	var tile := map.get_hex_for_tile_card(card)
	if tile == null:
		return cap
	for ctx: StaffContext in _contexts(map):
		cap += ctx.effect.bonus_max_garnish_stacks(ctx, tile, card)
	return cap


func after_card_garnished(card: TileCard) -> void:
	var map := _tile_map()
	if map == null or card == null:
		return
	var tile := map.get_hex_for_tile_card(card)
	if tile == null:
		return
	for ctx: StaffContext in _contexts(map):
		ctx.effect.on_card_garnished(ctx, tile, card)


func extra_garnish_applications(source_tile: Hex, source_card: TileCard, target: TileCard) -> int:
	if source_tile == null:
		return 0
	var extra := 0
	for ctx: StaffContext in _contexts(source_tile.map):
		extra += ctx.effect.extra_garnish_applications(ctx, source_tile, source_card, target)
	return extra


## Extra Hours a Garnish on this card keeps boosting before it is used up (Preserving).
func extra_garnish_hours(card: TileCard) -> int:
	var map := _tile_map()
	if map == null or card == null:
		return 0
	var tile := map.get_hex_for_tile_card(card)
	if tile == null:
		return 0
	var kept := 0
	for ctx: StaffContext in _contexts(map):
		kept = maxi(kept, ctx.effect.extra_garnish_hours(ctx, tile, card))
	return kept


## Called while the card is still seated, so station checks still see it.
func before_card_destroyed(tile: Hex, card: TileCard) -> void:
	if tile == null or card == null:
		return
	for ctx: StaffContext in _contexts(tile.map):
		ctx.effect.on_card_destroyed(ctx, tile, card)


func after_meal_served(tile: Hex, meal: TileCard) -> void:
	if tile == null or meal == null:
		return
	for ctx: StaffContext in _contexts(tile.map):
		ctx.effect.on_meal_served(ctx, tile, meal)


func after_meal_failed(tile: Hex, meal: TileCard) -> void:
	if tile == null or meal == null:
		return
	for ctx: StaffContext in _contexts(tile.map):
		ctx.effect.on_meal_failed(ctx, tile, meal)


func after_card_played(tile: Hex, merged: bool, completed_meals: Array[Hex]) -> void:
	if tile == null or tile.map == null:
		return
	for ctx: StaffContext in _contexts(tile.map):
		ctx.effect.on_card_played(ctx, tile, merged, completed_meals)


## The Merchant removal service destroyed a deck card (no board spot, so tile is null).
func after_deck_card_destroyed(card: TileCard) -> void:
	if card == null:
		return
	for ctx: StaffContext in _contexts():
		ctx.effect.on_card_destroyed(ctx, null, card)


func after_condiment_used(condiment: Condiment) -> void:
	if condiment == null:
		return
	for ctx: StaffContext in _contexts():
		ctx.effect.on_condiment_used(ctx, condiment)


func _on_gold_spent(amount: int) -> void:
	for ctx: StaffContext in _contexts():
		ctx.effect.on_gold_spent(ctx, amount)


func dish_ingredient_discount() -> int:
	var discount := 0
	for slot in SLOT_COUNT:
		var effect := resolve_effect_at(slot)
		if effect != null:
			discount += effect.dish_ingredient_discount(null)
	return discount


## A Dish just plated with fewer ingredients than its recipe. Lights the staff responsible.
func notify_dish_discount_used(dish_tile: Hex) -> void:
	for ctx: StaffContext in _contexts(dish_tile.map if dish_tile != null else null):
		if ctx.effect.dish_ingredient_discount(ctx) > 0:
			ctx.pulse(dish_tile)


func on_day_started() -> void:
	for ctx: StaffContext in _contexts():
		ctx.effect.on_day_started(ctx)


func on_day_ended() -> void:
	for ctx: StaffContext in _contexts():
		ctx.effect.on_day_ended(ctx)


## The Turn's cards and Techniques are done; Garnish has not been spent yet. Seat order.
func turn_ended(map: HexTileMap) -> void:
	for ctx: StaffContext in _contexts(map):
		ctx.effect.on_turn_ended(ctx)


## Hour finished firing. Drops per-Hour scratch state.
func end_hour() -> void:
	_reset_hour_state()

#endregion --- Engine hooks ---


func _reset_hour_state() -> void:
	_hour_state.resize(SLOT_COUNT)
	for i in SLOT_COUNT:
		_hour_state[i] = {}


func capture_run_state() -> Dictionary:
	var saved_slots: Array = []
	for staff: StaffCard in slots:
		if staff == null:
			saved_slots.append({})
		else:
			saved_slots.append({"id": staff.id, "state": staff.run_state.duplicate(true)})
	return {"slots": saved_slots}


func apply_run_state(state: Dictionary) -> void:
	for i in SLOT_COUNT:
		slots[i] = null
	var saved_slots: Array = state.get("slots", [])
	for i in mini(SLOT_COUNT, saved_slots.size()):
		if not saved_slots[i] is Dictionary:
			continue
		var saved: Dictionary = saved_slots[i]
		var template := StaffCatalog.get_by_id(str(saved.get("id", "")))
		if template != null:
			slots[i] = template.duplicate(true)
			slots[i].run_state = (saved.get("state", {}) as Dictionary).duplicate(true)
	_reset_hour_state()
	EventBus.staff_roster_changed.emit()


func _tile_map() -> HexTileMap:
	return _board if is_instance_valid(_board) else null
