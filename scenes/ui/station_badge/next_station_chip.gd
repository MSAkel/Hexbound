class_name NextStationChip
extends Control

## Number chip on the corner of a Station badge: the +Mult Meals on the Station above left for this
## one (Guacamole, Tapenade), added when it starts cooking. Hidden when nothing is waiting.
## The look lives in next_station_chip.tscn.

@onready var _label: Label = $Chip/Amount

var _map: HexTileMap
var _segment := -1


func setup(map: HexTileMap, segment: int) -> void:
	_map = map
	_segment = segment
	EventBus.next_station_gifts_changed.connect(refresh)
	EventBus.turn_started.connect(refresh)
	EventBus.card_played.connect(_on_card_played)
	EventBus.hour_results_reset.connect(refresh)
	refresh()


func refresh() -> void:
	if _label == null:
		return
	var amount := MealRules.waiting_station_mult(_map, _segment) if _map != null else 0.0
	visible = not is_zero_approx(amount)
	_label.text = CountingNumber.format_additive_mult(amount)


func _on_card_played(_card_ui: CardUI) -> void:
	refresh()
