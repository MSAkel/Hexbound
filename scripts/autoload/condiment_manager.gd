extends Node

# Preload condiment scripts so typed arrays resolve during autoload parse.
const _CondimentScript := preload("res://scripts/resources/condiment.gd")
const _CondimentCatalogScript := preload("res://scripts/helpers/condiment_catalog.gd")

## Run-long condiment belt, targeting, and fuses applied to placed cards.
## Also owns Bin It (Stations PR 1): a separate item, not a condiment. Bin Its have no carry limit,
## sit below the belt in the virtual slot BIN_IT_SLOT and destroy a board card. The Merchant always
## sells them. They never count as a condiment use (Techniques, ledger, Collection).

const BELT_SIZE := 3
## Condiments on the merchant shelf. Cut from 3 when packs got their own row (untuned).
const SHOP_STOCK := 2
const PACK_GRANT_COUNT := 3
const TWO_TURN_FUSE := 2
const HEX_MAP_GROUP := "hex_map_group"
## Slot index Bin It uses in targeting and the belt UI (one past the belt).
const BIN_IT_SLOT := BELT_SIZE
const BIN_IT_PATH := "res://resources/bin_it/bin_it.tres"
## Bin Its each run starts with. Untuned.
const BIN_IT_START_COUNT := 2
## Merchant price: base, +1 for each one bought in the same visit. Untuned.
const BIN_IT_BASE_PRICE := 2
const BIN_IT_PRICE_STEP := 1

## Belt slots. Null means empty.
var belt: Array[Condiment] = []
## Slot being aimed at the map. -1 when idle.
var targeting_slot: int = -1
var _pack_use_count := 0
var _consuming := false
## First hex chosen for a two-tile condiment such as Swap Spots.
var _pending_target_hex: Hex = null
## Bin Its held. No limit.
var bin_it_count := 0
var bin_it: Condiment = null


func _ready() -> void:
	belt.resize(BELT_SIZE)
	bin_it = load(BIN_IT_PATH) as Condiment
	CondimentCatalog.ensure_loaded()
	EventBus.turn_started.connect(_on_turn_started)


func reset_for_new_run() -> void:
	cancel_targeting()
	for i in BELT_SIZE:
		belt[i] = null
	_pack_use_count = 0
	_consuming = false
	_pending_target_hex = null
	bin_it_count = BIN_IT_START_COUNT
	EventBus.condiment_belt_changed.emit()
	EventBus.condiment_fuses_changed.emit()


func empty_slot_count() -> int:
	var count := 0
	for condiment in belt:
		if condiment == null:
			count += 1
	return count


func can_add() -> bool:
	return empty_slot_count() > 0


## What a slot holds: a belt condiment, or Bin It at BIN_IT_SLOT while any are held. Null when empty.
func get_slot(index: int) -> Condiment:
	if index == BIN_IT_SLOT:
		return bin_it if bin_it_count > 0 else null
	if index < 0 or index >= BELT_SIZE:
		return null
	return belt[index]


func is_bin_it(condiment: Condiment) -> bool:
	return condiment != null and condiment == bin_it


func add_bin_it(count: int = 1) -> void:
	bin_it_count += maxi(count, 0)
	EventBus.condiment_belt_changed.emit()


## Merchant price after bought_this_visit Bin Its were already bought in this visit.
static func bin_it_price(bought_this_visit: int) -> int:
	return BIN_IT_BASE_PRICE + BIN_IT_PRICE_STEP * maxi(bought_this_visit, 0)


## Uses up whatever the slot holds: one Bin It, or the belt condiment.
func _take_slot(index: int) -> void:
	if index == BIN_IT_SLOT:
		bin_it_count = maxi(bin_it_count - 1, 0)
	elif index >= 0 and index < BELT_SIZE:
		belt[index] = null


func add_condiment(condiment: Condiment) -> bool:
	if condiment == null:
		return false
	for i in BELT_SIZE:
		if belt[i] == null:
			belt[i] = condiment
			EventBus.condiment_belt_changed.emit()
			return true
	return false


func remove_slot(index: int) -> void:
	if index < 0 or index >= BELT_SIZE:
		return
	if targeting_slot == index:
		cancel_targeting()
	belt[index] = null
	EventBus.condiment_belt_changed.emit()
	RunSaveManager.request_autosave()


## Sells the condiment in this belt slot. Returns the gold paid, or -1 when nothing was sold.
func sell_slot(index: int) -> int:
	if index < 0 or index >= BELT_SIZE or not can_sell_now():
		return -1
	var condiment := belt[index]
	if condiment == null:
		return -1
	var value := condiment.get_sell_value()
	remove_slot(index)
	EconomyManager.add(value)
	return value


## Selling follows the drink rules, except events that block drinking do not block selling.
func can_sell_now() -> bool:
	if _consuming or GameManager.is_processing_turn:
		return false
	var hand := get_tree().get_first_node_in_group("run_hand") as Hand
	return hand == null or not hand.has_pending_auto_end()


func get_targeting_condiment() -> Condiment:
	return get_slot(targeting_slot)


func can_drink_now() -> bool:
	if _consuming:
		return false
	if GameManager.is_processing_turn:
		return false
	var hand := get_tree().get_first_node_in_group("run_hand") as Hand
	if hand != null and hand.has_pending_auto_end():
		return false
	return true


func can_use(condiment: Condiment) -> bool:
	return condiment != null and can_drink_now()


func request_use_slot(index: int) -> void:
	var condiment := get_slot(index)
	if condiment == null:
		return
	if not can_use(condiment):
		EventBus.condiment_use_failed.emit(condiment)
		return
	if condiment.needs_tile_target():
		begin_targeting(index)
		return
	await _consume_instant(index)


## Headless playtests apply belt drinks immediately with no animation await.
func headless_use_slot(index: int, hex: Hex = null, hex_b: Hex = null) -> bool:
	var condiment := get_slot(index)
	if condiment == null or not can_use(condiment):
		return false
	if condiment.needs_two_tile_target():
		if hex == null or hex_b == null:
			return false
		if hex.active_tile_card == null or hex_b.active_tile_card == null:
			return false
		if not _is_valid_tile_target(hex, condiment) or not _is_valid_tile_target(hex_b, condiment):
			return false
		_take_slot(index)
		cancel_targeting()
		_apply_board_effect(condiment, hex, hex_b)
	elif condiment.needs_tile_target():
		if hex == null or hex.active_tile_card == null or not _is_valid_tile_target(hex, condiment):
			return false
		_take_slot(index)
		cancel_targeting()
		_apply_board_effect(condiment, hex)
	else:
		_take_slot(index)
		_apply_instant(condiment)
	if not is_bin_it(condiment):
		StaffManager.after_condiment_used(condiment)
	EventBus.condiment_belt_changed.emit()
	EventBus.condiment_fuses_changed.emit()
	return true


func apply_to_hex(hex: Hex) -> void:
	var condiment := get_targeting_condiment()
	var slot := targeting_slot
	if condiment == null or hex == null:
		return
	if condiment.needs_two_tile_target():
		if hex.active_tile_card == null or not _is_valid_tile_target(hex):
			return
		if _pending_target_hex == null:
			_pending_target_hex = hex
			_stamp_map_target_highlights()
			return
		if hex == _pending_target_hex:
			return
		await _consume_two_tile(slot, condiment, _pending_target_hex, hex)
		return
	if hex.active_tile_card == null or not _is_valid_tile_target(hex):
		return
	await _consume_targeted(slot, condiment, hex)


## Start map aiming after the player lifts a tile condiment off the belt.
func begin_targeting(index: int) -> void:
	_begin_targeting(index)


## True when a dragged tile condiment is released over a valid occupied hex.
func try_apply_to_hex_under_mouse() -> bool:
	return _try_apply_to_hex(_hex_under_mouse(), true)


## Applies a tile condiment to the controller-focused hex instead of the mouse cursor.
func try_apply_to_gamepad_focus_hex() -> bool:
	var tile_map := _tile_map()
	if tile_map == null:
		return false
	var coords := tile_map.get_gamepad_focus_cell()
	var hex: Hex = tile_map.map_data.get(coords) if tile_map.is_in_map(coords) else null
	return _try_apply_to_hex(hex, false, tile_map, coords)


func _try_apply_to_hex(
	hex: Hex,
	silent_on_miss: bool,
	tile_map: HexTileMap = null,
	coords: Vector2i = Vector2i(-1, -1)
) -> bool:
	if targeting_slot < 0 or _consuming:
		return false
	var condiment := get_targeting_condiment()
	if condiment != null and condiment.needs_two_tile_target():
		if hex == null or hex.active_tile_card == null or not _is_valid_tile_target(hex):
			if silent_on_miss:
				return false
			if tile_map != null:
				_show_tile_drop_failure_at_coords(tile_map, coords)
			return false
		if _pending_target_hex != null and hex == _pending_target_hex:
			if silent_on_miss:
				return false
			if tile_map != null:
				_show_tile_drop_failure_at_coords(tile_map, coords)
			return false
		apply_to_hex(hex)
		return true
	if hex != null and _is_valid_tile_target(hex):
		apply_to_hex(hex)
		return true
	if silent_on_miss:
		return false
	if tile_map != null:
		_show_tile_drop_failure_at_coords(tile_map, coords)
	return false


## Short map feedback when a tile condiment is dropped on an invalid hex.
func show_tile_drop_failure_feedback() -> void:
	var tile_map := _tile_map()
	if tile_map == null:
		return
	var coords := tile_map.base_layer.local_to_map(
		tile_map.to_local(tile_map.get_global_mouse_position())
	)
	_show_tile_drop_failure_at_coords(tile_map, coords)


func _show_tile_drop_failure_at_coords(tile_map: HexTileMap, coords: Vector2i) -> void:
	var message := _tile_drop_failure_message_at_coords(tile_map, coords)
	if message.is_empty():
		return
	var world_pos := tile_map.floating_text_position_for_hex(coords) \
		if tile_map.is_in_map(coords) \
		else tile_map.get_global_mouse_position()
	tile_map.create_floating_text(world_pos, message, Color(1.0, 0.45, 0.45, 1.0))


func _tile_drop_failure_message_at_coords(tile_map: HexTileMap, coords: Vector2i) -> String:
	if not tile_map.is_in_map(coords):
		return ""
	if not tile_map.is_tile_interactable(coords):
		return "Can't use on this tile"
	var hex: Hex = tile_map.map_data.get(coords)
	if hex == null or hex.active_tile_card == null:
		return "Needs an occupied spot"
	if _pending_target_hex != null and hex == _pending_target_hex:
		return "Pick a different spot"
	return "Can't use here"


func cancel_targeting() -> void:
	if targeting_slot < 0 and _pending_target_hex == null:
		return
	targeting_slot = -1
	_pending_target_hex = null
	_clear_map_target_highlights()
	EventBus.condiment_targeting_changed.emit(-1)
	EventBus.tooltip_hover_refresh_requested.emit()


func is_targeting() -> bool:
	return targeting_slot >= 0 or _pending_target_hex != null


## True while aiming or playing a drink animation. Belt and fuses are not settled yet.
func is_mid_use() -> bool:
	return _consuming or targeting_slot >= 0


## True when a Ward fuse would stop the next Destroy on card. Does not use it up.
func is_warded(card: TileCard) -> bool:
	if card == null:
		return false
	for fuse in card.condiment_fuses:
		if int(fuse.get("effect_type", -1)) == Condiment.EffectType.WARD 				and int(fuse.get("remaining_activations", 0)) > 0:
			return true
	return false


func try_prevent_destroy(card: TileCard) -> bool:
	if card == null:
		return false
	var fuse := _take_activation_fuse(card, Condiment.EffectType.WARD)
	if fuse.is_empty():
		return false
	EventBus.condiment_fuses_changed.emit()
	return true


func after_card_activated(tile: Hex, card: TileCard) -> void:
	if tile == null or card == null:
		return
	if _card_has_fuse(card, Condiment.EffectType.MINT_SIP):
		tile.map.add_turn_gold_for_tile(tile, 1)
		var pos := tile.map.floating_text_position_for_hex(tile.coordinates)
		tile.map.create_floating_text(pos, "+1", Color(1.0, 0.85, 0.2, 1.0))
	if _take_activation_fuse(card, Condiment.EffectType.GARNISH):
		pass
	_apply_next_trigger_energy_fuse(tile, card)
	_apply_next_trigger_mult_fuse(tile, card)
	if _take_activation_fuse(card, Condiment.EffectType.ECHO):
		card.queue_tile_card_triggers(tile, [card])
	EventBus.condiment_fuses_changed.emit()


func on_turn_resolved() -> void:
	_tick_two_turn_fuses()
	EventBus.condiment_fuses_changed.emit()


func get_inspect_lines(card: TileCard, coords: Vector2i) -> Array[String]:
	var lines: Array[String] = []
	if card != null:
		for fuse in card.condiment_fuses:
			var condiment := CondimentCatalog.get_by_id(str(fuse.get("condiment_id", "")))
			if condiment == null:
				continue
			lines.append(_fuse_inspect_text(condiment, fuse))
	return lines


func get_badge_fuses(card: TileCard, coords: Vector2i) -> Array[Dictionary]:
	var badges: Array[Dictionary] = []
	if card != null:
		for fuse in card.condiment_fuses:
			badges.append(fuse)
	return badges


func capture_run_state() -> Dictionary:
	var slot_ids: Array = []
	for condiment in belt:
		slot_ids.append(condiment.id if condiment != null else "")
	return {
		"belt": slot_ids,
		"pack_use_count": _pack_use_count,
		"bin_it": bin_it_count,
	}


func apply_run_state(state: Dictionary) -> void:
	cancel_targeting()
	for i in BELT_SIZE:
		belt[i] = null
	var slot_ids: Array = state.get("belt", [])
	for i in mini(BELT_SIZE, slot_ids.size()):
		var condiment_id := str(slot_ids[i])
		if condiment_id.is_empty():
			continue
		belt[i] = CondimentCatalog.get_by_id(condiment_id)
	_pack_use_count = int(state.get("pack_use_count", 0))
	bin_it_count = int(state.get("bin_it", BIN_IT_START_COUNT))
	EventBus.condiment_belt_changed.emit()
	EventBus.condiment_fuses_changed.emit()


func _begin_targeting(index: int) -> void:
	targeting_slot = index
	_stamp_map_target_highlights()
	EventBus.condiment_targeting_changed.emit(index)


func _consume_instant(index: int) -> void:
	var condiment := get_slot(index)
	if condiment == null:
		return
	_consuming = true
	EventBus.condiment_consume_started.emit(index, condiment)
	AudioManager.play_sfx(UISounds.CONSUME_CONDIMENT)
	await _await_consume_animation()
	if get_slot(index) != condiment:
		_consuming = false
		_restore_board_hover_after_drink()
		return
	_take_slot(index)
	_apply_instant(condiment)
	StaffManager.after_condiment_used(condiment)
	EventBus.condiment_belt_changed.emit()
	_consuming = false
	RunSaveManager.request_autosave()
	_restore_board_hover_after_drink()


func _consume_targeted(index: int, condiment: Condiment, hex: Hex) -> void:
	_consuming = true
	cancel_targeting()
	EventBus.condiment_consume_started.emit(index, condiment)
	AudioManager.play_sfx(UISounds.CONSUME_CONDIMENT)
	await _await_consume_animation()
	if get_slot(index) != condiment:
		_consuming = false
		_restore_board_hover_after_drink()
		return
	_take_slot(index)
	_apply_board_effect(condiment, hex)
	if not is_bin_it(condiment):
		StaffManager.after_condiment_used(condiment)
	if hex.card_icon_ui != null and condiment.effect_type in _fuse_effect_types():
		hex.card_icon_ui.play_condiment_splash(condiment.liquid_color)
	EventBus.condiment_belt_changed.emit()
	EventBus.condiment_fuses_changed.emit()
	_consuming = false
	RunSaveManager.request_autosave()
	_restore_board_hover_after_drink()


func _consume_two_tile(index: int, condiment: Condiment, hex_a: Hex, hex_b: Hex) -> void:
	_consuming = true
	cancel_targeting()
	EventBus.condiment_consume_started.emit(index, condiment)
	AudioManager.play_sfx(UISounds.CONSUME_CONDIMENT)
	await _await_consume_animation()
	if get_slot(index) != condiment:
		_consuming = false
		_restore_board_hover_after_drink()
		return
	_take_slot(index)
	_apply_board_effect(condiment, hex_a, hex_b)
	StaffManager.after_condiment_used(condiment)
	EventBus.condiment_belt_changed.emit()
	EventBus.condiment_fuses_changed.emit()
	_consuming = false
	RunSaveManager.request_autosave()
	_restore_board_hover_after_drink()


func _apply_instant(condiment: Condiment) -> void:
	_record_condiment_used()
	match condiment.effect_type:
		Condiment.EffectType.GOLD_DROP:
			EconomyManager.add(int(condiment.effect_value))
			AudioManager.play_sfx(UISounds.GOLD_GAINED)
		Condiment.EffectType.CONDIMENT_PACK:
			_grant_pack()
		Condiment.EffectType.GOLD_PER_UNIQUE_MEAL:
			var gold: int = condiment.get_unique_meal_gold()
			if gold > 0:
				EconomyManager.add(gold)
				AudioManager.play_sfx(UISounds.GOLD_GAINED)
		_:
			pass


func _apply_to_card(condiment: Condiment, hex: Hex) -> void:
	var card := hex.active_tile_card
	if card == null:
		return
	match condiment.effect_type:
		Condiment.EffectType.GARNISH:
			# 2 stacks (effect_value), up to the card's Garnish cap.
			for _stack in maxi(1, int(condiment.effect_value)):
				card.add_garnish()
			_add_fuse(card, condiment, 0, 1)
		Condiment.EffectType.ECHO, Condiment.EffectType.WARD, Condiment.EffectType.NEXT_TRIGGER_ENERGY, Condiment.EffectType.NEXT_TRIGGER_MULT:
			_add_fuse(card, condiment, 0, 1)
		Condiment.EffectType.MINT_SIP:
			_add_fuse(card, condiment, TWO_TURN_FUSE, 0)
		_:
			pass
	hex.refresh_tile_card_visual_state()


func _apply_board_effect(condiment: Condiment, hex: Hex, hex_b: Hex = null) -> void:
	if is_bin_it(condiment):
		CondimentBoardEffects.bin_it(hex)
		var tile_map := _tile_map()
		if tile_map != null:
			tile_map.refresh_board_output_chips()
		return
	_record_condiment_used()
	match condiment.effect_type:
		Condiment.EffectType.STAR_UP:
			CondimentBoardEffects.star_up_placed_at(hex, maxi(1, int(condiment.effect_value)))
		Condiment.EffectType.DUPLICATE_ORDER:
			CondimentBoardEffects.duplicate_order(hex)
		Condiment.EffectType.SWAP_SPOTS:
			if hex_b != null:
				CondimentBoardEffects.swap_spots(hex, hex_b)
		_:
			_apply_to_card(condiment, hex)


func _record_condiment_used() -> void:
	RunLedger.record_condiment_used()
	var tile_map := _tile_map()
	if tile_map != null:
		tile_map.refresh_board_output_chips()


func _fuse_effect_types() -> Array:
	return [
		Condiment.EffectType.GARNISH,
		Condiment.EffectType.ECHO,
		Condiment.EffectType.WARD,
		Condiment.EffectType.NEXT_TRIGGER_ENERGY,
		Condiment.EffectType.NEXT_TRIGGER_MULT,
		Condiment.EffectType.MINT_SIP,
	]


func _grant_pack() -> void:
	_pack_use_count += 1
	var rng := RunRng.create_rng("condiment_pack:r%d:n%d" % [GameManager.current_round, _pack_use_count])
	var drawn := CondimentCatalog.draw_unique(PACK_GRANT_COUNT, rng, CondimentCatalog.PACK_ID)
	for condiment in drawn:
		if not add_condiment(condiment):
			break


func _apply_next_trigger_energy_fuse(tile: Hex, card: TileCard) -> void:
	var fuse := _take_activation_fuse(card, Condiment.EffectType.NEXT_TRIGGER_ENERGY)
	if fuse.is_empty():
		return
	var condiment := CondimentCatalog.get_by_id(str(fuse.get("condiment_id", "")))
	var amount := int(condiment.effect_value) if condiment != null else 0
	if amount <= 0:
		return
	_grant_next_trigger_energy(tile, amount)


func _apply_next_trigger_mult_fuse(tile: Hex, card: TileCard) -> void:
	var fuse := _take_activation_fuse(card, Condiment.EffectType.NEXT_TRIGGER_MULT)
	if fuse.is_empty():
		return
	var condiment := CondimentCatalog.get_by_id(str(fuse.get("condiment_id", "")))
	var amount := float(condiment.effect_value) if condiment != null else 0.0
	if amount <= 0.0:
		return
	_grant_next_trigger_mult(tile, amount)


func _grant_next_trigger_energy(tile: Hex, amount: int) -> void:
	if tile == null or tile.map == null:
		return
	tile.map.add_turn_flavour_for_tile(tile, amount)
	var pos := tile.map.floating_text_position_for_hex(tile.coordinates)
	tile.map.create_floating_text(pos, "+%d" % amount, Color.AQUA, TileCard.ICON_FLAVOUR)


func _grant_next_trigger_mult(tile: Hex, amount: float) -> void:
	if tile == null or tile.map == null:
		return
	tile.map.add_turn_additive_mult_for_tile(tile, amount)
	var pos := tile.map.floating_text_position_for_hex(tile.coordinates)
	tile.map.create_floating_text(
		pos,
		CountingNumber.format_additive_mult(amount),
		Color.PLUM,
		TileCard.ICON_MULT
	)


func _add_fuse(card: TileCard, condiment: Condiment, remaining_turns: int, remaining_activations: int) -> void:
	card.condiment_fuses.append({
		"condiment_id": condiment.id,
		"effect_type": condiment.effect_type,
		"remaining_turns": remaining_turns,
		"remaining_activations": remaining_activations,
	})


func _card_has_fuse(card: TileCard, effect_type: Condiment.EffectType) -> bool:
	for fuse in card.condiment_fuses:
		if int(fuse.get("effect_type", -1)) == effect_type:
			return true
	return false


func _take_activation_fuse(card: TileCard, effect_type: Condiment.EffectType) -> Dictionary:
	for i in card.condiment_fuses.size():
		var fuse: Dictionary = card.condiment_fuses[i]
		if int(fuse.get("effect_type", -1)) != effect_type:
			continue
		if int(fuse.get("remaining_activations", 0)) <= 0:
			continue
		card.condiment_fuses.remove_at(i)
		return fuse
	return {}


func _tick_two_turn_fuses() -> void:
	var tile_map := _tile_map()
	if tile_map == null:
		return
	for hex in tile_map.get_all_hexes_with_runes():
		var card := hex.active_tile_card
		if card == null:
			continue
		var kept: Array[Dictionary] = []
		for fuse in card.condiment_fuses:
			var turns := int(fuse.get("remaining_turns", 0))
			if turns <= 0:
				kept.append(fuse)
				continue
			turns -= 1
			if turns <= 0:
				continue
			fuse["remaining_turns"] = turns
			kept.append(fuse)
		card.condiment_fuses = kept
		hex.refresh_own_visuals()
	if tile_map != null:
		tile_map.refresh_board_output_chips()


## condiment defaults to the one being aimed.
func _is_valid_tile_target(hex: Hex, _condiment: Condiment = null) -> bool:
	if hex == null or hex.active_tile_card == null:
		return false
	var tile_map := hex.map
	if tile_map == null:
		return false
	# A Meal idling in a locked second slot can still be removed, moved, or changed.
	if StationManager.is_meal_slot_locked(hex.coordinates) and not EventManager.is_hex_sealed(hex.coordinates):
		return true
	return tile_map.is_tile_interactable(hex.coordinates)


func _stamp_map_target_highlights() -> void:
	var tile_map := _tile_map()
	if tile_map == null:
		return
	var coords: Array[Vector2i] = []
	for hex in tile_map.get_all_hexes_with_runes():
		if _is_valid_tile_target(hex):
			coords.append(hex.coordinates)
	tile_map.set_condiment_target_highlights(coords)


func _clear_map_target_highlights() -> void:
	var tile_map := _tile_map()
	if tile_map != null:
		tile_map.clear_condiment_target_highlights()


func _fuse_inspect_text(condiment: Condiment, fuse: Dictionary) -> String:
	var turns := int(fuse.get("remaining_turns", 0))
	if turns > 0:
		var hour_word := "turn" if turns == 1 else "turns"
		return "%s · %d %s left" % [condiment.display_name, turns, hour_word]
	return condiment.get_fuse_summary()


func _tile_map() -> HexTileMap:
	var tree := get_tree()
	if tree == null:
		return null
	return tree.get_first_node_in_group(HEX_MAP_GROUP) as HexTileMap


func _await_consume_animation() -> void:
	if GameManager.skip_presentation:
		return
	var state := {"done": false}
	var on_done := func() -> void:
		state.done = true
	EventBus.condiment_consume_animation_finished.connect(on_done)
	var timer := get_tree().create_timer(0.85)
	timer.timeout.connect(func() -> void: state.done = true)
	while not state.done and is_inside_tree():
		await get_tree().process_frame
	if EventBus.condiment_consume_animation_finished.is_connected(on_done):
		EventBus.condiment_consume_animation_finished.disconnect(on_done)


func _restore_board_hover_after_drink() -> void:
	# Drink drag swallows mouse-up. Replay pointer motion so map hover resumes.
	EventBus.tooltip_hover_refresh_requested.emit()


func _hex_under_mouse() -> Hex:
	# Resolve the hex under the cursor so a belt drop can land on a tile.
	var tile_map := _tile_map()
	if tile_map == null:
		return null
	var coords := tile_map.base_layer.local_to_map(
		tile_map.to_local(tile_map.get_global_mouse_position())
	)
	if not tile_map.is_in_map(coords):
		return null
	return tile_map.map_data.get(coords) as Hex


func _unhandled_input(event: InputEvent) -> void:
	if targeting_slot < 0 or _consuming:
		return
	# Esc still aborts a drag if the belt did not consume the event first.
	if event.is_action_pressed("ui_cancel"):
		cancel_targeting()
		get_viewport().set_input_as_handled()


func _on_turn_started() -> void:
	if targeting_slot >= 0 and GameManager.is_processing_turn:
		cancel_targeting()
