class_name ScoreLandFx
extends RefCounted

## Subtle panel pulse when a score lands.

const DURATION := 0.3
const PANEL_SCALE_PEAK := 1.015


## Very subtle panel pulse. Pivot stays at the panel center.
static func play_panel_pulse(host: Node, panel: Control) -> Tween:
	if panel == null or not is_instance_valid(panel):
		return null

	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2.ONE

	var duration := DURATION / GameManager.game_speed
	var tween := host.create_tween()
	tween.tween_property(panel, "scale", Vector2(PANEL_SCALE_PEAK, PANEL_SCALE_PEAK), duration * 0.35).set_trans(
		Tween.TRANS_SINE
	).set_ease(Tween.EASE_OUT)
	tween.tween_property(panel, "scale", Vector2.ONE, duration * 0.65).set_trans(Tween.TRANS_SINE).set_ease(
		Tween.EASE_IN_OUT
	)
	return tween
