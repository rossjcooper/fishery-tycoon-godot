# Fishery Tycoon (Godot): notes for Claude

This is the Godot 4 rebuild of the web game in `rossjcooper/fishery-tycoon` (one file, `index.html`;
its `HANDOVER.md` describes every system). The web game is the reference: the Godot sim must match it.
The conversion plan is the doc "Fishery Tycoon: Godot conversion guide" (10 phases, simulation first).

## Owner's standing rules
- Commit directly to `main` (no pull requests) unless told otherwise.
- **Building sound:** every building action (swims, aerators, and anything buildable in future) plays the
  construction recording, `assets/audio/construction.mp3`, via `Sound.build()`.
- **Demolition sound:** every demolition or removal (removing a swim or aerator, a tree breaking the fence,
  anything removable in future) plays the fence-break recording, `assets/audio/fence_break.mp3`, via `Sound.demolish()`.
- **Every species is treated the same.** Screens lead with specimens and the biggest fish across all species.
  Carp keep their varieties as extra detail. Each species has its own lake record, and a notable record opens
  the full-screen record celebration, which pauses the game.
- **Descriptive names.** Ross is an experienced coder but new to Godot. Use clear, descriptive variable and
  function names (single letters only for loop counters), and briefly explain Godot-specific structure in comments.
- **Graphics are sprites.** Map objects (fish, anglers, rod pods, swims, trees, cars, birds...) are Sprite2D /
  AnimatedSprite2D nodes using PNG sprite sheets Ross can edit, not `_draw()` vectors. The first sheets are
  rendered from the web game's drawings.

## Layout
- `sim/` the game rules, no nodes, drawing or sound (must run with `godot --headless`).
  - `simulation.gd` (`Simulation`): time (`advance()`), dates, money (`pay()`), messages, swims, map.
  - `rules/`: `FishRules`, `AnglerRules`, `LakeRules`, `ThreatRules`, `MapGenerator`.
  - `state/`: plain data classes; `GameState` is one saved game.
  - `data/game_defs.gd` (`GameDefs`): the fixed tables (species, packs, feed, weather, prices).
  - `save/`: `SaveGame` (JSON text and files), `SaveCodec` (GameState to and from plain data, with the web
    game's field names), `SaveMigrations` (v1 to v7 from the web game, v8 is the first Godot format).
  - `core/`: `SeededRandom` (the web game's mulberry32 `rng()`), `JsCompat` (JavaScript rounding, toFixed,
    stable sort, hypot), `TextFormat` (money, lb/oz, fish names).
- `autoload/`: `Game` (owns the Simulation, runs time each frame, menu pause, loads and autosaves), `Events` (a typed
  signal for each sim event), `Settings` (`user://settings.cfg`) and `Sound`.
- `scenes/`: screens. `main/` joins the pieces up; `hud/` the header and bottom bar; `ui/` shared pieces (toast,
  rename pop-up); `lake/` the map; `title/` the title screen;
  `settings/` the cog menu and the hidden debug menu. `sim_debug/` is a temporary text screen for watching the sim.
- `tools/`: `balance_sim.gd`, the parity test and `save_fixtures/` (makes the old saves in `tests/saves/`).
- `assets/ui/`: `game_theme.tres` (the one Theme every screen uses) and the SVG icons, drawn white and tinted by the theme.
- `tests/`: `test_saves.gd`, `test_game_loop.gd`, `test_hud.gd`, `test_title.gd`,
  `test_settings_menu.gd`, `test_lake_view.gd` and `test_wildlife.gd`.

## Game loop
- A new sim event type needs a signal in `Events` and a line in `emit_event()`; `test_game_loop.gd` fails without it.
- Every menu calls `Game.menu_opened(self)` and `Game.menu_closed(self)`. The title and record screens pass `true`
  so they pause whatever the setting. Never use `get_tree().paused`.
- Run `godot --headless --script res://tests/test_game_loop.gd` after changes to the autoloads.

## HUD and screens
- Style controls with a type variation in `game_theme.tres` (`PrimaryButton`, `CardPanel`...), not per-node styles.
- New SVG icons import as `SVG` / `DPITexture` (copy another icon's importer), so they stay sharp on phones.
- Run `godot --headless --script res://tests/test_hud.gd` (and `test_title.gd`, `test_settings_menu.gd`) after changes to those screens.
- A new debug event needs a button in `debug_pane.tscn` with `event_kind` metadata, and a line in `test_settings_menu.gd`.
- Tests must set `Game.save_path` (and `Settings.path`) to test files: closing the title screen turns autosave on.

## The lake
- `LakeView` draws the map and what's on it, `LakeFishShadows` the fish, `LakeLeaps` leaps and splashes, `LakePopUps` the messages over swims, `LakeRipples` rings on the water,
  `LakeLight` night, dawn, weather and bivvy glow. `LakeBirds`/`LakeBird`,
  `LakeOtter` and `LakePoacher` are as named; `PoacherMarker` is the torch and "Tap to chase off". `AnglerGear` is
  the moving tackle (bobbins, alarm lights, floats), `LakeSparkles` and `LakeWeather` the glints, rain, snow and leaves.
  Canvas layers: map 0, weather 1, light 2, glow 3, poacher marker 4, HUD 10.
- `LakeView` throws away and redraws swims, anglers and cars when anything about them changes, so anything that must
  last longer (a bite) is kept by angler id, not on the node.
- Run `godot --headless --script res://tests/test_lake_view.gd` and `test_wildlife.gd` after changes here.
- A `--script` test can't name a class that uses an autoload (`LakeBird`, `LakeView`...) as a type: use the base type.
- Sprite sheets: `CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" node tools/sprite_export/export_sprites.js
  ../fishery-tycoon/index.html <folder> <sheet>` re-renders one. Never over a sheet Ross has hand-edited.

## Saves
- A new field in a state class needs adding to both its encode and decode in `SaveCodec`. If old saves need
  more than a default value, raise `GameState.SAVE_VERSION` and add a step to `SaveMigrations`.
- Run `godot --headless --script res://tests/test_saves.gd` after any change to saves or state classes.
- Adding `reload` to the parity test saves and reloads the Godot game every day, so it catches fields that
  aren't saved: `tools/parity/run_parity.sh ../fishery-tycoon/index.html mixed 4 1 reload`

## Matching the web game exactly
The sim is a line-for-line port and matches the web sim number for number. Keep it that way:
- Use `SeededRandom` with the same seeds, and call it in the same order as the JS (watch argument and
  object-literal evaluation order, and `&&`/`||` short circuits that skip a roll).
- Use `JsCompat.round_half_up()` for `Math.round`, `JsCompat.round_to_places()` for `+x.toFixed(n)`,
  `JsCompat.stable_sort()` for `Array.sort`, `JsCompat.hypot()` for `Math.hypot`. Never `Vector2` maths in
  the sim (it's 32-bit). Watch integer division (`5 / 2` is 2 in GDScript).
- Run the parity test after any sim change:
  `GODOT=/path/to/godot tools/parity/run_parity.sh ../fishery-tycoon/index.html mixed 4 1`
  (policies: tend, stock, mixed, tendAer, accept, neglect). It must print MATCH. Needs a recent Node (`nvm use 24`).
- Balance: `godot --headless --script res://tools/balance_sim.gd -- tend 4 1` prints the same report as
  `node tools/balance-sim.js index.html tend 4 1` in the web repo.
