class_name DayTargetBar
extends PanelContainer

## Day target as a progress bar: the target on the left, what is still needed on the right.
## The rating panel drains each Turn's score into it with play_fill. Look lives in day_target_bar.tscn.

const LEFT_FORMAT := "%s left"
## Brightness of the bar while a big Turn fills it.
const GLOW_MODULATE := Color(1.45, 1.35, 1.15, 1.0)
const GLOW_FADE_DURATION := 0.35
## Burst particles at the fill's end: at least this many, up to BURST_MAX_AMOUNT for a Turn that
## adds BURST_FULL_FRACTION of the target or more. Untuned.
const BURST_MIN_AMOUNT := 8
const BURST_MAX_AMOUNT := 48
const BURST_FULL_FRACTION := 0.6

@onready var _bar: ProgressBar = %Bar
@onready var _target_label: Label = %TargetLabel
@onready var _left_label: Label = %LeftLabel
@onready var _burst: CPUParticles2D = %Burst

var _shown_score := 0
var _fill_tween: Tween
var _glow_tween: Tween


func _ready() -> void:
	_snap()
	EventBus.required_score_changed.connect(_refresh)
	EventBus.total_round_score_changed.connect(_on_total_round_score_changed)
	# This node readies before the run resets, so the first values can be last run's.
	EventBus.run_state_loaded.connect(_snap)


## Fills from from_score to to_score over duration. Glows on the way when glow is true, then
## bursts at the end, harder the bigger fraction (the Turn's share of the target) is.
## Await to wait for the fill and burst.
func play_fill(from_score: int, to_score: int, duration: float, glow: bool, fraction: float) -> void:
	_kill_tweens()
	_show_score(from_score)
	if glow:
		_glow_tween = create_tween()
		_glow_tween.tween_property(_bar, "modulate", GLOW_MODULATE, duration * 0.3)
	_fill_tween = create_tween()
	_fill_tween.tween_method(
		func(value: float) -> void: _show_score(int(round(value))),
		float(from_score),
		float(to_score),
		duration
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await TweenWait.finished(self, _fill_tween)
	_show_score(to_score)
	if fraction > 0.0:
		_play_burst(fraction)
	if glow:
		_glow_tween = create_tween()
		_glow_tween.tween_property(_bar, "modulate", Color.WHITE, GLOW_FADE_DURATION / GameManager.game_speed)
		await TweenWait.finished(self, _glow_tween)


func _play_burst(fraction: float) -> void:
	var strength := clampf(fraction / BURST_FULL_FRACTION, 0.0, 1.0)
	_burst.amount = int(lerpf(BURST_MIN_AMOUNT, BURST_MAX_AMOUNT, strength))
	_burst.initial_velocity_max = lerpf(120.0, 260.0, strength)
	var bar_rect := _bar.get_global_rect()
	var fill_x := bar_rect.position.x + bar_rect.size.x * clampf(float(_bar.value / _bar.max_value), 0.0, 1.0)
	_burst.global_position = Vector2(fill_x, bar_rect.get_center().y)
	_burst.restart()


func _snap() -> void:
	_kill_tweens()
	_bar.modulate = Color.WHITE
	_show_score(GameManager.total_round_score)


func _refresh() -> void:
	_show_score(_shown_score)


func _show_score(score: int) -> void:
	_shown_score = score
	var target := maxi(GameManager.required_score, 0)
	_bar.max_value = maxf(1.0, float(target))
	_bar.value = clampf(float(score), 0.0, _bar.max_value)
	_target_label.text = CountingNumber.format_int(target)
	_left_label.text = LEFT_FORMAT % CountingNumber.format_int(maxi(target - score, 0))


func _on_total_round_score_changed() -> void:
	# Turn resolve fills the bar when the rating panel drains into it.
	if GameManager.is_processing_turn:
		return
	_snap()


func _kill_tweens() -> void:
	for tween: Tween in [_fill_tween, _glow_tween]:
		if tween != null and tween.is_valid():
			tween.kill()
