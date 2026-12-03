class_name Hex
extends RefCounted

## One map cell. RefCounted so it does not leak when dropped from map_data.
## dispose() must run before the dict is cleared, because this object holds the map Node.

const CARD_ICON_UI = preload("uid://b2u0uxxntwomn")

var _coordinates: Vector2i = Vector2i(0, 0)
## The TileCard currently occupying this hex.
var active_tile_card: TileCard = null
var card_icon_ui: CardIconUI = null

var map: HexTileMap
var items_grid: Control
# Optional event tint layered on top of the normal active/inactive state.
var _event_rune_modulate: Color = Color.WHITE

# Match the dashed hex art size so overlays sit on the tile texture.
const HEX_TILE_SIZE := Vector2(HexTileMap.HEX_TEXTURE_SIZE)
const HEX_TILE_HALF := HEX_TILE_SIZE / 2
# Square rune controls. Centered on the hex because the icons still have side padding.
const HEX_RUNE_SIZE := HexTileMap.HEX_RUNE_SIZE
const RUNE_INACTIVE_MODULATE := Color(0.35, 0.35, 0.42, 0.78)
const RUNE_FADED_SECTOR_MODULATE := Color(0.58, 0.46, 0.34, 0.9)

var coordinates: Vector2i:
	get:
		return _coordinates

func _init(coords: Vector2i) -> void:
	_coordinates = coords


func setup(map_ref: Node2D) -> void:
	map = map_ref
	# Container sized to one hex; map_to_local returns the tile center
	items_grid = Control.new()
	items_grid.custom_minimum_size = HEX_TILE_SIZE
	items_grid.size = HEX_TILE_SIZE
	# Layout only. A default STOP filter would swallow motion before the map's hover sees it.
	items_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	items_grid.position = map.base_layer.map_to_local(coordinates) - HEX_TILE_HALF
	map.add_child(items_grid)


## Drops the map-side Control so regenerate and scene exit do not leave orphan UI.
func dispose() -> void:
	if items_grid != null and is_instance_valid(items_grid):
		items_grid.queue_free()
	items_grid = null
	card_icon_ui = null
	active_tile_card = null
	map = null


## False after dispose, or before setup, when this hex should not drive animations.
func is_on_map() -> bool:
	return map != null and items_grid != null and is_instance_valid(items_grid)


func _fit_rune_ui(rune_ui_node: CardIconUI) -> void:
	rune_ui_node.custom_minimum_size = HEX_RUNE_SIZE
	rune_ui_node.size = HEX_RUNE_SIZE
	rune_ui_node.position = (HEX_TILE_SIZE - HEX_RUNE_SIZE) * 0.5


## True when this hex cannot receive a new card. Sealed Hexes and a station's second Meal slot
## before level 3 both count.
func is_placement_blocked() -> bool:
	if StationManager.is_meal_slot_locked(coordinates):
		return true
	return EventManager.is_hex_sealed(coordinates)


func place_tile_card(rune: TileCard, animate: bool = true) -> void:
	# Prevent placing a rune if one already exists or the tile is locked for placement.
	if active_tile_card != null or is_placement_blocked():
		return
	
	# Each tile needs its own rune instance. hand/pool cards often share one .tres reference.
	active_tile_card = rune.duplicate(true)
	# Stars are not a stored property, so duplicate() drops them. A deck card with stars keeps them.
	active_tile_card.star_level = maxi(1, rune.star_level)
	# Index this occupant before chip refresh walks the board.
	_notify_occupancy_changed(null, active_tile_card)
	var new_rune_instance: CardIconUI = CARD_ICON_UI.instantiate()
	card_icon_ui = new_rune_instance
	new_rune_instance.map = map
	new_rune_instance.tile = self
	new_rune_instance.center_coordinates = coordinates
	_fit_rune_ui(new_rune_instance)
	# Add first so setup is not deferred. Deferred setup can run after the hex is disposed.
	items_grid.add_child(new_rune_instance)
	new_rune_instance.setup(active_tile_card)
	if animate and not GameManager.skip_presentation:
		new_rune_instance.play_placement_animation()
	_apply_display_mode()
	refresh_tile_card_visual_state()


# Restore a placed rune from a save file without duplicating the resource again.
func restore_placed_tile_card(rune: TileCard) -> void:
	if active_tile_card != null:
		return

	active_tile_card = rune
	# Index this occupant before chip refresh walks the board.
	_notify_occupancy_changed(null, active_tile_card)
	var new_rune_instance: CardIconUI = CARD_ICON_UI.instantiate()
	card_icon_ui = new_rune_instance
	new_rune_instance.map = map
	new_rune_instance.tile = self
	new_rune_instance.center_coordinates = coordinates
	new_rune_instance.setup(rune)
	_fit_rune_ui(new_rune_instance)
	items_grid.add_child(new_rune_instance)
	_apply_display_mode()
	refresh_tile_card_visual_state()


func _apply_display_mode() -> void:
	var has_rune := card_icon_ui != null and active_tile_card != null
	if card_icon_ui != null:
		card_icon_ui.visible = has_rune


## Resting modulate, this seat's chip, condiment badges, and garnish sparks.
func refresh_own_visuals() -> void:
	if card_icon_ui == null or active_tile_card == null:
		return

	var target_modulate := Color.WHITE
	if not active_tile_card.is_active or StationManager.is_meal_slot_locked(coordinates):
		target_modulate = RUNE_INACTIVE_MODULATE
	elif _event_rune_modulate != Color.WHITE:
		target_modulate = _event_rune_modulate

	card_icon_ui.apply_resting_modulate(target_modulate)
	card_icon_ui.refresh_output_chip(active_tile_card)
	card_icon_ui.refresh_condiment_badges(active_tile_card, coordinates)
	# Restore the garnish badge after load or chip refresh. A Garnish icon still flying in shows it
	# when it lands.
	if active_tile_card.is_garnished:
		if map == null or map.turn_resolver == null or not map.turn_resolver.is_garnish_flight_incoming(self):
			card_icon_ui.start_garnish_badge(active_tile_card.garnish_stacks)
	else:
		card_icon_ui.stop_garnish_badge()


## Own visuals plus every board-dependent chip. Dishes and steak-style cards read other seats.
func refresh_tile_card_visual_state() -> void:
	refresh_own_visuals()
	if map != null:
		map.refresh_board_output_chips()


func set_tile_card_event_modulate(modulate: Color) -> void:
	_event_rune_modulate = modulate
	refresh_own_visuals()


func clear_tile_card_event_modulate() -> void:
	_event_rune_modulate = Color.WHITE
	refresh_own_visuals()


# Clear the placed rune from this tile and remove its map UI.
func remove_tile_card() -> void:
	if active_tile_card == null:
		return

	var removed := active_tile_card
	active_tile_card = null
	# Drop the occupant from the board query before other chips refresh.
	_notify_occupancy_changed(removed, null)
	_event_rune_modulate = Color.WHITE
	if card_icon_ui != null:
		card_icon_ui.queue_free()
		card_icon_ui = null
	_apply_display_mode()
	if map != null:
		map.refresh_dish_output_chips()


# Play the rune trigger animation without applying the effect.
func play_tile_card_activation_animation() -> void:
	if active_tile_card == null or card_icon_ui == null:
		return
	
	# Only animate active runes so inactive runes do not look triggered.
	if active_tile_card.is_active:
		card_icon_ui.play_activation_animation()


# Chained activation from another rune's trigger ability.
func play_chained_tile_card_activation_animation() -> void:
	if active_tile_card == null or card_icon_ui == null:
		return

	if active_tile_card.is_active:
		card_icon_ui.play_chained_activation_animation()


# Gold highlight flash used during the post-turn segment result reveal.
func play_segment_result_animation() -> void:
	if card_icon_ui == null:
		return
	card_icon_ui.play_segment_result_animation()


## Keeps HexBoardQuery's card-to-hex index aligned with this seat.
func _notify_occupancy_changed(previous: TileCard, current: TileCard) -> void:
	if map != null:
		map.notify_tile_card_occupancy_changed(self, previous, current)


func apply_tile_card_activation(activation_scale: float = 1.0) -> void:
	if active_tile_card == null:
		return
	
	active_tile_card.activate_tile_card(self, activation_scale)
	refresh_tile_card_visual_state()


## Shows the garnish badge. With [param animate] it plays the intro and returns its length.
## Shared star-gain effect on this spot's card (CardIconUI.play_star_gain).
func play_star_gain() -> void:
	if card_icon_ui == null or active_tile_card == null:
		return
	card_icon_ui.play_star_gain(active_tile_card.star_level)


func start_garnish_badge(stacks: int = 1) -> void:
	if card_icon_ui == null:
		return
	card_icon_ui.start_garnish_badge(stacks)


func stop_garnish_badge() -> void:
	if card_icon_ui == null:
		return
	card_icon_ui.stop_garnish_badge()


func start_trigger_link_flash() -> void:
	if card_icon_ui == null:
		return
	card_icon_ui.start_trigger_link_flash()


func stop_trigger_link_flash() -> void:
	if card_icon_ui == null:
		return
	card_icon_ui.stop_trigger_link_flash()
