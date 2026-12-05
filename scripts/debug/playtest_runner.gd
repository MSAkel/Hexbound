extends Node

## Headless playtests. Plays seeded runs through the real day flow (Hours, leftover Hours,
## End Day, reward pick, merchant, events) with a bot and writes user://playtest_report.json.
##
## godot --headless --path . res://scenes/debug/playtest_runner.tscn -- [flags]
##   --runs=N          Seeds per chef (default 8). Every chef plays the same seeds.
##   --chef=<id>       One chef by id (resources/chefs/), e.g. sous_chef or forager.
##   --seed=<text>     Play one seed. --repeat=N plays it N times to check determinism.
##   --difficulty=N    Difficulty level as shown in game, 1 to 8 (default 1).
##   --power           Days have no goal and always play every Hour. Reports raw score per day.
##   --extra-hours     Normal days, but when an Hour is about to meet the goal with Hours to spare,
##                     also plays those Hours out as a what-if and reports what they would have scored.
##   --fuzz            Chaos bot: random legal actions. Fails on invariants and script errors.
##   --no-condiments   The bot never buys or drinks condiments.
##   --no-overplay     Cards only go on empty spots (no merging or replacing). A/B baseline.
##   --after-goal=<rule>  What the bot does once a Day's goal is met with Hours to spare: stop (default,
##                     ends the Day for the early-finish gold), continue (plays every Hour of every Day)
##                     or continue:<N> (plays on through Day N, then stops). Each Day records
##                     "continued" and the Hours played after the goal in leftover_hours.
##   --bot=<name>      Who plays: human (default, careful), or novice / casual / slip, which misjudge,
##                     miss mechanics and slip like a player still learning. See novice_policy.gd.
##                     --skill=0..1 and --learning=<per Day> override the profile.
##   --ledger          Log every Flavour, +Mult, xMult and Gold event of each real Hour with the card
##                     that paid it and the scales on it (details.hour_ledger). Read it with
##                     scripts/debug/analyze_score_ledger.py. Makes reports much larger.
##   --check-sim       Compare full state before and after every what-if Hour.
##   --verbose         One line per day.
##   --out=<path>      Report path (default user://playtest_report.json).
##
## The human bot previews every option with a what-if Hour (PlaytestSim), so it plays each
## chef's speciality through the real rules. Compare two reports with
## scripts/debug/compare_playtest_reports.py and list picks with analyze_pick_report.py.

const HEX_MAP_SCENE := preload("res://scenes/hex_tile_map.tscn")
const SCRIPT_ERROR_TRACKER := preload("res://scripts/debug/playtest_script_error_tracker.gd")
const PLAYTEST_SIM := preload("res://scripts/debug/playtest/playtest_sim.gd")
const HUMAN_POLICY := preload("res://scripts/debug/playtest/human_policy.gd")
const CHAOS_POLICY := preload("res://scripts/debug/playtest/chaos_policy.gd")
const NOVICE_POLICY := preload("res://scripts/debug/playtest/novice_policy.gd")
const BOTS: Array[String] = ["human", "novice", "casual", "slip"]
const REPORT_PATH := "user://playtest_report.json"
const STARTER_SEED_COUNT := 16
const DEFAULT_RUN_COUNT := 8
## Events that reroll part of the board at the start of every Hour. EventManager isn't in
## the sim snapshot, so --extra-hours can't roll those back and skips the probe on those days.
const PROBE_SKIPPED_EVENTS: Array[int] = [
	EventManager.Type.BLACKOUT,
]
## --events=<name,name,name>: the Day 3, 6 and 9 events, by EventManager.Type name.
var _forced_events: Array[int] = []
## --staff: Technique ids seated in seat order at the start of every run (a test hook).
var _forced_staff: Array[String] = []
## Safety stops for a run or Hour that never finishes.
const MAX_HOURS_PER_RUN := 120
const MAX_ACTIONS_PER_HOUR := 30
## choose_offer result that skips the pick (-1 asks for a reroll).
const SKIP_PICK := -2


## One merchant visit with the same shelves, prices and reroll costs as the Merchant panel.
class MerchantVisit:
	extends RefCounted

	var cards: Array[TileCard] = []
	var staff: Array[StaffCard] = []
	var condiments: Array[Condiment] = []
	## MerchantPacks.Kind per shelf slot, -1 once bought.
	var packs: Array[int] = []
	var reroll_cost := Merchant.BASE_REROLL_COST
	## Rerolls this visit that cost nothing (Restaurateur), as on the Merchant panel.
	var free_rerolls := 0
	## Bin Its bought this visit (each raises the next price, as on the Merchant panel).
	var bin_its_bought := 0
	var _runner: Node
	var _reroll_count := 0

	func _init(runner: Node) -> void:
		_runner = runner
		free_rerolls = GameManager.chef.free_merchant_rerolls()
		_roll_stock()
		for kind in MerchantPacks.draw_kinds(_reroll_count):
			packs.append(kind)

	## Rerolls change cards and condiments only. Packs stay for the whole visit.
	func _roll_stock() -> void:
		# One shelf of weighted slots, split the way the policies read it.
		cards.clear()
		staff.clear()
		for item in Merchant.draw_shelf_stock(_reroll_count, [] as Array[String], StaffManager.owned_ids()):
			if item is StaffCard:
				staff.append(item as StaffCard)
			elif item is TileCard:
				cards.append(item as TileCard)
		condiments = Merchant.draw_condiment_stock(_reroll_count)

	func price_of(item: Resource) -> int:
		return item.get_shop_price()

	## Gold a shelf pack costs. 0 for a slot already bought.
	func pack_price(index: int) -> int:
		if packs[index] < 0:
			return 0
		return MerchantPacks.price(packs[index] as MerchantPacks.Kind)

	## Whether the pack can be bought now (not sold, a free seat for a Technique pack).
	func can_open_pack(index: int) -> bool:
		if packs[index] < 0:
			return false
		var kind := packs[index] as MerchantPacks.Kind
		return (
			MerchantPacks.get_purchase_block_reason(kind).is_empty()
			and EconomyManager.can_afford(pack_price(index))
		)

	## A look at what a pack of this kind tends to hold, from a draw that is not the real one.
	## The bot judges packs with this, so it never knows the contents before it pays.
	func preview_pack(index: int) -> Array[Card]:
		return MerchantPacks.draw_contents(
			packs[index] as MerchantPacks.Kind,
			0,
			index,
			MerchantPacks.PREVIEW_STREAM_TAG
		)

	## Pays for the pack and returns its real cards, as the shop opens them. Empty when it can't be bought.
	func open_pack(index: int) -> Array[Card]:
		if not can_open_pack(index):
			return []
		var kind := packs[index] as MerchantPacks.Kind
		var contents := MerchantPacks.draw_contents(kind, 0, index)
		if contents.is_empty():
			return []
		var price := pack_price(index)
		EconomyManager.remove(price)
		packs[index] = -1
		_runner.note_buy("pack:", MerchantPacks.id_of(kind), price)
		return contents

	## Keeps one card of an opened pack. The pack's gold was paid in open_pack.
	func keep_from_pack(card: Card, staff_slot: int) -> void:
		if card is TileCard:
			_runner.note_buy("", card.id, 0)
			DeckManager.gain_card(card as TileCard, DeckManager.Source.PACK)
		elif card is StaffCard:
			var seated := StaffManager.add_staff(card as StaffCard)
			if staff_slot >= 0 and seated >= 0 and staff_slot != seated:
				StaffManager.move_staff(seated, staff_slot)
			_runner.note_buy("staff:", card.id, 0)

	func buy_card(index: int) -> bool:
		var card := cards[index]
		if card == null or not EconomyManager.can_afford(price_of(card)):
			return false
		var price := price_of(card)
		EconomyManager.remove(price)
		cards[index] = null
		_runner.note_buy("", card.id, price)
		DeckManager.gain_card(card, DeckManager.Source.MERCHANT)
		return true

	## Removal service: pays and takes a deck card out of the run, as on the Merchant panel.
	func remove_deck_card(card: TileCard) -> bool:
		var price := DeckManager.removal_price()
		if not DeckManager.buy_removal(card):
			return false
		_runner.note_removal(card.id, price)
		return true

	## Seats the new staff member in the first free slot, as the shop does, then moves it.
	func buy_staff(index: int, slot: int) -> bool:
		var member := staff[index]
		if member == null or not member.get_purchase_block_reason().is_empty():
			return false
		var price := price_of(member)
		if not EconomyManager.can_afford(price):
			return false
		EconomyManager.remove(price)
		staff[index] = null
		var seated := StaffManager.add_staff(member)
		if slot >= 0 and slot != seated:
			StaffManager.move_staff(seated, slot)
		_runner.note_buy("staff:", member.id, price)
		return true

	func buy_condiment(index: int) -> bool:
		var condiment := condiments[index]
		if condiment == null or not CondimentManager.can_add():
			return false
		var price := price_of(condiment)
		if not EconomyManager.can_afford(price):
			return false
		EconomyManager.remove(price)
		condiments[index] = null
		CondimentManager.add_condiment(condiment)
		_runner.note_buy("condiment:", condiment.id, price)
		return true

	func bin_it_price() -> int:
		return CondimentManager.bin_it_price(bin_its_bought)

	## Bin It is always on the shelf and never sells out.
	func buy_bin_it() -> bool:
		var price := bin_it_price()
		if not EconomyManager.can_afford(price):
			return false
		EconomyManager.remove(price)
		bin_its_bought += 1
		CondimentManager.add_bin_it(1)
		_runner.note_buy("bin_it:", "bin_it", price)
		return true

	## Gold the next reroll costs. 0 while a free reroll is left.
	func next_reroll_cost() -> int:
		return 0 if free_rerolls > 0 else reroll_cost

	func reroll() -> bool:
		if free_rerolls > 0:
			free_rerolls -= 1
		else:
			if not EconomyManager.can_afford(reroll_cost):
				return false
			EconomyManager.remove(reroll_cost)
			reroll_cost += Difficulty.get_merchant_reroll_cost_step(GameManager.selected_difficulty)
		_reroll_count += 1
		_roll_stock()
		_runner.note_merchant_reroll()
		return true


var map: HexTileMap
var sim: RefCounted
## The bot's hand: DeckManager draws it, as for a player.
var hand: Array[TileCard]:
	get:
		return DeckManager.hand
var power_mode := false
## --extra-hours: probe the Hours a day would skip once its goal is met.
var extra_hours := false
var use_condiments := true
var policy: RefCounted
## Step-by-step log for hunting a stuck or runaway run.
var trace_enabled := false

var _chef_ids: Array[String] = []
var _run_count := DEFAULT_RUN_COUNT
var _only_seed := ""
var _repeat := 1
## Difficulty level as shown in game (1-based). Difficulty.Level is this minus 1.
var _difficulty := 1
var _fuzz := false
var _check_sim := false
## --ledger: record every score event of each real Hour (see HourLedger).
var _ledger := false
## --after-goal: keep playing the Hours after a Day's goal is met, through this Day (0 = stop at once).
var _after_goal_days := 0
## True on a Day where the bot keeps playing after the goal. Set when the Day starts.
var _play_on_today := false
## --bot: who plays. "human" is the careful bot, the rest are NovicePolicy profiles.
var _bot := "human"
## --skill and --learning override a NovicePolicy profile. Negative keeps the profile's value.
var _skill := -1.0
var _learning := -1.0
var _verbose := false
var _report_path := REPORT_PATH
var _cases: Array[Dictionary] = []
var _failed := 0

## True while --extra-hours plays out the Hours after the goal. Everything is rolled back after.
var _probing := false
var _run_over := false
var _won := false
## Actions and day results for the run in progress. Becomes the report's details.
var _log: Dictionary = {}
var _day: Dictionary = {}
var _run_script_errors: Array[String] = []
var _pending_turn_script_errors: Array[String] = []


func _enter_tree() -> void:
	SCRIPT_ERROR_TRACKER.ensure_logger()
	GameManager.skip_presentation = true
	GameManager.playtest_real_day_flow = true


func _ready() -> void:
	_parse_args()
	GameManager.playtest_play_full_day = power_mode
	print("[playtest] chefs=%s runs=%d seed=%s difficulty=%d mode=%s condiments=%s extra_hours=%s" % [
		",".join(_chef_ids),
		_run_count,
		_only_seed if not _only_seed.is_empty() else "-",
		_difficulty,
		"fuzz" if _fuzz else ("power" if power_mode else "normal"),
		"on" if use_condiments else "off",
		"on" if extra_hours else "off",
	])
	map = HEX_MAP_SCENE.instantiate() as HexTileMap
	add_child(map)
	sim = PLAYTEST_SIM.new(map)
	sim.check_purity = _check_sim
	if trace_enabled:
		sim.trace = trace
	EventBus.game_ended.connect(_on_game_ended)
	EventBus.meal_fired.connect(_on_meal_fired)
	EventBus.station_choice_requested.connect(_on_station_choice_requested)
	await get_tree().process_frame
	await _run_all()
	_write_report()
	get_tree().quit(1 if _failed > 0 else 0)


## --staff: seats the listed Techniques from the left, up to the seat count (a test hook).
func _seat_forced_staff() -> void:
	for index in mini(_forced_staff.size(), StaffManager.SLOT_COUNT):
		StaffManager.add_staff_to_slot(StaffCatalog.get_by_id(_forced_staff[index]), index)


## --events: replaces the Day 3, 6 and 9 events, in order (a test hook; legality is not checked).
func _force_event_schedule() -> void:
	if _forced_events.is_empty():
		return
	for index in mini(_forced_events.size(), EventManager.scheduled_events.size()):
		EventManager.scheduled_events[index] = _forced_events[index] as EventManager.Type
	EventBus.event_schedule_changed.emit()


func _parse_args() -> void:
	var requested_chef := ""
	for arg: String in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1).strip_edges() if "=" in arg else ""
		if arg.begins_with("--chef="):
			requested_chef = value.to_lower()
		elif arg.begins_with("--runs="):
			_run_count = maxi(1, int(value))
		elif arg.begins_with("--seed="):
			_only_seed = value
		elif arg.begins_with("--repeat="):
			_repeat = maxi(1, int(value))
		elif arg.begins_with("--difficulty="):
			_difficulty = clampi(int(value), 1, Difficulty.Level.size())
		elif arg.begins_with("--out="):
			_report_path = value
		elif arg == "--power":
			power_mode = true
		elif arg == "--extra-hours":
			extra_hours = true
		elif arg == "--fuzz":
			_fuzz = true
		elif arg == "--no-condiments":
			use_condiments = false
		elif arg == "--no-overplay":
			TileCard.overplay_enabled = false
		elif arg == "--check-sim":
			_check_sim = true
		elif arg == "--ledger":
			_ledger = true
		elif arg.begins_with("--after-goal="):
			# stop | continue | continue:<last Day to keep playing on>
			var rule := value.to_lower()
			if rule == "stop":
				_after_goal_days = 0
			elif rule == "continue":
				_after_goal_days = ScoreProgression.RUN_LENGTH_ROUNDS
			elif rule.begins_with("continue:"):
				_after_goal_days = maxi(0, int(rule.get_slice(":", 1)))
			else:
				push_error("PlaytestRunner: --after-goal is stop, continue or continue:<Day>")
		elif arg.begins_with("--bot="):
			_bot = value.to_lower()
			if not BOTS.has(_bot):
				push_error("PlaytestRunner: unknown bot %s (%s)" % [_bot, ", ".join(BOTS)])
				_bot = "human"
		elif arg.begins_with("--skill="):
			_skill = clampf(float(value), 0.0, 1.0)
		elif arg.begins_with("--learning="):
			_learning = maxf(0.0, float(value))
		elif arg.begins_with("--events="):
			_forced_events.clear()
			for entry: String in value.split(",", false):
				var key := entry.strip_edges().to_upper()
				if EventManager.Type.has(key):
					_forced_events.append(int(EventManager.Type[key]))
				else:
					push_error("PlaytestRunner: unknown event %s (%s)" % [entry, ", ".join(EventManager.Type.keys())])
		elif arg.begins_with("--staff="):
			_forced_staff.clear()
			for entry: String in value.split(",", false):
				var staff_id := entry.strip_edges().to_lower()
				if StaffCatalog.get_by_id(staff_id) == null:
					push_error("PlaytestRunner: unknown Technique %s" % staff_id)
				else:
					_forced_staff.append(staff_id)
		elif arg == "--verbose":
			_verbose = true
		elif arg == "--trace":
			trace_enabled = true
			_verbose = true
		else:
			push_error("PlaytestRunner: unknown argument %s" % arg)
	for chef: ChefDefinition in ChefRegistry.get_all_chefs():
		if requested_chef.is_empty() or chef.id == requested_chef:
			_chef_ids.append(chef.id)
	if _chef_ids.is_empty():
		push_error("PlaytestRunner: unknown chef %s" % requested_chef)
		for chef: ChefDefinition in ChefRegistry.get_all_chefs():
			_chef_ids.append(chef.id)
	# Fuzz keeps playing through all nine days, so it never stops on a missed goal.
	if _fuzz:
		power_mode = true
	# Power days already play every Hour.
	if power_mode:
		extra_hours = false


func _run_all() -> void:
	var suite := "fuzz" if _fuzz else ("power" if power_mode else "run")
	if not _only_seed.is_empty():
		for chef_id: String in _chef_ids:
			for repeat_index in _repeat:
				await _run_one(suite, chef_id, _only_seed, repeat_index)
		_print_summary(suite)
		return
	if suite == "run":
		_run_starter_fairness()
	for index in _run_count:
		# Seeds are shared by every chef so chef results compare on the same offers.
		var seed_text := "%s%03d" % ["FZ" if _fuzz else "RUN", index]
		for chef_id: String in _chef_ids:
			await _run_one(suite, chef_id, seed_text, 0)
	_print_summary(suite)


#region Starter deck

## Every chef's starting deck has the expected size, only cards the chef can see (named kit cards
## excepted), the Station kits it names, and every Meal it deals can be completed from its own cards.
func _run_starter_fairness() -> void:
	for chef_id: String in _chef_ids:
		var chef := ChefRegistry.get_chef_by_id(chef_id)
		GameManager.selected_chef = chef
		GameManager.selected_difficulty = Difficulty.Level.LEVEL_1
		GameManager.bind_chef()
		for index in STARTER_SEED_COUNT:
			var seed_text := "ST%s%03d" % [chef_id.substr(0, 3).to_upper(), index]
			RunRng.begin_new_run(seed_text)
			var ids: Array[String] = []
			var reasons: Array[String] = []
			var deck := _build_starting_deck()
			var cards: Array[TileCard] = deck["cards"]
			var stations: Array[String] = deck["stations"]
			var expected := ChefRegistry.get_expected_deck_size(chef, stations)
			if cards.size() != expected:
				reasons.append("expected %d cards, got %d" % [expected, cards.size()])
			for card: TileCard in cards:
				ids.append(card.id)
				if not GameManager.chef.allows_card(card) and not _is_named_in_deck(chef, stations, card.id):
					reasons.append("%s is hidden from this chef" % card.id)
			if chef.has_station_deck() and stations.size() != chef.deck_stations.size():
				reasons.append("expected %d Station kits, got %d" % [chef.deck_stations.size(), stations.size()])
			for card: TileCard in cards:
				var meal := card as MealCard
				if meal != null and not _deck_can_complete(meal, cards):
					reasons.append("%s can't be completed from the starting deck" % meal.id)
			_record("starter_fairness", chef_id, seed_text, reasons, {"deck": ids, "stations": stations})


## A card the chef's kits or swaps name directly (a named card skips the chef's filter).
func _is_named_in_deck(chef: ChefDefinition, stations: Array[String], card_id: String) -> bool:
	for swap: String in chef.kit_swaps:
		if swap.ends_with("=%s" % card_id):
			return true
	for station_id: String in stations:
		var kit := ChefRegistry.get_station_kit(station_id)
		if kit != null and card_id in kit.cards:
			return true
	return false


## True when the deck's non-Meal cards cover the Meal's named cards and kind counts.
func _deck_can_complete(meal: MealCard, cards: Array[TileCard]) -> bool:
	var spare: Array[TileCard] = []
	for card: TileCard in cards:
		if card.type != TileCard.TileCardType.MEAL:
			spare.append(card)
	for required_id: String in meal.recipe_required_card_ids:
		var found := -1
		for i in spare.size():
			if spare[i].id == required_id:
				found = i
				break
		if found < 0:
			return false
		spare.remove_at(found)
	var kinds := meal.get_recipe_kind_counts()
	for tag: StringName in kinds:
		var need := int(kinds[tag])
		for i in range(spare.size() - 1, -1, -1):
			if need <= 0:
				break
			if TileCard.matches_kind_filter(spare[i], tag):
				spare.remove_at(i)
				need -= 1
		if need > 0:
			return false
	return true


## Same stream as Hand.build_starting_hand, so a seed deals the deck a player would see.
func _build_starting_deck() -> Dictionary:
	var chef := GameManager.selected_chef
	var stream_name := "starting_deck:%s" % chef.id
	# Lambdas capture by value, so the deck comes back as the stream's return value.
	var built: Dictionary = RunRng.using_fresh_stream(stream_name, func() -> Dictionary:
		return ChefRegistry.build_starting_deck(chef)
	)
	var cards: Array[TileCard] = []
	cards.assign(built["cards"])
	var stations: Array[String] = []
	stations.assign(built["stations"])
	return {"cards": cards, "stations": stations}

#endregion

#region Run driver

func _run_one(suite: String, chef_id: String, seed_text: String, repeat_index: int) -> void:
	var started_msec := Time.get_ticks_msec()
	var sims_before: int = sim.simulations_run
	sim.resolve_msec = 0.0
	sim.evaluate_msec = 0.0
	sim.slowest_resolve_msec = 0.0
	if _fuzz:
		policy = CHAOS_POLICY.new()
	elif _bot == "human":
		policy = HUMAN_POLICY.new()
	else:
		policy = NOVICE_POLICY.new()
		policy.configure(_bot, _skill, _learning)
	policy.runner = self
	_begin_run(chef_id, seed_text)
	policy.on_run_started()

	var hours := 0
	var day_round := -1
	while not _run_over and hours < MAX_HOURS_PER_RUN:
		# Lets queue_free'd card UI go. A headless Hour can finish without a frame passing.
		await get_tree().process_frame
		trace("day %d step %s remaining %d score %d/%d hand %d gold %d" % [
			GameManager.current_round,
			RoundFlow.Step.find_key(RoundFlow.get_step()),
			GameManager.remaining_turns,
			GameManager.total_round_score,
			GameManager.required_score,
			hand.size(),
			EconomyManager.amount,
		])
		match RoundFlow.get_step():
			RoundFlow.Step.IDLE:
				if day_round != GameManager.current_round:
					day_round = GameManager.current_round
					await _start_day()
				await _play_hour()
				hours += 1
			RoundFlow.Step.SUMMARY:
				if trace_enabled:
					_trace_node_owners()
				_close_day()
				RoundFlow.notify_summary_confirmed()
			RoundFlow.Step.CARD_PICK:
				await _draft(true, RoundFlow.get_transition_card_pick_round(), GameManager.remaining_turns)
				RoundFlow.notify_card_picked()
			RoundFlow.Step.MERCHANT:
				await policy.shop(MerchantVisit.new(self))
				EventBus.merchant_closed.emit()
			RoundFlow.Step.EVENT_REVEAL:
				EventBus.event_reveal_finished.emit()
			RoundFlow.Step.VICTORY:
				_close_day()
				_won = true
				_run_over = true

	var reasons: Array[String] = []
	reasons.append_array(_log["invariants"])
	if not _run_over:
		reasons.append("run did not finish within %d Hours" % MAX_HOURS_PER_RUN)
	if _check_sim:
		reasons.append_array(sim.purity_failures)
		sim.purity_failures.clear()
	var details := _log.duplicate()
	details.erase("invariants")
	details["bot"] = policy.id
	details["bot_profile"] = policy.describe()
	details["won"] = _won
	details["reached_round"] = ScoreProgression.RUN_LENGTH_ROUNDS if _won else GameManager.current_round
	details["gold"] = EconomyManager.amount
	details["staff"] = StaffManager.owned_ids()
	details["difficulty"] = _difficulty
	details["after_goal_days"] = _after_goal_days
	details["power"] = power_mode
	details["station_summary"] = _station_summary(details.get("days", []))
	details["meals_served"] = _meals_served(details.get("meal_fires", {}))
	details["extra_hours"] = extra_hours
	details["playtest_condiments"] = use_condiments
	details["overplay"] = TileCard.overplay_enabled
	details["repeat_index"] = repeat_index
	details["sims"] = sim.simulations_run - sims_before
	details["sim_seconds"] = snappedf(sim.evaluate_msec / 1000.0, 0.1)
	details["sim_resolve_seconds"] = snappedf(sim.resolve_msec / 1000.0, 0.1)
	details["slowest_sim_ms"] = roundi(sim.slowest_resolve_msec)
	details["seconds"] = snappedf((Time.get_ticks_msec() - started_msec) / 1000.0, 0.1)
	_record(suite, chef_id, seed_text, reasons, details)


func _begin_run(chef_id: String, seed_text: String) -> void:
	_run_script_errors.clear()
	_pending_turn_script_errors.clear()
	SCRIPT_ERROR_TRACKER.mark()
	GameManager.selected_chef = ChefRegistry.get_chef_by_id(chef_id)
	GameManager.selected_difficulty = (_difficulty - 1) as Difficulty.Level
	RunRng.begin_new_run(seed_text)
	GameManager.reset_for_new_run()
	_force_event_schedule()
	_clear_board()
	map.generate_terrain()
	_run_over = false
	_won = false
	_day = {}
	_log = {
		"picks": [],
		"buys": [],
		"sells": [],
		"plays": 0,
		"play_log": [],
		# Hours the bot ended with plays left (End Hour).
		"passes": 0,
		# "round" of each card pick skipped ("reward3" for an end-of-Day pick).
		"skips": [],
		# "round:id@price" for each card the removal service took out.
		"removals": [],
		"merges": [],
		"replaces": [],
		# Same replacements as "replaces" with the card kinds and the Hour, for the analysis scripts.
		"replace_detail": [],
		# "round:id|id|id>chosen" for every card offer, rerolled ones included ("rerolled" if none taken).
		"offers": [],
		"hour_ledger": [],
		# One record per Level 3 or 6 station pick: station, level, every option and what was taken.
		"station_picks": [],
		# Station type choices (two setups met, or a switch offer): day:segment:offered>chosen.
		"type_choices": [],
		"rerolls": 0,
		# "round@price" for each card-pick reroll paid with Gold.
		"paid_rerolls": [],
		"merchant_rerolls": 0,
		"drinks": [],
		"perks": [],
		# Meal id -> [times served, times Failed], real Hours only.
		"meal_fires": {},
		"staff_moves": 0,
		"days": [],
		"invariants": [],
	}
	# DeckManager was reset with the run, so this turn signal draws nothing.
	EventBus.turn_started.emit()
	var deck := _build_starting_deck()
	DeckManager.start_run(deck["cards"], deck["stations"])
	var deck_ids: Array[String] = []
	for card: TileCard in DeckManager.all_cards():
		deck_ids.append(String(card.id))
	_log["starting_deck"] = deck_ids
	_log["kitchen"] = deck["stations"]
	_seat_forced_staff()


func _clear_board() -> void:
	for hex: Hex in map.map_data.values():
		if hex.active_tile_card != null:
			hex.remove_tile_card()
	map.reset_hour_results()


func _start_day() -> void:
	_day = {
		"round": GameManager.current_round,
		"goal": GameManager.required_score,
		"event": EventManager.get_active_event_name(),
		"event_text": EventManager.get_event_description(EventManager.active_event),
		"hours": 0,
		"leftover_hours": 0,
	}
	if power_mode:
		# The goal above is kept for the report. Zero lets every Hour of the day play out.
		GameManager.required_score = 0
	# A player who plays on after the goal keeps every Hour of the Day and gives up the early-finish gold.
	_play_on_today = _after_goal_days > 0 and int(_day["round"]) <= _after_goal_days
	_day["continued"] = _play_on_today
	GameManager.playtest_play_full_day = power_mode or _play_on_today
	await policy.on_day_started()


func _play_hour() -> void:
	var goal_met_before := GameManager.total_round_score >= GameManager.required_score
	await _play_hand()
	trace("before resolve")
	await policy.before_resolve()
	if extra_hours and not goal_met_before and not _play_on_today:
		await _probe_extra_hours()
	trace("resolving Hour")
	_day["hours"] = int(_day["hours"]) + 1
	if goal_met_before:
		_day["leftover_hours"] = int(_day["leftover_hours"]) + 1
	var score_before := GameManager.total_round_score
	var ledger_day := int(_day["round"])
	var ledger_hour := int(_day["hours"])
	if _ledger:
		HourLedger.begin_hour()
	await _resolve_turn()
	if _ledger:
		(_log["hour_ledger"] as Array).append({
			"day": ledger_day,
			"hour": ledger_hour,
			"score": GameManager.total_round_score - score_before,
			"events": HourLedger.end_hour(),
		})
	for reason: String in _collect_invariant_failures(score_before):
		_note_invariant(reason)


## Plays from hand until the Hour ends: after DeckManager.PLAYS_PER_HOUR plays, an empty hand,
## or the bot ending the Hour early.
func _play_hand() -> void:
	if hand.is_empty():
		_note_invariant("empty hand at the start of an Hour")
	var actions := 0
	while not DeckManager.is_hour_finished():
		if actions >= MAX_ACTIONS_PER_HOUR:
			_note_invariant("Hour needed more than %d hand actions" % MAX_ACTIONS_PER_HOUR)
			break
		trace("choosing hand action")
		var action: Dictionary = await policy.choose_hand_action(hand)
		trace("hand action %s %s" % [action.get("card").id if action.get("card") else "?", "end" if action.get("end", false) else str(action.get("hex").coordinates if action.get("hex") else "")])
		actions += 1
		if not _apply_hand_action(action):
			_log["passes"] = int(_log["passes"]) + 1
			break


## --extra-hours. Called just before an Hour resolves. If that Hour meets the goal with Hours to
## spare, plays the rest of the day as --power would (bot plays, card picks, condiments), records
## each Hour's score, then rolls the run, hand, log and bot back so the real day ends as usual.
## The day's last Hour is a what-if, since resolving it for real would end the day.
func _probe_extra_hours() -> void:
	if GameManager.remaining_turns <= 1:
		return
	var preview: Dictionary = await sim.evaluate(func() -> void: pass)
	if GameManager.total_round_score + int(preview["score"]) < GameManager.required_score:
		return
	if PROBE_SKIPPED_EVENTS.has(EventManager.active_event):
		_day["extra_hours_skipped"] = EventManager.get_active_event_name()
		return

	var events_before := JSON.stringify(EventManager.capture_run_state(), "", true)
	var fingerprint_before: String = sim.fingerprint() if _check_sim else ""
	var saved_state: Dictionary = sim.snapshot()
	var saved_log: Dictionary = _log.duplicate(true)
	var saved_day: Dictionary = _day.duplicate(true)
	var saved_policy: Dictionary = policy.capture_state()
	_probing = true
	GameManager.playtest_play_full_day = true

	var scores: Array[int] = []
	var score_before := GameManager.total_round_score
	await _resolve_turn()
	for reason: String in _collect_invariant_failures(score_before):
		_note_invariant(reason)
	var score_at_goal := GameManager.total_round_score
	while GameManager.remaining_turns >= 1 and not RoundFlow.is_transitioning() and not _run_over:
		await _play_hand()
		await policy.before_resolve()
		if GameManager.remaining_turns <= 1:
			var last: Dictionary = await sim.evaluate(func() -> void: pass)
			scores.append(int(last["score"]))
			break
		score_before = GameManager.total_round_score
		await _resolve_turn()
		for reason: String in _collect_invariant_failures(score_before):
			_note_invariant(reason)
		scores.append(GameManager.total_round_score - score_before)

	var probe_invariants: Array = (_log["invariants"] as Array).slice((saved_log["invariants"] as Array).size())
	GameManager.playtest_play_full_day = power_mode or _play_on_today
	sim.restore(saved_state)
	_log = saved_log
	_day = saved_day
	policy.restore_state(saved_policy)
	_probing = false
	# Let the rolled-back cards' UI free before the real Hour.
	await get_tree().process_frame

	for reason: String in probe_invariants:
		# Drop the "day N: " prefix _note_invariant adds, since it adds it again.
		_note_invariant("extra Hours: %s" % reason.substr(reason.find(": ") + 2))
	if JSON.stringify(EventManager.capture_run_state(), "", true) != events_before:
		_note_invariant("extra Hours probe changed EventManager state")
	if _check_sim:
		var fingerprint_after: String = sim.fingerprint()
		if fingerprint_after != fingerprint_before:
			_note_invariant("extra Hours probe: %s" % sim.describe_difference(fingerprint_before, fingerprint_after))
	var extra_total := 0
	for score in scores:
		extra_total += score
	_day["extra_hour_scores"] = scores
	_day["full_day_score"] = score_at_goal + extra_total


## Plays the chosen card. False when the bot ends the Hour instead (or had nothing legal).
func _apply_hand_action(action: Dictionary) -> bool:
	if bool(action.get("end", false)):
		return false
	# The Discard button: a new hand of the same size, no play used.
	if bool(action.get("discard", false)):
		if not DeckManager.discard_hand():
			_note_invariant("bot discarded with no discard left")
			return false
		_log["discards"] = int(_log.get("discards", 0)) + 1
		return true
	var card: TileCard = action.get("card")
	if card == null or not hand.has(card):
		_note_invariant("bot chose a card that is not in hand")
		return false
	var hex: Hex = action.get("hex")
	if hex == null or not card.can_play_on(hex):
		_note_invariant("bot chose an illegal spot for %s" % card.id)
		var legal := legal_hexes(card)
		if legal.is_empty():
			return false
		hex = legal[0]
	match card.get_overplay(hex):
		TileCard.Overplay.MERGE:
			_log["merges"].append("%d:%s>%d" % [GameManager.current_round, card.id, hex.active_tile_card.star_level + 1])
		TileCard.Overplay.REPLACE:
			var old_card := hex.active_tile_card
			_log["replaces"].append("%d:%s>%s" % [GameManager.current_round, old_card.id, card.id])
			(_log["replace_detail"] as Array).append({
				"day": GameManager.current_round,
				"hour": int(_day.get("hours", 0)) + 1,
				"old": old_card.id,
				"old_kind": old_card.get_card_kind_label(),
				"old_stars": old_card.star_level,
				"new": card.id,
				"new_kind": card.get_card_kind_label(),
			})
	# "day:hour:card id@station row" for every play (merges marked +), to see where cards go now
	# that one Station cooks per Hour.
	(_log["play_log"] as Array).append("%d:%d:%s@%d%s" % [
		GameManager.current_round, int(_day.get("hours", 0)) + 1, card.id,
		map.get_segment_index(hex.coordinates), "+" if card.get_overplay(hex) == TileCard.Overplay.MERGE else "",
	])
	DeckManager.play(card)
	card.play_on(hex)
	StationManager.evaluate_station_types()
	_log["plays"] = int(_log["plays"]) + 1
	return true


func _draft(is_reward: bool, round_number: int, first_remaining_turns: int) -> void:
	var reroll_index := 0
	while true:
		# The panel rolls its first offer before the Hour is used up and each reroll after.
		var remaining := first_remaining_turns if reroll_index == 0 else GameManager.remaining_turns
		var offer := CardSelectionUI.draw_offer(round_number, remaining, is_reward, reroll_index)
		if offer.is_empty():
			return
		var choice: int = await policy.choose_offer(offer, is_reward)
		var offered_ids: Array[String] = []
		for offered: TileCard in offer:
			offered_ids.append(String(offered.id))
		var offer_text := "%s%d:%s" % ["reward" if is_reward else "", round_number, "|".join(offered_ids)]
		if choice == SKIP_PICK:
			(_log["offers"] as Array).append(offer_text + ">skipped")
			(_log["skips"] as Array).append("%s%d" % ["reward" if is_reward else "", round_number])
			return
		var reroll_cost := EconomyManager.get_reroll_cost()
		if choice < 0 and EconomyManager.use_reroll():
			reroll_index += 1
			_log["rerolls"] = int(_log["rerolls"]) + 1
			if reroll_cost > 0:
				(_log["paid_rerolls"] as Array).append("%d@%d" % [round_number, reroll_cost])
			(_log["offers"] as Array).append(offer_text + ">rerolled")
			continue
		var card := offer[clampi(choice, 0, offer.size() - 1)]
		(_log["offers"] as Array).append("%s>%s" % [offer_text, card.id])
		_log["picks"].append("%s%d:%s" % ["reward" if is_reward else "", round_number, card.id])
		DeckManager.gain_card(card, DeckManager.Source.PICK)
		return


func _resolve_turn() -> void:
	EventBus.turn_ended.emit()
	while GameManager.is_processing_turn:
		await get_tree().process_frame
	_pending_turn_script_errors = SCRIPT_ERROR_TRACKER.collect_new()
	for script_err: String in _pending_turn_script_errors:
		_run_script_errors.append(script_err)
		print("[playtest]   SCRIPT %s" % script_err)


func _close_day() -> void:
	if _day.is_empty():
		return
	var score := GameManager.total_round_score
	_day["score"] = score
	_day["cleared"] = score >= int(_day["goal"])
	_day["gold"] = EconomyManager.amount
	# Gold for the Hours left unused when the goal was met (0 on a day that used every Hour).
	if bool(_day["cleared"]) and not power_mode:
		_day["early_gold"] = int(EconomyManager.last_speed_reward.get("early_gold", 0))
		_day["meal_gold"] = int(EconomyManager.last_speed_reward.get("meal_gold", 0))
	var stations: Array = []
	for segment_index in map.get_segment_count():
		var station_type := StationManager.get_station_type(segment_index)
		stations.append({
			"type": station_type.id if station_type != null else "",
			"level": StationManager.get_level(segment_index),
			# Index of the Level 3 and Level 6 perk this station holds, -1 when none yet.
			"choice": StationManager.get_choice(segment_index),
			"capstone": StationManager.get_capstone_choice(segment_index),
		})
	_day["stations"] = stations
	# Techniques seated at the Day's end, by slot ("" for an empty slot).
	var seated: Array[String] = []
	for slot in StaffManager.SLOT_COUNT:
		var staff: StaffCard = StaffManager.get_staff(slot)
		seated.append(String(staff.id) if staff != null else "")
	_day["staff"] = seated
	_log["days"].append(_day)
	if _verbose:
		print("[playtest]   day %d %d/%d hours=%d leftover=%d gold=%d%s" % [
			int(_day["round"]),
			score,
			int(_day["goal"]),
			int(_day["hours"]),
			int(_day["leftover_hours"]),
			EconomyManager.amount,
			(" full_day=%d" % int(_day["full_day_score"])) if _day.has("full_day_score") else "",
		])
	_day = {}


## Counts real Meal fires. What-if Hours are skipped. The extra-hours probe restores _log after.
func _on_meal_fired(meal: MealCard, served: bool) -> void:
	if sim.is_simulating or meal == null:
		return
	var fires: Dictionary = _log["meal_fires"]
	var counts: Array = fires.get(meal.id, [0, 0])
	counts[0 if served else 1] = int(counts[0 if served else 1]) + 1
	fires[meal.id] = counts


func _on_game_ended() -> void:
	if sim.is_simulating:
		return
	_close_day()
	_run_over = true


func _on_station_choice_requested(segment_index: int) -> void:
	if StationManager.is_type_choice_pending(segment_index):
		_answer_type_choice(segment_index)
		return
	# Read the pick before it resolves: which station, which level, what was on offer and on the board.
	# A chef who takes every pick only closes the announcement. There is nothing to choose or log.
	if GameManager.chef.takes_every_station_pick():
		StationManager.resolve_choice(segment_index, 0)
		return
	var level := StationManager.get_pending_choice_level(segment_index)
	var station_id := StationManager.get_station_type_id(segment_index)
	var options := StationManager.get_choice_options(segment_index)
	var seated: Array[String] = []
	for hex: Hex in map.get_hexes_in_segment(segment_index):
		if hex.active_tile_card != null:
			seated.append(String(hex.active_tile_card.id))
	var option_texts: Array[String] = []
	var matching: Array[int] = []
	for perk: StationPerk in options:
		option_texts.append(perk.description)
		var count := 0
		for hex: Hex in map.get_hexes_in_segment(segment_index):
			if perk.matches(hex.active_tile_card):
				count += 1
		matching.append(count)
	var choice: int = policy.choose_station_perk(segment_index) if policy != null else 0
	StationManager.resolve_choice(segment_index, choice)
	if not sim.is_simulating:
		_log["perks"].append("%d:%d:%d" % [GameManager.current_round, segment_index, choice])
		(_log["station_picks"] as Array).append({
			"day": GameManager.current_round,
			"hour": int(_day.get("hours", 0)) + 1,
			"segment": segment_index,
			"station": station_id,
			"level": level,
			"options": option_texts,
			# Cards on the station each option applies to when it was offered.
			"matching": matching,
			"chosen": choice,
			"cards": seated,
		})


## Type choice: the bot keeps the current type, or takes the first one offered (untuned).
func _answer_type_choice(segment_index: int) -> void:
	var offered: Array[String] = []
	for station_type: StationType in StationManager.get_type_options(segment_index):
		offered.append(station_type.id)
	var choice: int = policy.choose_station_type(segment_index) if policy != null else 0
	StationManager.resolve_type_choice(segment_index, choice)
	if not sim.is_simulating:
		(_log["type_choices"] as Array).append("%d:%d:%s>%d" % [
			GameManager.current_round, segment_index, "|".join(offered), choice,
		])

#endregion

## Largest groups of nodes by parent and class, to find nodes that pile up over a run.
func _trace_node_owners() -> void:
	var counts: Dictionary = {}
	var stack: Array[Node] = [get_tree().root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child: Node in node.get_children():
			stack.append(child)
			var key := "%s > %s" % [node.name, child.get_class()]
			counts[key] = int(counts.get(key, 0)) + 1
	var keys := counts.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return counts[a] > counts[b])
	for key: String in keys.slice(0, 8):
		print("[trace]   nodes %s x%d" % [key, counts[key]])

#region Helpers for policies

func trace(message: String) -> void:
	if trace_enabled:
		print("[trace] %s mem=%dMB objects=%d resources=%d nodes=%d orphans=%d" % [
			message,
			OS.get_static_memory_usage() / 1048576,
			Performance.get_monitor(Performance.OBJECT_COUNT),
			Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		])


## A policy's hand discard taken to look for cards its Meal plans lack (details.search_discards).
func note_search_discard() -> void:
	_log["search_discards"] = int(_log.get("search_discards", 0)) + 1


func legal_hexes(card: TileCard) -> Array[Hex]:
	var hexes: Array[Hex] = []
	for hex: Hex in map.get_hexes_in_trigger_order():
		if card.can_play_on(hex):
			hexes.append(hex)
	return hexes


## True while a regular spot is open.
func board_has_room() -> bool:
	for hex: Hex in map.get_hexes_in_trigger_order():
		if hex.active_tile_card == null and not hex.is_placement_blocked() and not map.is_meal_slot(hex.coordinates):
			return true
	return false


## slot may be CondimentManager.BIN_IT_SLOT (Bin It).
func drink_condiment(slot: int, hex: Hex = null, hex_b: Hex = null) -> bool:
	var condiment: Condiment = CondimentManager.get_slot(slot)
	if condiment == null or not CondimentManager.headless_use_slot(slot, hex, hex_b):
		return false
	_log["drinks"].append("%d:%s" % [GameManager.current_round, condiment.id])
	return true


func move_staff(from_slot: int, to_slot: int) -> bool:
	if not StaffManager.move_staff(from_slot, to_slot):
		return false
	_log["staff_moves"] = int(_log["staff_moves"]) + 1
	return true


func sell_staff(slot: int) -> bool:
	var staff := StaffManager.get_staff(slot)
	if staff == null or StaffManager.sell_staff(slot) < 0:
		return false
	_log["sells"].append("%d:staff:%s" % [GameManager.current_round, staff.id])
	return true


func note_buy(kind: String, item_id: String, price: int) -> void:
	_log["buys"].append("%d:%s%s@%d" % [GameManager.current_round, kind, item_id, price])


func note_removal(card_id: String, price: int) -> void:
	(_log["removals"] as Array).append("%d:%s@%d" % [GameManager.current_round, card_id, price])


func note_merchant_reroll() -> void:
	_log["merchant_rerolls"] = int(_log["merchant_rerolls"]) + 1

#endregion

#region Invariants

func _note_invariant(reason: String) -> void:
	_log["invariants"].append("day %d: %s" % [GameManager.current_round, reason])
	print("[playtest]   INVARIANT day %d %s" % [GameManager.current_round, reason])


func _collect_invariant_failures(score_before: int) -> Array[String]:
	var reasons: Array[String] = []
	var storm := map.turn_resolver != null and map.turn_resolver.aborted_retrigger_storm
	if storm:
		reasons.append("retrigger storm aborted at %d activations" % HexTurnResolver.SKIP_PRESENTATION_STORM_LIMIT)
	if EconomyManager.amount < 0:
		reasons.append("gold went negative (%d)" % EconomyManager.amount)
	if GameManager.remaining_turns < 0:
		reasons.append("remaining_turns went negative (%d)" % GameManager.remaining_turns)

	var seen_instances: Dictionary = {}
	var occupied_by_segment: Dictionary = {}
	for hex: Hex in map.get_hexes_in_trigger_order():
		var card := hex.active_tile_card
		if card == null:
			continue
		if card.id.strip_edges().is_empty():
			reasons.append("placed card with empty id at %s" % str(hex.coordinates))
		var instance_id := card.get_instance_id()
		if seen_instances.has(instance_id):
			reasons.append("same card instance on %s and %s" % [str(seen_instances[instance_id]), str(hex.coordinates)])
		else:
			seen_instances[instance_id] = hex.coordinates
		if map.get_hex_for_tile_card(card) != hex:
			reasons.append("get_hex_for_tile_card mismatch for %s" % card.id)
		var segment_index := map.get_segment_index(hex.coordinates)
		if segment_index < 0 or segment_index >= map.get_segment_count():
			reasons.append("hex %s has segment_index %d" % [str(hex.coordinates), segment_index])
		occupied_by_segment[segment_index] = int(occupied_by_segment.get(segment_index, 0)) + 1

	for index in map.get_segment_count():
		if int(occupied_by_segment.get(index, 0)) > map.get_segment_size(index):
			reasons.append("segment %d has more cards than tiles" % index)
		var flavour := map.get_segment_turn_flavour(index)
		var additive := map.get_segment_additive_mult(index)
		var multiplicative := map.get_segment_multiplicative_mult(index)
		if flavour < 0:
			reasons.append("segment %d flavour %d" % [index, flavour])
		if is_nan(additive) or is_inf(additive) or additive < 0.0:
			reasons.append("segment %d additive mult %s" % [index, str(additive)])
		if is_nan(multiplicative) or is_inf(multiplicative) or multiplicative < 0.0:
			reasons.append("segment %d multiplicative mult %s" % [index, str(multiplicative)])

	var expected := GameManager.compute_hour_turn_contribution(map.get_hour_flavour(), map.get_hour_additive_mult())
	var delta := GameManager.total_round_score - score_before
	# A day that just ended has already moved on, so only check Hours inside the day.
	if not storm and not RoundFlow.is_transitioning() and not _run_over and delta != expected:
		reasons.append("Hour score delta %d != Hour rating %d" % [delta, expected])
	for script_err: String in _pending_turn_script_errors:
		reasons.append("script error: %s" % script_err)
	return reasons

#endregion

#region Report

func _record(suite: String, chef_id: String, seed_text: String, reasons: Array[String], details: Dictionary) -> void:
	for script_err: String in SCRIPT_ERROR_TRACKER.collect_new():
		_run_script_errors.append(script_err)
	for script_err: String in _run_script_errors:
		reasons.append("script error: %s" % script_err)
	var passed := reasons.is_empty()
	if not passed:
		_failed += 1
	_cases.append({
		"suite": suite,
		"chef": chef_id,
		"seed": seed_text,
		"passed": passed,
		"reasons": reasons,
		"details": details,
	})
	if suite == "starter_fairness":
		if not passed:
			print("[playtest] FAIL starter_fairness %s %s — %s" % [chef_id, seed_text, ", ".join(reasons)])
		return
	var outcome := "won" if bool(details.get("won", false)) else "lost day %d" % int(details.get("reached_round", 0))
	if details.has("station_summary"):
		outcome += " stations=%s meals=%d" % [
			station_summary_text(details["station_summary"]),
			(details.get("meals_served", {}) as Dictionary).size(),
		]
	if suite != "run":
		outcome = "reached day %d" % int(details.get("reached_round", 0))
	print("[playtest] %s %s/%s %s %s: %s gold=%d %.1fs%s" % [
		"PASS" if passed else "FAIL",
		suite,
		details.get("bot", "-"),
		chef_id,
		seed_text,
		outcome,
		int(details.get("gold", 0)),
		float(details.get("seconds", 0.0)),
		"" if passed else " — %s" % ", ".join(reasons),
	])


## Every Station type a run formed, from its end-of-Day snapshots: best level, first Day it stood at
## the end of a Day, how many Days it stood, and the most rows it held at once.
## {"fish_station": {"best_level": 4, "first_day": 2, "days": 8, "rows": 1}}.
static func _station_summary(days: Array) -> Dictionary:
	var summary: Dictionary = {}
	for day: Dictionary in days:
		var rows_this_day: Dictionary = {}
		for station: Dictionary in day.get("stations", []):
			var type_id := String(station.get("type", ""))
			if type_id.is_empty():
				continue
			rows_this_day[type_id] = int(rows_this_day.get(type_id, 0)) + 1
			var entry: Dictionary = summary.get(type_id, {"best_level": 0, "first_day": int(day["round"]), "days": 0, "rows": 0})
			entry["best_level"] = maxi(int(entry["best_level"]), int(station.get("level", 1)))
			summary[type_id] = entry
		for type_id: String in rows_this_day:
			var entry: Dictionary = summary[type_id]
			entry["days"] = int(entry["days"]) + 1
			entry["rows"] = maxi(int(entry["rows"]), int(rows_this_day[type_id]))
	return summary


## "fish L4 (day 2), bar L2 (day 5)", best level first. "none" when no Station formed.
static func station_summary_text(summary: Dictionary) -> String:
	var parts: Array[String] = []
	var types: Array = summary.keys()
	types.sort_custom(func(a: String, b: String) -> bool:
		return int(summary[a]["best_level"]) > int(summary[b]["best_level"])
	)
	for type_id: String in types:
		var entry: Dictionary = summary[type_id]
		parts.append("%s L%d (day %d%s)" % [
			type_id.trim_suffix("_station"), int(entry["best_level"]), int(entry["first_day"]),
			", %d rows" % int(entry["rows"]) if int(entry["rows"]) > 1 else "",
		])
	return ", ".join(parts) if not parts.is_empty() else "none"


## Meal id -> times served, for Meals served at least once (from meal_fires).
static func _meals_served(meal_fires: Dictionary) -> Dictionary:
	var served: Dictionary = {}
	for meal_id: String in meal_fires:
		var fires: Array = meal_fires[meal_id]
		if not fires.is_empty() and int(fires[0]) > 0:
			served[meal_id] = int(fires[0])
	return served


func _print_summary(suite: String) -> void:
	print("[playtest] --- %s summary by chef ---" % suite)
	for chef_id: String in _chef_ids:
		var runs := 0
		var wins := 0
		var reached_sum := 0
		var gold_sum := 0
		var loss_days: Dictionary = {}
		var day_ratio_sum: Dictionary = {}
		var day_ratio_count: Dictionary = {}
		var leftover_hours := 0
		var day_count := 0
		var seconds := 0.0
		for case_data: Dictionary in _cases:
			if case_data["suite"] != suite or case_data["chef"] != chef_id:
				continue
			var details: Dictionary = case_data["details"]
			runs += 1
			seconds += float(details.get("seconds", 0.0))
			gold_sum += int(details.get("gold", 0))
			var reached := int(details.get("reached_round", 0))
			reached_sum += reached
			if bool(details.get("won", false)):
				wins += 1
			else:
				loss_days[reached] = int(loss_days.get(reached, 0)) + 1
			for day: Dictionary in details.get("days", []):
				var round_number := int(day["round"])
				var goal := maxi(1, int(day["goal"]))
				day_ratio_sum[round_number] = float(day_ratio_sum.get(round_number, 0.0)) + float(day["score"]) / float(goal)
				day_ratio_count[round_number] = int(day_ratio_count.get(round_number, 0)) + 1
				leftover_hours += int(day["leftover_hours"])
				day_count += 1
		if runs <= 0:
			continue
		var ratios: PackedStringArray = []
		for round_number in range(1, ScoreProgression.RUN_LENGTH_ROUNDS + 1):
			if day_ratio_count.has(round_number):
				ratios.append("%.2f" % (float(day_ratio_sum[round_number]) / float(day_ratio_count[round_number])))
			else:
				ratios.append("-")
		# Power and fuzz days have no goal, so a finished run is not a win.
		print("[playtest]   %s  %d/%d %s (%.0f%%)  avg day %.1f  losses %s  gold %.1f  %.0fs/run" % [
			chef_id,
			wins,
			runs,
			"wins" if suite == "run" else "completed",
			100.0 * float(wins) / float(runs),
			float(reached_sum) / float(runs),
			str(loss_days),
			float(gold_sum) / float(runs),
			seconds / float(runs),
		])
		print("[playtest]     score/goal by day [%s]  leftover Hours/day %.2f" % [
			" ".join(ratios),
			float(leftover_hours) / float(maxi(1, day_count)),
		])


func _write_report() -> void:
	var payload := {
		"failed": _failed,
		"passed": _cases.size() - _failed,
		"total": _cases.size(),
		"cases": _cases,
	}
	var file := FileAccess.open(_report_path, FileAccess.WRITE)
	if file == null:
		push_error("PlaytestRunner: could not write %s" % _report_path)
		return
	file.store_string(JSON.stringify(payload, "\t"))
	print("[playtest] wrote %s (%d failed / %d total)" % [ProjectSettings.globalize_path(_report_path), _failed, _cases.size()])

#endregion
