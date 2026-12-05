# Flavour Pass

Godot 4.7 (Forward Plus) roguelike deckbuilder on a hex board. GitHub: MSAkel/Hexbound.

## Running Godot from the command line

`godot` below means the Godot 4.7 executable. If it isn't on PATH, use its full path
(e.g. `"C:\path\to\Godot_v4.7-stable_win64_console.exe"` — use the `_console` build so
output prints to the terminal).

- Re-import assets (after adding/changing assets): `godot --headless --path . --import`
- Boot the game headless for ~10s to catch load/script errors: `godot --headless --path . --quit-after 600`

## Playtest bot

`scripts/debug/playtest_runner.gd` plays seeded runs through the real day flow and writes a JSON report.

```
godot --headless --path . res://scenes/debug/playtest_runner.tscn -- [flags]
```

- `--runs=N` seeds per chef (default 8); `--chef=<id>` one chef (ids in `resources/chefs/*.tres`)
- `--seed=<text>` one seed; `--repeat=N` replays it to check determinism
- `--difficulty=N` difficulty level as shown in game, 1 to 8 (default 1)
- `--power` no day goals, reports raw score per day
- `--extra-hours` real day flow, but when an Hour is about to meet the goal with Hours to spare, the
  bot also plays those Hours out as a what-if (picks, plays, condiments) and rolls everything back.
  Each day gets `extra_hour_scores`, `full_day_score` and `early_gold`, so you can see what finishing
  early gives up with the deck and gold of a real run. Skipped on Blackout days (it rerolls
  part of the board every Hour).
- `--after-goal=stop|continue|continue:<N>` what the bot does once a Day's goal is met with Hours to
  spare: `stop` (default) ends the Day for the early-finish gold, `continue` plays every Hour of every
  Day, `continue:N` plays on through Day N. Each Day records `continued`, and `leftover_hours` counts
  the Hours played after the goal. Use it to compare ending early with playing on over whole runs.
- `--fuzz` random legal actions (plays, End Hour, skipped picks, the removal service); fails on
  invariants and script errors
- `--bot=<name>` who plays: `human` (default, the careful bot) or a player still learning the game:
  `novice` (skill 0.25), `casual` (0.55) or `slip` (0.85), from `novice_policy.gd`. Same what-if eyes as
  `human`, but it misjudges values (noise), does not use merging, replacing, rerolls, the condiment belt
  or staff moves until a random discovery day, and slips now and then (grabs a card, plays one without
  comparing the hand on one of its 3 best-looking spots and never by selling it, walks out of the
  merchant, picks a station perk blind). Skill grows by `--learning` per Day. `--skill=0..1` and `--learning=<per Day>` override the profile. Seeded, so a seed replays the
  same. `details.bot_profile` has the discovery days and the slips taken. All numbers are untuned.
- `--ledger` also log every Flavour, +Mult, xMult and Gold event of each real Hour in
  `details.hour_ledger` (`HourLedger`, `scripts/helpers/hour_ledger.gd`): the card that paid it and its
  scales `[garnish, star, chef, station, queued]`. Replaying the events rebuilds the Hour score exactly.
  Off by default, since it makes reports much larger. It does not change gameplay.
- `--events=<name,name,name>` replaces the Day 3, 6 and 9 events, by `EventManager.Type` name
  (`--events=reverse_service,shift_swap,full_service`). A test hook: legality per Day isn't checked.
  Each Day records `event` and `event_text` (the event's text with today's picks).
- `--staff=<id,id,...>` seats those Techniques (ids in `resources/techniques/`) from the left at the
  start of every run, up to 4. A test hook: the bot may still sell or replace them.
- `--no-condiments`, `--no-overplay`, `--check-sim`, `--verbose`
- `--out=<path>` report path (default `user://playtest_report.json`)

Each run's `details.meal_fires` maps a Meal id to `[times served, times Failed]` from real Hours
(what-if Hours are not counted), so you can see which Meals the bot completes, not just picks.
`details.station_picks` has every Level 3 and 6 station perk pick (station, level, all options, what was
taken) and each Day's `stations` now carry the perk index held. `scripts/debug/analyze_station_picks.py
report.json [--vs=other.json]` reads them, with a second report beside it to compare bots. The `human`
bot values a perk only by flat Flavour or output scale, so behavioural perks tie at zero and it takes
option #0 every time; read its pick rates with that in mind.
Deck fields: `details.starting_deck` (card ids) and `kitchen` (Station kits it was built from),
`passes` (Hours ended with plays left), `skips` (card picks skipped) and `removals` (removal service,
`round:id@price`), `paid_rerolls` (`round@price`). The bot values a pick by playing it on the next
Day (picks go on top of the draw pile),
discounts Merchant cards by how often a shuffled-in card is drawn, skips weak picks once the deck is
18+ cards and removes its weakest cards above that size. All of those numbers are untuned.
`details.station_summary` lists every Station type the run formed (`best_level`, `first_day`, `days`
it stood at a Day's end, most `rows` at once) and `details.meals_served` the Meals served at least once
(id -> serves). Each run's log line prints both (`stations=pastry L5 (day 2, 2 rows) meals=2`), and
`compare_playtest_reports.py` shows Stations per run, different Meals served per run and each Station's
share of runs, average best level and first Day.
One Station cooks per Hour, so the bots value a play by resolving a what-if Hour for the Station the card
sits on (`PlaytestSim.evaluate(change, segment)`, via `HexTileMap.playtest_cooking_override`) and count it once for
every time that Station still cooks (today if it hasn't yet, then once a Day); today's shortfall weighs
`URGENCY_WEIGHT` (4) times. They also value a new Meal's Day-end Gold and build **Meal plans**: a Meal on a Station
(placed, or in hand with a free slot there) plus the cards its recipe still lacks. A plan is worth what that
Station scores with the recipe complete (a what-if Hour) x the chance the missing cards are drawn and played
before it cooks, from the draw pile today and the whole deck on later Days, x the times it then cooks.
A Meal or Ingredient is credited with how much likelier it makes a plan, so the bots set up Stations that
cook later in the Day. Discard: on a weak hand, or to search when a new hand (a few ordinary cards plus the
better odds for the plans) beats the hand's best plays (`details.search_discards`); the novice-family bots
only after their discovery Day. Every plan counts on the same draws, so a new Meal is credited less for each
Meal on the board still short of its recipe, and the novice-family bots credit plans only in proportion to
their skill.
`details.play_log` lists every play as `day:hour:card@station row` (`+` = merge) and each Day records the
Techniques seated at its end (`staff`). All of these numbers are untuned.
`details.replace_detail` lists every replacement (day, Hour, old and new card with kinds, stars lost) and
`details.offers` every card offer as `round:id|id|id>chosen`.

`scripts/debug/analyze_score_ledger.py report.json` reads these: score by source card, how much of the
score xMult adds, the same boards re-scored with Garnish, stars, chef or Station scales taken out, the top
Hours, what the bot replaces and when, and take rate per card when offered. The first four need `--ledger`.

A run takes ~50s per seed per chef. Compare reports with `scripts/debug/compare_playtest_reports.py`
and list picks with `scripts/debug/analyze_pick_report.py`.

After gameplay or balance changes, run at least `--runs=2` and a `--fuzz` pass before calling it done.

## Push checks (CI)

`.github/workflows/checks.yml` runs on every push to `main` and every pull request:
import, boot, a content check (`scenes/debug/content_check.tscn`: fails when the Technique or condiment catalog or a card category loads empty, which raises no error, or when a Station kit or chef `kit_swaps` names a card id that doesn't exist, which deck building skips silently, or when a Station type has no default perk or Bin It fails to load), a deck flow check on the real run screen (`scenes/debug/deck_flow_check.tscn`: draw, plays, picks, End Hour, Skip, the Day reshuffle, the removal service, save and Continue), 1 bot playtest per chef and 8 fuzz runs per chef (8 chefs, ~8 min). It fails on any
`SCRIPT ERROR` / `Parse Error` / `ERROR:` line, since Godot often exits 0 when scripts fail to
compile. Run the same checks locally (Git Bash on Windows) with:

```
GODOT="/path/to/godot_console" .github/scripts/godot_checks.sh
```

Logs and playtest reports are uploaded as the `godot-check-logs` artifact on each run.
Bigger runs: Actions → Godot checks → Run workflow, and set the seed counts.

## Content catalog

`scenes/debug/export_catalog.tscn` writes every card, Technique, condiment, station and chef to
JSON using the game's own loaders. `scripts/debug/catalog/build_catalog_page.py` (needs Pillow)
turns that JSON into a single self-contained HTML page with search, filters and the game's icons:

```
godot --headless --path . res://scenes/debug/export_catalog.tscn -- --out=catalog.json
python scripts/debug/catalog/build_catalog_page.py catalog.json catalog.html --commit=<sha>
python scripts/debug/catalog/build_map_pages.py catalog.json <out_dir> --commit=<sha>
python scripts/debug/catalog/build_meal_collection.py catalog.json meal_collection.html --commit=<sha>
```

`build_map_pages.py` writes the Meal, Station, Dependency and Technique maps. The first three share
`map_template.html` (meals, stations, or both). The Technique Map's hand mapping of each Technique
to the mechanics it relies on and affects is the `MAP` table in `technique_map_template.html`;
a new Technique shows as unmapped until it gets an entry there.
`build_meal_collection.py catalog.json meal_collection.html` builds the Meal Collection page:
draft real-world history per Meal from `resources/meal_lore.json` (keyed by meal id, and the game's
Collection screen reads the same file through `MealLore`) plus effect, category and recipe from the export. A new Meal shows as
"still to write" until it gets a lore entry; the builder lists those. Stations export a `setup` list
(kinds, named cards, "different" rules) that the maps read; keep it in step with `StationType`.

## Design notes

- Difficulty Level 1 is intentionally easy. Don't treat a 100% win rate there as a balance problem;
  judge balance at higher levels.
- Difficulty levels stack, each adding one rule (`scripts/resources/difficulty.gd`). Level 1 is the
  practice and learning level: the lowest Day targets (`ScoreProgression.AUTHORED_ROUND_SCORES`), every
  second Meal slot open and Merchant rerolls at a flat 5 Gold. There are 8 levels (the old −5 starting
  Gold level was removed): 2 Day targets grow +2% per Day after Day 1, 3 one fewer hand discard a Day
  (3 instead of 4), 4 two random Stations lock their second Meal slot until Station level 3, 5 Day
  targets grow another +3% per Day after Day 1, 6 Merchant reroll cost climbs +1 per reroll, 7 all
  four Stations lock it, 8 each Station level needs 1 more Meal. Levels 4, 7 and 8 only act while
  Station levelling is on (`StationManager.LEVELING_ENABLED`).
  Day 1's target is the same at every level: no one should lose Day 1. Ramp values are untuned.
  `Difficulty.Level` is 0-based (`LEVEL_1` = 0); saves store that index.
  Levels unlock per chef (`ChefProgression.is_difficulty_unlocked`): Level 1 is open, and a won run on
  a level opens the next one for that chef only (from `highest_difficulty_won` in `CollectionStats`).
  The chef selection screen only shows unlocked levels: its arrows stop (disabled) at Level 1 and
  at the highest unlocked level, without wrapping. Bots ignore the gate. A locked chef (see Chef
  unlocks) has only Level 1.
- Baseline (Oct 2026, Level 1, 2 runs/chef): all chefs win; Sommelier's late-game
  score/goal ratio (3–4x on days 6–9) is much higher than the other chefs (1.1–2x) — worth watching.

## Deck and draw

Player-facing text calls an Hour a **Turn** (`GameTerms.HOUR` is "Turn"; card, Technique, Station,
event and UI text say Turn). Code, save keys and these notes still say Hour.

`DeckManager` (`scripts/autoload/deck_manager.gd`) owns the run's deck: draw pile, hand, discard pile
and played pile. Design: the project doc `claude/deck-and-draw-design.md`. All numbers untuned.

- Every Hour draws `HOUR_DRAW` (5). An Hour ends after `PLAYS_PER_HOUR` (3) plays or the End Hour
  button. Cards left in the hand are discarded. The Discard button (`discard_button.gd`, under End Hour)
  calls `DeckManager.discard_hand`: the whole hand goes to the discard pile and as many cards are drawn,
  using no play, `HAND_DISCARDS_PER_DAY` (4) times a Day. The bots send `{"discard": true}`. When the draw pile runs out mid-draw the discard pile
  is shuffled in. Each new Day (`RoundFlow._finish_transition` → `DeckManager.start_day`) shuffles
  every pile, including the played pile, back into the draw pile.
- One Station cooks per Hour, top to bottom (`HexTileMap.get_cooking_segment`, Hour N cooks
  Station N; a Day has 4 Hours and the board 4 Stations). While an Hour resolves,
  `HexTileMap.cooking_segment` makes every other Station's cards inactive: they don't fire, can't be
  retriggered and don't score, and their Meals aren't served. Ending the Day early leaves the later
  Stations uncooked. Reverse Service (an event) cooks bottom to top.
- Techniques sit in a row at the top center (`StaffRail`), in seat order, not tied to Stations.
  Station-bound Techniques act on the cooking Station: `StaffContext.station` is the Station cooking
  this Hour, and `ctx.slot` is only the seat (credit, rolls, its own pulse). Their payout text floats
  at the cooking Station's badge. Day-start and Day-end hooks see the Station cooking at that moment.
- Turn phases (`StaffManager`, design: the "Global Techniques Rework" doc): (1) before the cards
  (`on_station_started`), Garnish givers only; (2) during the cards, retriggers right after the card
  they repeat, per-card payouts (`on_card_activated`, `on_meal_served`) and growth ticks; (3) after the
  cards (`on_station_finished`), strictly left to right and one seat at a time, every +Mult and xMult
  Technique and every "this Turn" counter. xMult folds into the running Mult at once, so seat order
  matters. Station perks, chefs and Meals finish during the cards. `on_turn_ended` runs after that,
  before Garnish is spent (Glazing). A retrigger is a trigger in every way, Meals included; first-serve
  effects (Daily Special, Second Helping, Sourdough Starter) ignore a retriggered serve, plain-serve
  effects and Station levelling count it. Copycat Recipe runs its own copy of the next seat's
  Technique (own counters, every hook); in the last seat it copies nothing.
- Technique hooks beyond the phases: `on_card_played` (every play, logged in `RunLedger.turn_plays`
  with the Meals whose recipe it completed), `on_meal_failed`, `on_turn_ended`, `output_scale_for`
  (House Special, joins `StationManager.output_scale_for`), `garnish_scale_per_stack` (Gilded),
  `extra_retrigger_targets` (Double Time: Chef's Knife, Skillet and Deep Fryer target one more
  following Ingredient) and `leftmost_mult_factor` (Head of Line, applied in `StaffContext.add_mult`).
  `RunLedger` keeps serves per Meal this run and today and the most-served Meal (`top_meal_id`).
  Run-long Flavour on a placed card is `perk_growth[TileCard.RUN_FLAVOUR_KEY]` (Well-Seasoned Pan,
  Rendering), added through `StationManager.flat_flavour_bonus_for`.
- Meals have no base Flavour. Base Mult is +1 per named Ingredient in the recipe (`base_production_amount`),
  "any" slots give nothing; Crème Brûlée (+12 Mult) and Grilled Steak (+60 Flavour) are the exceptions.
  The content check enforces it. The chicken Meals are Meat. Player text never says "Protein": it says
  "Meat or Seafood". Families, courses and their rules: see Meals below.
- Every star a placed card gains goes through `CondimentBoardEffects.star_up_placed_at`, which plays the
  shared star-gain effect (`CardIconUI.play_star_gain`: star label flash and pop, `StarBurst` particles).
- Score HUD (top right): `RatingPanel` shows Flavour x Mult while an Hour resolves, merges it into
  the Hour total, then counts that down while `DayTargetBar` fills. A Turn adding 20%+ of the target
  brightens the star and the bar; 30%+ also throws star particles. Thresholds untuned. The bar's frame
  and flag are stand-in art (`target_rating_panel.png`, `target_flag_placeholder.png`).
- A played card is placed on the board and its deck card goes to the played pile. The board copies
  the card (`Hex.place_tile_card`), so board card and deck card are separate once played. A redraw on a
  later Day can merge onto its own board copy or go on an empty spot. Playing a different card onto a
  placed one (replacing it) is off (`TileCard.REPLACE_ENABLED` false), so the bots never replace.
- A Station never holds two copies of one card (`TileCard.is_repeat_on_station`, message "This Station
  already has this card."); merging onto the card's own copy is still allowed.
- Every card joining the deck goes through `DeckManager.gain_card(card, source)`, which copies the
  card and picks the pile: card picks (off for now) go on top of the draw pile, Merchant buys, packs and Duplicate Order are shuffled in. It then emits `EventBus.tile_card_selected` (save and tutorial listeners).
- There is no end-of-Day card pick: the Day summary leads straight to the Merchant
  (`RoundFlow.CARD_PICK_ENABLED` false; the CARD_PICK step and its reroll code are kept, unused). New
  cards come only from the Merchant and packs.
- Day-end Gold (`EconomyManager.apply_round_speed_rewards`): `ROUND_COMPLETION_GOLD` (3), plus
  `GOLD_PER_UNUSED_TURN` (3) per Hour left, plus `GOLD_PER_UNIQUE_MEAL_SET` (1) for every
  `UNIQUE_MEALS_PER_GOLD` (2) different Meals on the board, rounded down. The Day Complete screen shows each part. Untuned.
- Techniques cost 4/6/8 by rarity (`StaffCard.BASE_PRICE_BY_RARITY`); a Technique's `price_override`
  above 0 replaces that (Leftovers, a Common at 2).
- Discard (move to the discard pile) and destroy (remove completely) are different words: Bin It
  (see Stations) destroys the board card only, the Merchant removal service
  (3 Gold, +1 per use in a visit) destroys a deck card. The service is paid up front
  (`DeckManager.pay_for_removal`); skipping the pick keeps the Gold spent. The deck can't go below
  `MIN_DECK_SIZE` (10).
- Hand cards can't be sold. `Hand` (scenes/components/hand.gd) only shows DeckManager's hand. It deals
  drawn cards from the deck pile and flings discarded ones into the chef portrait (`DEAL_*` and
  `DISCARD_*` constants). `DeckHud` (`scenes/ui/deck/deck_hud.tscn`, the draw pile bottom-right) opens
  `DeckViewer` (`deck_viewer.tscn`: the draw pile, or the whole deck for the removal service). End Hour
  and Discard sit under the chef portrait in `card_sell_panel.tscn`.
- Merchant shelf: `Merchant.MERCHANT_SHELF_CARD_COUNT` (3) cards, each slot rolling its kind by
  `MerchantPacks.SHELF_KIND_WEIGHTS` (Technique 50%, Meal 40%, Ingredient 5%, Kitchenware 5%); there is
  no guaranteed Technique slot. Ingredients and Kitchenware cost 1 Gold, Meals 3 (`TileCard.SHOP_PRICE`,
  `MEAL_SHOP_PRICE`); packs 3/3/4/4 (`MerchantPacks.PRICES`), pack kinds by `KIND_WEIGHTS`.
- Stars have no cap and add `TileCard.STAR_SCALE_STEP` (+15%) each.
- Saves (version 7) store every pile in order. Version 6 runs can't be continued.

## Chefs

Each chef is a `ChefDefinition` in `resources/chefs/<id>.tres`, listed in `ChefRegistry.CHEF_PATHS`:
name, selection portrait (`icon`), in-game portrait (shown above the gold panel), ability text,
a starting deck (`deck_stations`, `kit_swaps`) and a `perk`. The perk is a script in `resources/chefs/perks/` extending `ChefPerk`;
its tunable numbers are `@export` fields set in the chef's `.tres`. Game systems call the bound chef
through `GameManager.chef` (`ChefRuntime`), which forwards to the perk's hooks: starting gold, card
pool filter (`GameManager.get_draw_pool()`), output scale, after-trigger, Meal +Mult, Meal served,
Hour/Day start, station level thresholds, taking every station pick, merchant slots and free rerolls.
Add a hook to `ChefPerk` + `ChefRuntime` when a new chef needs one.

Starting decks hold one copy of every Ingredient and Kitchenware the chef can see
(`GameManager.get_draw_pool`) plus `ChefRegistry.STARTING_MEAL_COUNT` (5) different Meals:
`SPECIALITY_MEAL_COUNT` (2) from the home Station's kit (kit order, swaps applied) and the rest random
from the chef's pool. Chefs whose home Station is rolled (Restaurateur, Chef de Cuisine) get all 5
random. The kits' Ingredient, Kitchenware and random entries are no longer dealt. Station kits (`resources/station_kits/*.tres`, `StationKit`): one ordered
list of 9 card ids or random entries (`random:kitchenware`, `random:ingredient`, `random:<ingredient tag>`)
per Station type, used as a mini (first 5), small (first 6) or full (all 9) kit. `deck_stations` lists
`"<choice>:<size>"` entries, home Station first: a Station id, ids split by `|` to roll one, or `any`.
`kit_swaps` (`"<station id>:<slot>=<card id>"`) replace kit slots with a chef's signature cards.
`ChefRegistry.build_starting_deck` builds it in the `starting_deck:<chef id>` RNG stream, so a seed
deals the same deck. An empty `deck_stations` deals the full set with no Meals.

### Chef unlocks

Design: the project doc "Flavour Pass: Chef Unlocks Design". Only the Sous Chef is open on a new
profile. Every other chef unlocks on a won run (any chef, any difficulty) that meets its rule in
`ChefProgression.CHEF_UNLOCKS`: Sommelier, Forager, Fishmonger, Pitmaster and Pastry Chef need a Bar,
Cold, Fish, Grilling or Pastry Station on the board at the win; Restaurateur 100+ Gold held at the win
(`EconomyManager.amount`, after the last Day's completion Gold); Chef de Cuisine a win with each of
the other 7. One win can unlock several. The same table gives the chef selection screen's condition
text (`get_unlock_condition_text`) and the run-end check (`check_chef_unlocks`).

- Stored in the `unlocks` section of `collection_stats.json`: `chefs` (unlocked ids) and `won_chefs`
  (ids won with), written in the run-end merge on a win. Wins from before chef unlocks don't count
  (the `chefs` stats section is not read). Stored unlocks never lock again. Unlock all opens every
  chef (`ChefProgression.is_chef_unlocked`).
- The chef selection screen still steps through all 8 chefs. A locked one shows LOCKED, its
  condition and a black silhouette (`LayoutDetails.locked_silhouette_color`), no chef level, Level 1
  only, and Play disabled (`_start_new_run` refuses it too). Bots and `--chef=` ignore the lock.
- **Seeded runs count for nothing** but run history: `CollectionStats.finish_run` and
  `finish_abandoned_run` (reading `run_rng.is_seeded_run` from the save) skip the whole merge, so no
  stats, chef XP, difficulty or chef unlocks. This applies to every future unlock too.

## Collection screen

`scenes/ui/collection/collection.tscn`: a menu of six collections, each a page with a tile list
(`collection_tile.tscn`) on the left and a parchment detail panel (`detail/collection_detail.tscn`,
built from the small section scenes in `detail/`) on the right. Looks live in those scenes.
Meal history comes from `resources/meal_lore.json` (`MealLore`). The right stick scrolls the detail
panel through `InputManager`'s `get_pad_scroll_target` menu hook.

`CollectionStats` (autoload) keeps lifetime stats in the profile's `collection_stats.json`, separate from the
run save: Picked (Merchant buys, pack picks, card picks), Wins with (in the final deck / roster / belt
/ board at a win), Times served, Station Times set, Chef runs, wins, best Day and top level won.
A run's counts gather in memory, ride in the run save (`collection_stats` key) and merge into the
file once when the run ends (`RunHistoryManager.archive_finished_run`, or
`finish_abandoned_run` from the save). Headless runs, seeded runs and `skip_presentation` (bot, fuzz, CI) never
count or write. Story unlocks at 30 lifetime serves, Fun facts at 50 (`STORY_UNLOCK_SERVES`,
`FACTS_UNLOCK_SERVES`). Unlocks are stored, so they never lock again. A Meal with
`hidden_until_discovered` shows as "???" until it has been in the deck (none are hidden now).

Chef XP and levels (`ChefProgression`, `scripts/helpers/chef_progression.gd`; design: the project doc
"Flavour Pass: Meta Progression Design"): XP is per chef, kept as `xp` in the chef's stats entry and
added in the same run-end merge: 10 per Day cleared plus 50 on a win, x (1 + 0.1 per difficulty level
above 1). Abandoned runs pay the Days cleared. Six levels at 0/100/300/600/1500/3000 total XP (5 and 6
set by the user, the rest untuned). Rewards per chef live in `resources/chef_rewards.json` (signature
cards, bio parts, outfit, each with its chef level) and bio text in `resources/chef_bios.json`; both are
empty until content is written. The chef selection screen shows the chef level and EXP bar
(`layout_details`). The Collection chef page adds, below "Your stats", Signature cards, Bio and
Alternate outfit (`detail_signature_cards`, `detail_bio_section`, `detail_outfit_section`), always:
rewards not written yet show locked at their design level (`ChefProgression.SIGNATURE_CARD_LEVELS`,
`BIO_PART_LEVELS`, `OUTFIT_LEVEL`). Reaching a signature Meal's level marks it discovered. Debug builds show placeholder rewards on the
Pitmaster with `-- --chef-rewards-placeholder` (`resources/debug/chef_rewards_placeholder.json`);
the content check validates both sets. Signature cards do not enter the card pool yet.

## Player profiles

`ProfileManager` (`scripts/autoload/profile_manager.gd`, first in `[autoload]`; design: the project doc
"Flavour Pass: Player Profiles Design") owns three numbered profile slots. Each is a folder,
`<root>/profiles/<slot>/`, holding `run_save.json`, `collection_stats.json`, `lifetime_stats.save`
(`MetaProgressionManager`), `run_history.json`, `tutorial_progress.save` and `profile.cfg` (summary for
the profile screen, last chef shown, `unlock_all`). `<root>/profiles.cfg` holds the active slot;
`user://game_settings.save` stays shared. Every save owner asks `ProfileManager.path(file)` and has a
`reload()` that `switch_to` / `delete_slot` call; never hard-code a `user://` save path. A slot's folder is
created on its first write (`AtomicSaveFile` makes missing folders), so an empty slot is valid and
reads as defaults. Saves from before profiles are not migrated.

- `config/use_custom_user_dir` is on: `user://` is `%APPDATA%\FlavourPass` (playtest reports land
  there too). Editor runs (Play in the editor, CI, the bot) use root `user://dev/`
  (`OS.has_feature("editor")`), so an exported build on the same PC opens on fresh profiles.
- Main menu: the Profile button (bottom left) opens `scenes/ui/profiles/profile_panel.tscn`, three
  `profile_slot_card.tscn` cards: Select, Delete and, on the active card, Unlock all. Delete and Unlock
  all each ask twice (`profile_confirm_panel.tscn`). Switching happens on the main menu only. The
  developer menu's Reset progression deletes the active slot; Open save folder opens the root.
- **Unlock all** sets one flag per profile; it never fakes stats or XP. Every lock must check
  `ProfileManager.is_unlock_all()`: chef rewards go through `ChefProgression.reward_level_for_xp`
  (the XP bar keeps the real level), Meal Story, Fun facts and "???" through
  `CollectionStats.get_meal_stats`, difficulty levels through `ChefProgression.highest_unlocked_difficulty`, chefs through
  `ChefProgression.is_chef_unlocked`. A new lock (difficulty gates, card unlocks) must check it too and
  get a line in the content check's `_check_unlock_all`. Unlock all also turns off Steam achievements
  for that profile, once achievements exist. Tests force it with `ProfileManager.unlock_all_override`.
- Headless runs never write `profile.cfg` or `profiles.cfg`. Play time counts while the game is open and
  is written only for a slot that already has a folder.

## Conventions

- Autoloads live in `scripts/autoload/` (registered in `project.godot`).
- Card definitions: `resources/cards/**` (`.tres` + optional `.gd` behaviour); Meals sit by course in
  `resources/cards/meals/<course>/<meal_id>/` and their icons in `assets/icons/food/meals/<course>/`
  (`appetizers`, `mains`, `sides`, `desserts`, `beverages`); the card loader walks folders recursively. Techniques in `resources/techniques/`,
  condiments in `resources/condiments/`, stations in `resources/stations/`.
- GDScript warnings are treated as errors in this project — keep types explicit
  (e.g. avoid constants inferred from Variant).
- Don't commit `.godot/`, `.cursor_video_frames/`, `tools/` or `docs/` (see `.gitignore`).

## Meals

Design: the "Plan B with Grain" tab of the project doc "Meal Families Rework"; player wording lives in the
Meals rework player text doc and wins on wording. All numbers untuned unless the doc says the user set them.

- 8 Ingredient kinds, 4 cards each: Vegetable, Fruit, Meat, Seafood, Dairy, Sweet, Seasoning and Grain
  (Flour, Bread, Rice, Pasta). Kind rules live in `IngredientKindRules`: Seasoning gives adjacent
  Ingredients +5 Flavour, Grain gains +5 Flavour for each Meal on its Station.
- Every Meal has a `course` (`MealCard.Course`: Appetizer, Main, Side, Dessert, Beverage) and a `family`
  (`MealCard.Family`: Meat, Seafood, Vegetable, Fruit, Sweet, Dairy, Grain). Course values are saved as
  ints in the `.tres`: append only (1, 2, 3, 4 and 7 are retired old categories).
- Family rules were dropped in Stations PR 1: the family stays (labels, perks, chefs and Meal abilities
  read it) but does nothing by itself. Course rules (`MealCard`, "Course rules and Station perks"
  region; text in `MealRules`) work on any Station. A Main's recipe Ingredients gain +10 Flavour, once per Main: Meals
  claim recipe cards in slot order (`MealCard.claimed_recipe_cards`). Beverages get x1.10 at serve.
  Side bonus: the other Meal on a Side's Station gains +2 Mult (+4 if it is a Main).
- Mult given to a Meal is Garnished with that Meal; Mult given to a Station is not. Next Station Meals
  (Guacamole, Tapenade, ...) leave gifts in `RunLedger.next_station_gifts`, landed by
  `MealRules.apply_next_station_gifts` when that Station starts cooking. "Next Station" follows board
  position; "Turn N" follows cook order (`MealRules.cook_turn_for_segment`). Waiting +Mult shows on the
  Station badge (`NextStationChip`) and on the idle `RatingPanel`.
- `RunLedger.serves_today` (course, family, segment, Turn) and `stars_added_today` back the "earlier
  today" Meal effects (Beurre Blanc Cod counts stars added anywhere this Day).
- Hover UI: the recipe tooltip shows only "Recipe" and the recipe with "Any X" slots (family and
  course are on the card and in `MealRulePanel`);
  `MealRulePanel` (bottom right, `EventBus.meal_rules_hovered`) shows the course rule. `CardIconUI` marks Ingredients a Main counts with a MAIN
  badge (trial).
- Station perks target Meals by `target_meal_courses`, `target_meal_families` or
  `target_next_station_meals` (`StationPerk.matches_meal`).
- The playtest bots don't know the course or Next Station rules yet.

## Stations

Design: the project doc "Flavour Pass: Stations PR 1 Spec" (PR 2 will cover the level 3 and 6 choices
and how they use courses). All numbers untuned.

- Setups (`StationType`: `required_counts`, `distinct_tags`, `required_card_ids`, and a pool
  `pooled_tags`/`pooled_count` for "N cards from these kinds"): Grilling 2 different Meats, 1 Seasoning,
  1 Kitchenware; Fish 2 different Seafood, 1 Seasoning, 1 Grain; Cold 2 Vegetables, 1 Fruit, 1 Dairy;
  Roasting 1 Meat, 1 Vegetable, 1 Grain, 1 Seafood; Pastry 1 Sweet, 1 Dairy, Flour; Bar 4 from Fruit and
  Sweet, at least 1 of each; Sauce 2 different Seasonings, 1 Dairy, 1 Kitchenware; Fry Deep Fryer and 3
  different Ingredient kinds. Kitchenware is needed only where listed.
- Default perks (`StationType.default_perk`, scripts in `resources/stations/perks/default/`) work as
  soon as a Station forms, on top of the flat level perks and the level 3 and 6 picks: Grilling, Meals
  gain half the Flavour of their recipe Ingredients; Cold, Meals +10 Flavour per different Ingredient
  kind on the Station; Fish, Meals +1 Mult per Garnish stack on the Station; Pastry, +1 Gold per Meal
  served; Sauce, the first Kitchenware to trigger each Turn Garnishes a Meal on the next Station; Roasting,
  Meals +2 Mult per Turn before the Station cooks; Bar, on Turn 1 or 2 Fruit Ingredients trigger again;
  Fry, each retrigger on the Station gives the Station +1 Mult. Meal Flavour and +Mult from perks go
  through `StationPerk.meal_flavour` / `meal_additive_mult` (via `StationManager.meal_flavour_for`),
  retriggers through `StationPerk.on_card_retriggered` (from `HexTurnResolver`).
- Forming and switching (`StationManager`): a base Station takes the one type it meets; when it meets
  two or more at once the player chooses (a type choice, queued with the level picks in
  `_pending_choices`, shown by `StationUpgradeChoice`; `resolve_type_choice`). A type is kept for good.
  A broken setup turns all its perks off at once (`setup_met`; badge fades, Station menu says so) and
  stops levelling; rebuilding the same setup costs nothing. When another type's setup becomes met (one
  not met at the last evaluation, `known_valid`), the player is offered a switch with "keep current"
  first (the default; bots and skipped presentation take option 0). Switching costs 1 level (served set
  to that level's threshold), the picks for the levels kept are made again, and the new perks wait until
  the next Day (`perks_from_day`); the Station still cooks. `segments_of_type` and `is_type_adjacent`
  count only Stations whose setup is met.
- Station menu (badge hover): default perk first in House Specials, a status line for a broken setup
  or waiting perks, and "Extra Flavour and Mult": `StationManager.get_bonus_breakdown` lists each
  source (default perk, level bonus, each pick, other Stations, the Station above) with its Flavour
  (before multipliers), +Mult and output scales right now.
- Bin It (`CondimentManager`, `resources/bin_it/bin_it.tres`): a separate item, not a condiment. It
  destroys a board card, has no carry limit, each run starts with 2 (`BIN_IT_START_COUNT`), and sits in
  the belt's fourth slot (`BIN_IT_SLOT`, with a count). The Merchant always sells it after the
  condiments: 2 Gold, +1 for each one bought in the same visit. It never counts as a condiment use.
  Throw Out was removed. The bots buy one when they have none and gold to spare, and bin their weakest
  card when the board is full. Type choices are logged in `details.type_choices`
  (`day:segment:offered>chosen`).

## Events

`EventManager` (`scripts/autoload/event_manager.gd`): one event on each of Days 3, 6 and 9, all
different, picked at run start; in Endless Mode one every 3 Days after Day 9 (12, 15, ...) from the
Day 9 pool, never the same twice in a row. Design: the project doc `claude/event-rework-design.md`.
Numbers untuned unless the doc says the user set them.

- Blackout (6, 9): each Turn, 2 cards on the Station that cooks that Turn are disabled.
- Fading Station (3, 6, 9): one Station, named at Day start, has its Ingredient output halved all Day.
- Shift Swap (6, 9): Techniques move one seat down at Day start (`StaffManager.rotate_slots`) and back
  at Day end; they can't be moved that Day.
- Wages Due (3, 6): lose 4 Gold at the start of every Turn (`EconomyManager.lose`, not spending).
- Sealed Plates (3, 6, 9): each Station's second Meal slot is sealed (a regular spot where difficulty
  locks it); a card on it doesn't trigger or serve.
- Full Service (9): a Turn under 20% of the Day's target scores nothing
  (`GameManager.compute_hour_turn_contribution`).
- Reverse Service (3): Stations cook bottom up (`HexTileMap.get_cooking_segment_for_hour`).
- Out of Stock (3, 6, 9): 2 Ingredient kinds the deck holds, never both from one Station's setup,
  aren't drawn that Day (`DeckManager._draw_one` skips them).
- 86'd (6, 9): the 2 most-served Meals on the board (this run's serves) can't be served.
- No Repeats (6, 9): a Meal that is on more than one Station scores nothing.
- Bad Review (3, 6): unless the goal is met by the end of Turn 3, the highest-starred board card
  (picked at Day start) loses all its stars when the Day ends.

Sealed Plates, 86'd and No Repeats go through `EventManager.is_card_blocked(hex)`, read by
`HexTileMap.is_tile_card_active` and `MealCard.is_serving`. Day-start picks that read the board run
in `EventManager.on_day_started` (from `RoundFlow._finish_transition`); Day-end effects in
`on_day_ended` (from `GameManager._complete_current_round`). Removed: Rush Hour (Nov 2026). A save
that scheduled it, or an event no longer legal on its Day, gets the first legal unused event instead.

