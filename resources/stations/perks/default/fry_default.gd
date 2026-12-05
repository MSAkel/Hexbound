extends StationPerk

## Fry default perk: each retrigger on this Station gives the Station +Mult (not Garnished).
@export var mult_per_retrigger: float = 1.0


func on_card_retriggered(seg: int, tile: Hex, _card: TileCard) -> void:
	give_station_mult(seg, tile, mult_per_retrigger)
