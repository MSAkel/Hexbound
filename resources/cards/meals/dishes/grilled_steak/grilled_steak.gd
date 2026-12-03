extends MealCard

## Needs Beef. +60 Flavour (an exception to the Meal base rule). On every trigger it Garnishes itself
## once for each of: Salt on its station, Black Pepper on its station, a Wine being served on any
## station. A retrigger is a trigger, so it Garnishes again; the Garnish stack cap still applies.
## A Wine counts when its Grape is on its station and it is not idle in a locked Meal slot; it does
## not need to have fired yet.

const WINE_ID := "wine"
const SEASONING_IDS: Array[String] = ["salt", "black_pepper"]


func _before_trigger(tile: Hex) -> void:
	if not is_recipe_ready(tile):
		return
	for source: TileCard in _garnish_sources(tile):
		if not add_garnish():
			break
		# The Garnish icon flies from the card that gave it.
		var source_hex := _hex_for(tile, source)
		if source_hex != null:
			source._create_garnish_floating_text(source_hex, self)


func _meal_outputs(_tile: Hex, _preview: bool) -> Dictionary:
	return {"flavour": int(round(_get_production_amount()))}


func get_trigger_preview_coords(hover_tile: Hex) -> Array[Vector2i]:
	var coords := super.get_trigger_preview_coords(hover_tile)
	coords.append_array(_coords_for_placed_tile_cards(hover_tile, _station_seasonings(hover_tile)))
	coords.append_array(_coords_for_placed_tile_cards(hover_tile, _serving_wines(hover_tile)))
	return coords


## One card per Garnish source: the first Salt and first Black Pepper on its station, and the first
## Wine being served.
func _garnish_sources(tile: Hex) -> Array[TileCard]:
	var sources: Array[TileCard] = []
	var seasonings := _station_seasonings(tile)
	for card_id: String in SEASONING_IDS:
		for card: TileCard in seasonings:
			if card.id == card_id:
				sources.append(card)
				break
	var wines := _serving_wines(tile)
	if not wines.is_empty():
		sources.append(wines[0])
	return sources


## Salt and Black Pepper on its station (including any passed down by a Cutting Board).
func _station_seasonings(tile: Hex) -> Array[TileCard]:
	var found: Array[TileCard] = []
	if tile == null:
		return found
	for card: TileCard in _station_cards(tile):
		if card.id in SEASONING_IDS:
			found.append(card)
	return found


## Every placed Wine that would be served right now.
func _serving_wines(tile: Hex) -> Array[TileCard]:
	var wines: Array[TileCard] = []
	if tile == null or tile.map == null:
		return wines
	for card: TileCard in _get_all_placed_tile_cards(tile, TileCardType.MEAL):
		if card.id != WINE_ID:
			continue
		var wine := card as MealCard
		if wine != null and wine.is_serving(_hex_for(tile, card)):
			wines.append(card)
	return wines
