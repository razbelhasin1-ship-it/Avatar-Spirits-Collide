# Progress

Last updated at version 0.1.0. "Verified" means a test or capture was run and checked.

## Working and verified

- Fixed 60-tick combat: 40 moves, element switching, throws and breaks, reversals,
  barriers, knockdown and recovery, wall rebound, round rules. 124 checks.
- Two-thumb input: slide-to-switch, per-touch ownership, dash, sidestep, throw,
  lost-touch handling. 183 checks, including the four-element route with two touch IDs.
- The four-element route in the real match scene, driven by touch events.
- Both ultimate forms, captured in the engine. In that capture the meters were filled by
  the test. In AI against AI play both sides earned and used them normally.
- Two complete AI against AI matches with a rematch between them.
- A signed debug APK. Its packed files boot and run 400 frames on Linux.

## Not verified

- **No real phone or emulator has run this build.** Touch feel, frame rate, heat, screen
  cutouts and audio output on a device are all untested.
- Sound has only been checked by level and length, not by ear.
- Random play reached short combos only, so the combo limits need a dedicated search.

## Not built yet

- Eight of the ten fighters. Playable now: Juno and Corin.
- Seven of the eight arenas. Playable now: Lanternfrost Rink.
- Native F+B signatures. Every fighter currently uses the standard F+B of each stance.
- Corin's kite-reel staff, Oriel's weathervane staff, Hesta's folding bucklers.
- Title, fighter select, opponent select, map select, settings, pause and move list.
  The game opens straight into Juno against Corin.
- Entrances, unique victory gestures, element clashes, haptics, reduced effects.
- The final voice performance for "Begin!". A synthetic take is in place.
- The 800-combination load test and the private build workflow.

## Next runnable test

    godot --headless --path game -s res://tests/run_sim_tests.gd
    godot --headless --path game -s res://tests/run_touch_tests.gd
    godot --headless --fixed-fps 60 --path game -s res://tests/run_match_flow.gd
