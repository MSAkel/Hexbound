class_name RatingPanel
extends PanelContainer

## The Turn's rating, top right above the Day target bar.
## Idle it shows the star and "Rating 0", or "- x N" when Meals on another Station left +Mult
## waiting for the Station that cooks next (Next Station Meals, Plan B). While a Turn resolves it shows Flavour x Mult, counting
## up as cards trigger. Once every trigger is done the pair merges into the Turn total, which then
## counts down to 0 while the target bar fills. Look lives in rating_panel.tscn.

enum Product { NONE = -1, FLAVOUR = 0, MULT = 1 }

const GROUP := "rating_panel"

## Longest wait for score floats still popping when the merge is requested.
const IN_FLIGHT_WAIT_CAP := 1.2

## A Flavour or Mult gain flashes its number this bright, then settles. Numbers never scale,
## so they stay inside the panel's border.
const GAIN_FLASH := Color(1.5, 1.5, 1.5, 1.0)
const GAIN_FLASH_DURATION := 0.25
## Smallest font a number shrinks to when it would not fit the panel.
const MIN_FONT_SIZE := 12

const MERGE_DURATION := 0.20
const TOTAL_FLASH_DURATION := 0.35
## Hold on the merged total before the Turn moves on to commit it.
const TOTAL_HOLD := 0.15
## Pause on the total before it drains into the target bar.
const DRAIN_DELAY := 0.35
const DRAIN_DURATION := 0.8

## Share of the Day target a Turn must add for the star to brighten and the bar to glow,
## and for the star to also throw particles. Untuned.
const BRIGHT_FRACTION := 0.2
const PARTICLE_FRACTION := 0.3
const STAR_BRIGHT_MODULATE := Color(1.6, 1.45, 1.1, 1.0)

const CAMERA_SHAKE_MIN := 3.0
const CAMERA_SHAKE_MAX := 14.0
const SHAKE_DURATION := 0.36

## Bar the Turn total drains into.
@export var target_bar: DayTargetBar

@onready var caption_label: Label = %CaptionLabel
@onready var star: TextureRect = %Star
@onready var star_particles: CPUParticles2D = %StarParticles
@onready var value_area: Control = %ValueArea
@onready var value_label: Label = %ValueLabel
@onready var formula: HBoxContainer = %Formula
@onready var flavour_label: Label = %FlavourLabel
@onready var times_label: Label = %TimesLabel
@onready var mult_label: Label = %MultLabel

var _accepting := false
## Latest Hour values from the tile map. Floats reserve these as they spawn.
var _target_flavour := 0
var _target_mult := 1
## Per product: ticket -> value that ticket shows when its float lands.
var _pending: Array[Dictionary] = [{}, {}]
var _last_applied_ticket: Array[int] = [-1, -1]
var _next_ticket := 0
var _shown_values: Array[int] = [0, 1]

var _flavour_counter: CountingNumber
var _mult_counter: CountingNumber
var _total_counter: CountingNumber
var _fx_tweens: Dictionary = {}
var _star_tween: Tween
## Font size each number has in the scene, before any shrink to fit.
var _base_font_sizes: Dictionary = {}


## The panel currently taking score floats, or null outside a presented resolve.
static func find_accepting(tree: SceneTree) -> RatingPanel:
	if tree == null:
		return null
	var panel := tree.get_first_node_in_group(GROUP) as RatingPanel
	if panel == null or not panel.is_accepting():
		return null
	return panel


## Which number a floating text payout feeds, read from its stat icon.
static func product_for_float(icon: Texture2D, target_icon: Texture2D) -> Product:
	if icon == null or target_icon != null:
		return Product.NONE
	if icon == TileCard.ICON_FLAVOUR:
		return Product.FLAVOUR
	if icon == TileCard.ICON_MULT:
		return Product.MULT
	return Product.NONE


func _ready() -> void:
	add_to_group(GROUP)
	clip_contents = false
	caption_label.text = GameTerms.RATING.to_upper()
	for label: Label in [flavour_label, times_label, mult_label, value_label]:
		_base_font_sizes[label] = label.get_theme_font_size("font_size")
	value_area.resized.connect(_fit_text)

	_flavour_counter = CountingNumber.new(
		self,
		func(_text: String) -> void: pass,
		false,
		func(as_int: int) -> void: _set_text(flavour_label, _format_flavour(as_int))
	)
	_mult_counter = CountingNumber.new(
		self,
		func(_text: String) -> void: pass,
		false,
		func(as_int: int) -> void: _set_text(mult_label, CountingNumber.format_int(maxi(1, as_int)))
	)
	_total_counter = CountingNumber.new(
		self,
		func(_text: String) -> void: pass,
		false,
		func(as_int: int) -> void: _set_text(value_label, CountingNumber.format_int(as_int))
	)

	EventBus.turn_ended.connect(_on_turn_ended)
	EventBus.hour_results_reset.connect(_on_hour_results_reset)
	EventBus.hour_results_changed.connect(_on_hour_results_changed)
	EventBus.hour_score_presentation_requested.connect(_on_hour_score_presentation_requested)
	EventBus.round_score_commit_animation_requested.connect(_on_round_score_commit_animation_requested)
	EventBus.run_state_loaded.connect(_show_idle)
	EventBus.next_station_gifts_changed.connect(_refresh_waiting)
	EventBus.turn_started.connect(_refresh_waiting)
	EventBus.card_played.connect(_on_card_played)

	_show_idle()


func is_accepting() -> bool:
	return _accepting


## Reserves the current Hour value for a float that will land later.
func reserve(product: int) -> int:
	var ticket := _next_ticket
	_next_ticket += 1
	_pending[product][ticket] = _target_value(product)
	return ticket


## A float landed. Shows the value it reserved unless a later float already landed.
func absorb(product: int, ticket: int) -> void:
	if not _pending[product].has(ticket):
		return
	var value: int = _pending[product][ticket]
	_pending[product].erase(ticket)
	if not _accepting or ticket < _last_applied_ticket[product]:
		return
	_last_applied_ticket[product] = ticket
	_show_value(product, value)


## Float was freed before landing.
func cancel(product: int, ticket: int) -> void:
	if product == Product.FLAVOUR or product == Product.MULT:
		_pending[product].erase(ticket)


func _target_value(product: int) -> int:
	return _target_flavour if product == Product.FLAVOUR else _target_mult


func _has_floats_in_flight() -> bool:
	return not _pending[Product.FLAVOUR].is_empty() or not _pending[Product.MULT].is_empty()


#region States

## Star and "Rating 0".
func _show_idle() -> void:
	_accepting = false
	_kill_fx()
	_clear_pending()
	_total_counter.snap_to(0)
	formula.visible = false
	_reset_control(value_label)
	value_label.visible = true
	_reset_star()
	_refresh_waiting()


## Flavour x Mult from "-" x 1.
func _show_formula() -> void:
	_kill_fx()
	_clear_pending()
	_shown_values = [0, 1]
	var waiting := _waiting_mult()
	_shown_values = [0, waiting]
	_flavour_counter.snap_to(0)
	_mult_counter.snap_to(waiting)
	for control: Control in [formula, flavour_label, times_label, mult_label]:
		_reset_control(control)
	formula.visible = true
	formula.queue_sort()
	value_label.visible = false


func _clear_pending() -> void:
	for ticket_values: Dictionary in _pending:
		ticket_values.clear()
	_last_applied_ticket = [-1, -1]


func _reset_control(control: Control) -> void:
	control.scale = Vector2.ONE
	control.modulate = Color.WHITE


func _reset_star() -> void:
	if _star_tween != null and _star_tween.is_valid():
		_star_tween.kill()
	star.modulate = Color.WHITE

#endregion


#region Hour lifecycle

func _on_turn_ended() -> void:
	if GameManager.skip_presentation:
		return
	_show_formula()
	_accepting = true


func _on_hour_results_reset() -> void:
	_target_flavour = 0
	_target_mult = 1
	if _accepting:
		_show_formula()


func _on_hour_results_changed(_segment_index: int, flavour: int, mult: float, _gold: int) -> void:
	_target_flavour = flavour
	_target_mult = CountingNumber.combined_display_mult(mult, 1.0)

#endregion


#region Per-trigger gains

func _show_value(product: int, value: int) -> void:
	var previous := _shown_values[product]
	if value == previous:
		return
	_shown_values[product] = value
	var counter := _flavour_counter if product == Product.FLAVOUR else _mult_counter
	var label := flavour_label if product == Product.FLAVOUR else mult_label
	counter.play(value)
	_flash(label, GAIN_FLASH_DURATION)


## Brightens the number and lets it settle back. No scale, so it never leaves the border.
func _flash(label: Label, duration: float) -> Tween:
	label.modulate = GAIN_FLASH
	var tween := _replace_fx_tween(label)
	tween.tween_property(label, "modulate", Color.WHITE, duration / GameManager.game_speed)
	return tween


#endregion


#region Merge into the Turn total

func _on_hour_score_presentation_requested(flavour: int, mult: float, score: int) -> void:
	_present_score(flavour, CountingNumber.combined_display_mult(mult, 1.0), score)


func _present_score(flavour: int, mult: int, score: int) -> void:
	if not formula.visible:
		_show_formula()
	await _wait_for_floats_in_flight()
	_accepting = false

	# Catch payouts that changed the Hour without a float of their own.
	_show_value(Product.FLAVOUR, flavour)
	_show_value(Product.MULT, mult)

	if score <= 0 or flavour <= 0:
		await _hold(TOTAL_HOLD)
		_show_idle()
		EventBus.hour_score_presentation_finished.emit()
		return

	await _hold(0.18)
	await _play_merge()
	await _play_total_pop(score)
	await _hold(TOTAL_HOLD)
	EventBus.hour_score_presentation_finished.emit()


func _wait_for_floats_in_flight() -> void:
	var timer := GameManager.create_pauseable_timer(IN_FLIGHT_WAIT_CAP / GameManager.game_speed)
	while _has_floats_in_flight() and timer.time_left > 0.0 and is_inside_tree():
		await get_tree().process_frame


func _hold(seconds: float) -> void:
	await GameManager.create_pauseable_timer(seconds / GameManager.game_speed).timeout


## Flavour and Mult slide into the x and fade, inside the panel.
func _play_merge() -> void:
	_kill_fx()
	# Settle the counts and let the row sort once, so no text change re-sorts it mid-merge.
	_flavour_counter.snap_to(_shown_values[Product.FLAVOUR])
	_mult_counter.snap_to(_shown_values[Product.MULT])
	for control: Control in [flavour_label, times_label, mult_label]:
		_reset_control(control)
	formula.queue_sort()
	await get_tree().process_frame
	var speed := GameManager.game_speed

	var center_x := times_label.position.x + times_label.size.x * 0.5
	var merge := create_tween()
	merge.set_parallel(true)
	for control: Control in [flavour_label, mult_label]:
		var target_x := center_x - control.size.x * 0.5
		merge.tween_property(control, "position:x", target_x, MERGE_DURATION / speed).set_trans(
			Tween.TRANS_BACK
		).set_ease(Tween.EASE_IN)
		merge.tween_property(control, "modulate", Color(1.0, 1.0, 1.0, 0.0), MERGE_DURATION / speed).set_ease(
			Tween.EASE_IN
		)
	merge.tween_property(times_label, "modulate", Color(1.0, 1.0, 1.0, 0.0), MERGE_DURATION / speed)
	await TweenWait.finished(self, merge)
	formula.visible = false


## The total flashes in and counts up.
func _play_total_pop(score: int) -> void:
	var intensity := ScoreReadoutStyle.intensity_for_score(score)
	_total_counter.snap_to(0)
	value_label.visible = true
	_reset_control(value_label)

	AudioManager.play_sfx(UISounds.STATION_RESULT)
	_shake_screen(intensity)
	var count_tween := _total_counter.play(score)
	var flash := _flash(value_label, TOTAL_FLASH_DURATION)
	await TweenWait.finished(self, count_tween)
	await TweenWait.finished(self, flash)

#endregion


#region Drain into the target bar

func _on_round_score_commit_animation_requested(transfer_amount: int, round_score_before: int) -> void:
	if not GameManager.is_processing_turn:
		return
	_drain_into_bar(transfer_amount, round_score_before)


func _drain_into_bar(amount: int, before: int) -> void:
	var after := before + amount
	if amount <= 0 or target_bar == null:
		_show_idle()
		EventBus.round_score_count_finished.emit()
		return

	await _hold(DRAIN_DELAY)
	var speed := GameManager.game_speed
	var duration := DRAIN_DURATION / speed
	var fraction := float(amount) / float(maxi(GameManager.required_score, 1))
	var bright := fraction >= BRIGHT_FRACTION
	if bright:
		_brighten_star(fraction >= PARTICLE_FRACTION)

	_total_counter.kill()
	var drain := create_tween()
	drain.tween_method(
		func(value: float) -> void: _set_text(value_label, CountingNumber.format_int(int(round(value)))),
		float(amount),
		0.0,
		duration
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await target_bar.play_fill(before, after, duration, bright, fraction)
	await TweenWait.finished(self, drain)
	_settle_star()
	_show_idle_keeping_star()
	EventBus.round_score_count_finished.emit()


func _brighten_star(with_particles: bool) -> void:
	_reset_star()
	_star_tween = create_tween()
	_star_tween.tween_property(star, "modulate", STAR_BRIGHT_MODULATE, 0.18 / GameManager.game_speed)
	if with_particles:
		star_particles.position = star.size * 0.5
		star_particles.restart()


func _settle_star() -> void:
	if _star_tween != null and _star_tween.is_valid():
		_star_tween.kill()
	_star_tween = create_tween()
	_star_tween.tween_property(star, "modulate", Color.WHITE, 0.3 / GameManager.game_speed)


## Back to "Rating 0" while the star eases back on its own.
func _show_idle_keeping_star() -> void:
	_accepting = false
	_kill_fx()
	_clear_pending()
	_total_counter.snap_to(0)
	formula.visible = false
	_reset_control(value_label)
	value_label.visible = true
	_refresh_waiting()

#endregion


#region Waiting Mult

## Mult the Station that cooks next starts its Turn with: 1 plus +Mult other Stations left for it.
func _waiting_mult() -> int:
	var map := get_tree().get_first_node_in_group("hex_map_group") as HexTileMap if is_inside_tree() else null
	if map == null or not map.is_node_ready():
		return 1
	return CountingNumber.combined_display_mult(
		1.0 + MealRules.waiting_station_mult(map, map.get_cooking_segment()), 1.0
	)


## While idle, "- x N" when Mult is waiting, else "Rating 0".
func _refresh_waiting() -> void:
	if _accepting:
		return
	var waiting := _waiting_mult()
	var show_waiting := waiting > 1
	formula.visible = show_waiting
	value_label.visible = not show_waiting
	if show_waiting:
		_shown_values = [0, waiting]
		_flavour_counter.snap_to(0)
		_mult_counter.snap_to(waiting)
		formula.queue_sort()


func _on_card_played(_card_ui: CardUI) -> void:
	_refresh_waiting()

#endregion


#region Helpers

func _replace_fx_tween(control: Control) -> Tween:
	var existing: Variant = _fx_tweens.get(control)
	if existing is Tween and (existing as Tween).is_valid():
		(existing as Tween).kill()
	var tween := create_tween()
	_fx_tweens[control] = tween
	return tween


func _kill_fx() -> void:
	for tween: Variant in _fx_tweens.values():
		if tween is Tween and (tween as Tween).is_valid():
			(tween as Tween).kill()
	_fx_tweens.clear()


func _set_text(label: Label, text: String) -> void:
	if label.text == text:
		return
	label.text = text
	_fit_text()


## Shrinks the numbers just enough to fit inside the panel's border, and back to their scene
## size once they fit again.
func _fit_text() -> void:
	var available := value_area.size.x
	if available <= 0.0:
		return
	_fit_labels([value_label], available, 0.0)
	_fit_labels(
		[flavour_label, times_label, mult_label],
		available,
		float(formula.get_theme_constant("separation") * 2)
	)


func _fit_labels(labels: Array[Label], available: float, gaps: float) -> void:
	var widths := 0.0
	for label: Label in labels:
		widths += _text_width(label, int(_base_font_sizes[label]))
	var factor := 1.0 if widths + gaps <= available else maxf(available - gaps, 1.0) / widths
	for label: Label in labels:
		var font_size := maxi(MIN_FONT_SIZE, floori(int(_base_font_sizes[label]) * factor))
		if label.get_theme_font_size("font_size") != font_size:
			label.add_theme_font_size_override("font_size", font_size)


func _text_width(label: Label, font_size: int) -> float:
	var font := label.get_theme_font("font")
	var outline := label.get_theme_constant("outline_size")
	return font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + outline


func _format_flavour(value: int) -> String:
	return "-" if value == 0 else CountingNumber.format_int(value)


func _shake_screen(intensity: float) -> void:
	var camera := get_viewport().get_camera_2d()
	if camera == null or not camera.has_method("shake"):
		return
	camera.shake(lerpf(CAMERA_SHAKE_MIN, CAMERA_SHAKE_MAX, intensity), SHAKE_DURATION)


func _exit_tree() -> void:
	for counter: CountingNumber in [_flavour_counter, _mult_counter, _total_counter]:
		if counter != null:
			counter.kill()

#endregion
