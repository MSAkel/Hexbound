class_name CondimentBelt
extends Control

## Three square slots on the right, and the Bin It slot below them (CondimentManager.BIN_IT_SLOT).
## Drag a condiment out to drink it. Click one to open its Sell button. Bin It is dragged onto a board
## card the same way and has no Sell button.
## Slot cells come from condiment_slot.tscn. The drag ghost and Sell button are authored in this scene.
## Sits after the merchant in the tree, and takes the merchant's z_index while the shop is open,
## so the belt is drawn on the shop's layer and stays usable there.

const SLOT_SCENE := preload("res://scenes/ui/condiments/condiment_slot.tscn")
const GHOST_SIZE := Vector2(48, 48)

@onready var _slots_column: VBoxContainer = $SlotsColumn
@onready var _ghost: TextureRect = %DragGhost
@onready var _sell_prompt: SellPrompt = %SellPrompt
@onready var _merchant: Control = get_node_or_null("../Merchant")
## z_index from the scene, used whenever the merchant is not open.
@onready var _rest_z_index := z_index

var _slots: Array[CondimentSlot] = []
var _drag_index := -1
var _awaiting_consume := false
var _controller_focus_index := -1
## Where the press that began the drag landed. Released there, a drag counts as a click.
var _drag_press_position := Vector2.ZERO


func _ready() -> void:
	for i in CondimentManager.BELT_SIZE + 1:
		var slot: CondimentSlot = SLOT_SCENE.instantiate()
		slot.slot_index = i
		slot.drag_started.connect(_on_slot_drag_started)
		slot.clicked.connect(_on_slot_clicked)
		_slots_column.add_child(slot)
		_slots.append(slot)
	_ghost.size = GHOST_SIZE
	_sell_prompt.sell_requested.connect(_on_sell_requested)
	EventBus.condiment_belt_changed.connect(_on_belt_changed)
	EventBus.condiment_targeting_changed.connect(_on_targeting_changed)
	EventBus.condiment_consume_started.connect(_on_consume_started)
	EventBus.condiment_use_failed.connect(_on_use_failed)
	EventBus.turn_started.connect(_on_turn_started)
	UiManager.active_panel_changed.connect(_on_active_panel_changed)
	_refresh()


func _process(_delta: float) -> void:
	if _drag_index < 0 or _awaiting_consume:
		return
	_place_ghost_at_mouse()


func _input(event: InputEvent) -> void:
	if _drag_index < 0:
		return
	if event.is_action_pressed("ui_cancel"):
		_cancel_drag()
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventMouseButton:
		return
	# Right click puts the condiment back in its square.
	if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		_cancel_drag()
		get_viewport().set_input_as_handled()
		return
	if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_finish_drop()
		# Leave this mouse-up unhandled. The slot Control that took the press must
		# still see the release, or Viewport keeps GUI mouse focus on the belt
		# and map hover stops receiving motion until the next click.


func _refresh() -> void:
	for i in _slots.size():
		_slots[i].set_condiment(CondimentManager.get_slot(i))
		_slots[i].set_targeting(CondimentManager.targeting_slot == i)
		_slots[i].set_lifted(_drag_index == i)
	_apply_controller_focus_visual()


func _on_slot_drag_started(index: int) -> void:
	# A condiment that can't be drunk right now (e.g. an event blocks it) can still be sold.
	if _drag_index >= 0 or not CondimentManager.can_sell_now():
		return
	var condiment := CondimentManager.get_slot(index)
	if condiment == null:
		return
	_drag_index = index
	_drag_press_position = _slots[index].get_press_position()
	_sell_prompt.close()
	AudioManager.play_sfx(UISounds.CONDIMENT_GRAB)
	_show_ghost(condiment)
	_refresh()
	EventBus.condiment_drag_started.emit(index)
	if condiment.needs_tile_target() and CondimentManager.can_use(condiment):
		CondimentManager.begin_targeting(index)


func _on_targeting_changed(_slot_index: int) -> void:
	_refresh()


func _on_consume_started(slot_index: int, _condiment: Condiment) -> void:
	_awaiting_consume = true
	if slot_index >= 0 and slot_index < _slots.size():
		_slots[slot_index].clear_press()
	if GameManager.skip_presentation:
		_finish_consume_visuals()
		EventBus.condiment_consume_animation_finished.emit()
		return
	if _ghost.visible:
		await _play_ghost_consume()
	elif slot_index >= 0 and slot_index < _slots.size():
		await _slots[slot_index].play_consume_animation()
	_finish_consume_visuals()
	EventBus.condiment_consume_animation_finished.emit()


func _on_use_failed(condiment: Condiment) -> void:
	if condiment == null:
		return
	EventBus.toggle_tooltip.emit(
		true,
		"%s cannot be used right now." % condiment.display_name,
		get_global_rect()
	)


func _on_belt_changed() -> void:
	_sell_prompt.close()
	_refresh()


## The belt is usable in the run and the merchant. In the merchant it shares the shop's z_index.
## Being after the merchant in the tree, it would take clicks meant for any other panel, so its
## slots stop taking input while one is open.
func _on_active_panel_changed(panel: Control) -> void:
	_sell_prompt.close()
	var open_panel := panel if panel != null and is_instance_valid(panel) else null
	var over_merchant := open_panel != null and open_panel == _merchant
	z_index = _merchant.z_index if over_merchant else _rest_z_index
	var interactive := open_panel == null or over_merchant
	if not interactive:
		_cancel_drag()
	for slot: CondimentSlot in _slots:
		slot.set_interactive(interactive)


## A click opens the Sell button beside the condiment. A second click on it closes the button.
func _on_slot_clicked(index: int) -> void:
	if _drag_index >= 0:
		return
	_toggle_sell_prompt(index)


func _toggle_sell_prompt(index: int) -> void:
	var condiment := CondimentManager.get_slot(index)
	if condiment == null or index == CondimentManager.BIN_IT_SLOT:
		return
	if _sell_prompt.shown_index() == index:
		_sell_prompt.close()
		return
	if not CondimentManager.can_sell_now():
		return
	_sell_prompt.show_for(
		index, _slots[index].get_global_rect(), condiment.get_sell_value(), SellPrompt.Placement.LEFT
	)


func _on_sell_requested(index: int) -> void:
	if CondimentManager.sell_slot(index) < 0:
		return
	AudioManager.play_sfx(UISounds.GOLD_GAINED)
	EventBus.toggle_tooltip.emit(false, "", Rect2())


func _on_turn_started() -> void:
	_sell_prompt.close()
	if _drag_index >= 0 and not _awaiting_consume:
		_cancel_drag()


func _show_ghost(condiment: Condiment) -> void:
	_ghost.texture = condiment.icon
	_ghost.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	# Match the belt well. Leave the flask art untinted.
	_ghost.self_modulate = Color.WHITE
	_ghost.modulate = Color.WHITE
	_ghost.scale = Vector2.ONE
	_ghost.visible = true
	_place_ghost_at_mouse()


func _place_ghost_at_mouse() -> void:
	_ghost.global_position = get_global_mouse_position() - GHOST_SIZE * 0.5


func _play_ghost_consume() -> void:
	_ghost.pivot_offset = GHOST_SIZE * 0.5
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(_ghost, "scale", Vector2(0.25, 0.25), 0.24)
	tween.parallel().tween_property(_ghost, "modulate:a", 0.0, 0.24)
	await tween.finished


func _finish_consume_visuals() -> void:
	_ghost.visible = false
	_ghost.modulate = Color.WHITE
	_ghost.scale = Vector2.ONE
	_drag_index = -1
	_awaiting_consume = false
	_refresh()
	EventBus.tooltip_hover_refresh_requested.emit()


func _cancel_drag() -> void:
	if _drag_index < 0:
		return
	if _drag_index < _slots.size():
		_slots[_drag_index].clear_press()
	CondimentManager.cancel_targeting()
	_ghost.visible = false
	_drag_index = -1
	_awaiting_consume = false
	_refresh()
	EventBus.condiment_drag_ended.emit()


func _finish_drop() -> void:
	if _drag_index < 0 or _awaiting_consume:
		return
	var index := _drag_index
	var condiment := CondimentManager.get_slot(index)
	var mouse := get_global_mouse_position()
	# Releasing over the rack puts the bottle back. Same as a right-click cancel.
	if get_global_rect().has_point(mouse):
		_cancel_drag()
		# A long press that never moved began a drag by holding. It still opens the Sell button.
		if mouse.distance_to(_drag_press_position) < CondimentSlot.DRAG_START_THRESHOLD_PX:
			_toggle_sell_prompt(index)
		return
	if condiment == null:
		_cancel_drag()
		return
	if not CondimentManager.can_use(condiment):
		EventBus.condiment_use_failed.emit(condiment)
		_cancel_drag()
		return
	EventBus.condiment_drag_ended.emit()
	if condiment.needs_tile_target():
		# Tile drinks only apply when the cursor is over a valid occupied hex.
		if CondimentManager.try_apply_to_hex_under_mouse():
			return
		CondimentManager.show_tile_drop_failure_feedback()
		_cancel_drag()
		return
	# Instant drinks apply wherever they are dropped off the rack.
	CondimentManager.request_use_slot(index)


func ensure_controller_focus() -> void:
	_move_controller_focus_to(maxi(_controller_focus_index, 0))


func clear_controller_focus() -> void:
	_controller_focus_index = -1
	_apply_controller_focus_visual()


func move_controller_focus(direction: int) -> void:
	if _slots.is_empty():
		return
	var next := 0 if _controller_focus_index < 0 else _controller_focus_index + direction
	_move_controller_focus_to(next)


func activate_controller_focused_slot() -> void:
	if _controller_focus_index < 0 or _controller_focus_index >= _slots.size():
		return
	CondimentManager.request_use_slot(_controller_focus_index)


func get_controller_focus_index() -> int:
	return _controller_focus_index


func get_slot_global_rect(index: int) -> Rect2:
	if index < 0 or index >= _slots.size():
		return Rect2()
	return _slots[index].get_global_rect()


## The controller's Sell button. True when the focused condiment was sold.
func sell_controller_focused_slot() -> bool:
	if _controller_focus_index < 0 or _controller_focus_index >= _slots.size():
		return false
	var sell_panel := get_tree().get_first_node_in_group("card_sell_panel") as CardSellPanel
	if sell_panel == null or not sell_panel.sell_condiment(_controller_focus_index):
		return false
	_announce_controller_slot(_slots[_controller_focus_index])
	return true


func _move_controller_focus_to(index: int) -> void:
	if _slots.is_empty():
		return
	_controller_focus_index = clampi(index, 0, _slots.size() - 1)
	_apply_controller_focus_visual()


func _apply_controller_focus_visual() -> void:
	var previous_focus := -1
	for i in _slots.size():
		if _slots[i].controller_focused:
			previous_focus = i
			break
	for i in _slots.size():
		_slots[i].set_controller_focused(i == _controller_focus_index)
	if _controller_focus_index < 0:
		EventBus.toggle_tooltip.emit(false, "", Rect2())
		return
	if _controller_focus_index == previous_focus:
		return
	_announce_controller_slot(_slots[_controller_focus_index])


func _announce_controller_slot(slot: CondimentSlot) -> void:
	if slot.condiment != null:
		AudioManager.play_condiment_hover()
		EventBus.toggle_tooltip.emit(
			true,
			slot.get_slot_tooltip_text(),
			slot.get_global_rect()
		)
		return
	AudioManager.play_ui_hover()
	EventBus.toggle_tooltip.emit(true, slot.get_empty_tooltip_text(), slot.get_global_rect())
