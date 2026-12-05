class_name StationUpgradeChoice
extends Control

## Level 3 and level 6 perk pick for a typed station, or a Station type choice (two setups met, or a
## switch offer with "keep current" first). Opens over the board when StationManager asks for it,
## blocks play until the player picks, and keeps any Hour in progress waiting meanwhile.
## For a chef who takes every pick (Chef de Cuisine) it only announces both perks, with a Close button.

const ACTIVE_BADGE_SCENE := preload("res://scenes/ui/station_upgrade_choice/active_perk_badge.tscn")
const ALL_PERKS_FOOTER_SCENE := preload("res://scenes/ui/station_upgrade_choice/all_perks_footer.tscn")
const DIM_COLOR := Color(0.098, 0.096, 0.092, 0.72)
const OPTION_FILL := Color(0.13, 0.1, 0.12, 0.96)
const OPTION_SIZE := Vector2(300, 190)
const HOVER_SCALE := 1.05
const PICK_SCALE := 1.12
const SUBTITLE_COLOR := Color(0.97, 0.93, 0.8, 1)

var _segment_index := -1
var _dim: ColorRect
var _title: Label
var _subtitle: Label
var _options_row: HBoxContainer
## Note and Close button, shown instead of a pick when the chef gets every perk.
var _all_perks_footer: Control
var _close_button: Button
## True while the popup announces perks instead of asking for one.
var _announcing := false
## True while the popup asks for a Station type instead of a perk.
var _type_choice := false
var _board_view_button: Button
## True while the options are hidden so the player can inspect the board.
var _board_view := false
var _option_panels: Array[PanelContainer] = []
## Option lifted by mouse hover or keyboard focus, -1 for none.
var _focus_index := -1
var _picking := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	hide()
	add_to_group(InputManager.MENU_GROUP)
	EventBus.station_choice_requested.connect(_on_station_choice_requested)
	StationManager.choice_resolved.connect(_on_choice_resolved)


func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = DIM_COLOR
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 18)
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(content)

	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 40)
	content.add_child(_title)

	_subtitle = Label.new()
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.add_theme_font_size_override("font_size", 20)
	_subtitle.add_theme_color_override("font_color", SUBTITLE_COLOR)
	content.add_child(_subtitle)

	_options_row = HBoxContainer.new()
	_options_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_options_row.add_theme_constant_override("separation", 36)
	_options_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(_options_row)

	_all_perks_footer = ALL_PERKS_FOOTER_SCENE.instantiate()
	content.add_child(_all_perks_footer)
	_close_button = _all_perks_footer.get_node("%CloseButton")
	_close_button.pressed.connect(_close_announcement)

	# Pinned top center, like the card pick, so it stays put and off the board when the options hide.
	_board_view_button = Button.new()
	_board_view_button.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_board_view_button.offset_left = -90.0
	_board_view_button.offset_right = 90.0
	_board_view_button.offset_top = 32.0
	_board_view_button.offset_bottom = 72.0
	_board_view_button.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_board_view_button.pressed.connect(func() -> void: _set_board_view(not _board_view))
	add_child(_board_view_button)
	PadPrompt.attach(_board_view_button, InputManager.ACTION_ALT, PadPrompt.Side.LEFT)


func _on_station_choice_requested(segment_index: int) -> void:
	var station_type := StationManager.get_station_type(segment_index)
	_type_choice = StationManager.is_type_choice_pending(segment_index)
	if _type_choice:
		if StationManager.get_type_options(segment_index).is_empty():
			return
	elif station_type == null or StationManager.get_choice_options(segment_index).is_empty():
		return
	_segment_index = segment_index
	_picking = false
	_announcing = not _type_choice and GameManager.chef.takes_every_station_pick()
	if _type_choice:
		_populate_types()
	else:
		_populate(station_type)
	# Never steal the card pick or merchant. Sit on top of them instead.
	if UiManager.active_panel == null or not UiManager.active_panel.visible:
		UiManager.show_panel(self)
	else:
		show()
	move_to_front()
	_set_board_view(false)
	focus_default.call_deferred()
	EventBus.toggle_tooltip.emit(false, "", Rect2())
	if not GameManager.skip_presentation:
		AudioManager.play_sfx(UISounds.CARD_REVEAL)
	_play_intro()


## The station lost its type while its pick was open. Close without picking.
func _on_choice_resolved(segment_index: int) -> void:
	if segment_index != _segment_index or _picking:
		return
	_segment_index = -1
	AudioManager.stop_ui_hover()
	hide()


func _populate(station_type: StationType) -> void:
	for panel: PanelContainer in _option_panels:
		panel.queue_free()
	_option_panels.clear()
	_focus_index = -1
	var level := StationManager.get_pending_choice_level(_segment_index)
	if level <= 0:
		level = StationManager.CHOICE_LEVEL
	_title.text = "%s · Level %d" % [station_type.display_name, level]
	_title.add_theme_color_override("font_color", station_type.color)
	var instruction := "Choose one perk for this station."
	if _announcing:
		instruction = "Both perks are now active on this station."
	_subtitle.text = "Level %d reached. %s" % [level, instruction]
	var options := StationManager.get_choice_options(_segment_index)
	for i in options.size():
		var panel := _make_option(options[i], station_type, i)
		_options_row.add_child(panel)
		_option_panels.append(panel)


## Type choice: one option per Station type, showing its default perk. With keep, the first option
## is the current type and says so.
func _populate_types() -> void:
	for panel: PanelContainer in _option_panels:
		panel.queue_free()
	_option_panels.clear()
	_focus_index = -1
	var keep := StationManager.is_type_choice_keep(_segment_index)
	var options := StationManager.get_type_options(_segment_index)
	if keep:
		var current := options[0]
		_title.text = current.display_name
		_title.add_theme_color_override("font_color", current.color)
		_subtitle.text = "Another setup is complete. Switching costs 1 level and its perks start next Day."
	else:
		_title.text = "Choose a Station"
		_title.add_theme_color_override("font_color", SUBTITLE_COLOR)
		_subtitle.text = "This Station meets more than one setup. Choose its type."
	for i in options.size():
		var heading := options[i].display_name
		if keep:
			heading = "Keep %s" % heading if i == 0 else "Switch to %s" % heading
		var text := "[b]%s[/b]" % heading
		if options[i].default_perk != null:
			text += "
" + CardKeywordGlossary.to_bbcode(options[i].default_perk.description)
		var panel := _make_option(null, options[i], i, text)
		_options_row.add_child(panel)
		_option_panels.append(panel)


## perk is null for a type choice option; body_bbcode then replaces the perk text.
func _make_option(perk: StationPerk, station_type: StationType, index: int, body_bbcode: String = "") -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = OPTION_SIZE
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	if not _announcing:
		panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		panel.focus_mode = Control.FOCUS_ALL
	var style := StyleBoxFlat.new()
	style.bg_color = OPTION_FILL
	style.border_color = station_type.color
	style.set_border_width_all(3)
	style.set_corner_radius_all(14)
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 8
	style.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", style)

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 10)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(column)

	if station_type.icon != null:
		var icon := TextureRect.new()
		icon.texture = station_type.icon
		icon.custom_minimum_size = Vector2(56, 56)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(icon)

	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.fit_content = true
	text.scroll_active = false
	text.custom_minimum_size = Vector2(OPTION_SIZE.x - 36, 0)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_theme_font_size_override("normal_font_size", 20)
	var body := body_bbcode if perk == null else CardKeywordGlossary.to_bbcode(perk.description)
	text.text = "[center]%s[/center]" % body
	column.add_child(text)

	if _announcing:
		column.add_child(ACTIVE_BADGE_SCENE.instantiate())
		return panel

	panel.mouse_entered.connect(_set_focus.bind(index))
	panel.mouse_exited.connect(_on_option_mouse_exited.bind(index))
	panel.focus_entered.connect(_set_focus.bind(index))
	panel.gui_input.connect(_on_option_input.bind(index))
	return panel


func _on_option_mouse_exited(index: int) -> void:
	if _focus_index == index:
		_set_focus(-1)


## Options are focusable, so keyboard and controller navigation is Godot's own. Accept picks.
func _on_option_input(event: InputEvent, index: int) -> void:
	var mouse_event := event as InputEventMouseButton
	var clicked := mouse_event != null and mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT
	if clicked or event.is_action_pressed(&"ui_accept"):
		accept_event()
		_pick(index)


## _input, not _unhandled_input: the in-run controller reads the same button for station info.
func _input(event: InputEvent) -> void:
	if not visible or _picking or get_viewport().is_input_handled():
		return
	if event.is_action_pressed(InputManager.ACTION_ALT):
		set_board_view(not _board_view)
		get_viewport().set_input_as_handled()


## InputManager menu hook. The board view hands input to the in-run controller.
func is_gamepad_menu_active() -> bool:
	return not _board_view and not _picking


## InputManager menu hook.
func focus_default() -> void:
	if not visible or _board_view or _picking or _option_panels.is_empty():
		return
	if _announcing:
		_close_button.grab_focus()
		return
	_option_panels[clampi(_focus_index, 0, _option_panels.size() - 1)].grab_focus()


func is_board_view_active() -> bool:
	return visible and _board_view


func set_board_view(active: bool) -> void:
	if not visible or active == _board_view:
		return
	AudioManager.play_sfx(UISounds.CLICK)
	_set_board_view(active)


## Lifts the focused option and settles the rest. -1 clears focus.
func _set_focus(index: int) -> void:
	if _picking or index == _focus_index:
		return
	_focus_index = index
	if index >= 0 and not GameManager.skip_presentation:
		AudioManager.play_ui_hover()
	else:
		AudioManager.stop_ui_hover()
	for i in _option_panels.size():
		var panel := _option_panels[i]
		panel.pivot_offset = panel.size * 0.5
		var target := Vector2.ONE * (HOVER_SCALE if i == index else 1.0)
		create_tween().tween_property(panel, "scale", target, 0.12).set_trans(Tween.TRANS_SINE)


func _pick(index: int) -> void:
	if _picking:
		return
	_picking = true
	AudioManager.stop_ui_hover()
	AudioManager.play_sfx(UISounds.CLICK)
	var picked := _option_panels[index]
	picked.pivot_offset = picked.size * 0.5
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(picked, "scale", Vector2.ONE * PICK_SCALE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(
		Tween.EASE_OUT
	)
	for other: PanelContainer in _option_panels:
		if other != picked:
			tween.tween_property(other, "modulate:a", 0.0, 0.2)
	tween.chain().tween_property(self, "modulate:a", 0.0, 0.2)
	tween.chain().tween_callback(_finish_pick.bind(index))


func _close_announcement() -> void:
	if _picking:
		return
	_picking = true
	AudioManager.play_sfx(UISounds.CLICK)
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.2)
	tween.tween_callback(_finish_pick.bind(0))


func _finish_pick(index: int) -> void:
	hide()
	modulate.a = 1.0
	var segment_index := _segment_index
	_segment_index = -1
	if _type_choice:
		StationManager.resolve_type_choice(segment_index, index)
	else:
		StationManager.resolve_choice(segment_index, index)


func _play_intro() -> void:
	modulate.a = 1.0
	if GameManager.skip_presentation:
		return
	_dim.modulate.a = 0.0
	create_tween().tween_property(_dim, "modulate:a", 1.0, 0.2)
	_title.modulate.a = 0.0
	create_tween().tween_property(_title, "modulate:a", 1.0, 0.25)
	for i in _option_panels.size():
		var panel := _option_panels[i]
		panel.modulate.a = 0.0
		var tween := create_tween()
		tween.tween_interval(0.08 + 0.1 * i)
		tween.tween_property(panel, "modulate:a", 1.0, 0.22)


## Press to hide the options and inspect the board, press again to bring them back.
## Input passes through to the map while hidden. Does not resolve the pick.
func _set_board_view(active: bool) -> void:
	_board_view = active
	_board_view_button.text = "Show Options" if active else "Show Board"
	_dim.visible = not active
	_title.visible = not active
	_subtitle.visible = not active
	_options_row.visible = not active
	_all_perks_footer.visible = _announcing and not active
	mouse_filter = Control.MOUSE_FILTER_IGNORE if active else Control.MOUSE_FILTER_STOP
	if active:
		# The board view belongs to the in-run controller. A focused button would eat its presses.
		if _board_view_button.has_focus() and InputManager.is_using_gamepad():
			_board_view_button.release_focus()
	else:
		focus_default.call_deferred()
