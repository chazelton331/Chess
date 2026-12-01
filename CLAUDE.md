# Knightly

A Flutter chess practice app: play Stockfish set just above the player's rating, with every move
checked for blunders before it is played. Android first; iOS builds but has only run in the
simulator. See `README.md` for what it does and how the opponent's strength works.

**Read `docs/handoff.md` first when picking this project up, if it is there.** It has the history,
what has been asked for, what is verified and what is still waiting on a phone. It and
`docs/store-release.md` are private working notes: they are kept out of the repository
(`.gitignore`) and exist only on the owner's computer.

## Commands

```sh
flutter pub get
flutter analyze
flutter test                      # session tests need a `stockfish` binary on PATH, else they skip
flutter run -d linux              # or -d macos; uses the `stockfish` binary instead of the plugin
scripts/build-apk.sh              # the APK for the owner's phone; never a bare `flutter build apk`
flutter build appbundle --release # Play upload
flutter build ios --release --no-codesign
flutter test integration_test -d <simulator or phone>   # the bundled engine, a two-player run and move scores, on the device
dart run tool/calibrate.dart <temperature-cp> <stockfish-elo> [games]
```

Needs Flutter 3.47 or newer (imports are `package:material_ui/material_ui.dart`, not
`flutter/material.dart`). The first Android build downloads a neural net from
`tests.stockfishchess.org`, which redirects to `data.stockfishchess.org`.

## Layout

- `lib/engine/` — `UciEngine` wraps a UCI engine behind a transport: the `multistockfish` plugin
  on Android and iOS, a `stockfish` process on desktop and in tests. It can be suspended and
  restarts itself on the next search.
- `lib/coach/` — `GameSession` is the whole game loop (blunder check, bot move, hints, take-backs,
  game end). `bot.dart` picks the bot's move, `judgment.dart` has the thresholds and rating maths.
- `lib/data/` — `AppStore` keeps everything in one JSON file, which is also the backup format.
  It holds a list of `Player`s; `store.rating`, `.games`, `.settings` and `.current` are the
  active player's. Players are local profiles, not online accounts.
- `lib/ui/` — screens. `effects.dart` holds the animations.

## Things that are easy to get wrong

- **One engine per process.** The plugin refuses to start a second Stockfish while one is alive.
  The app suspends the engine when paused (`main.dart`) so an engine cannot be stranded when
  Android tears the activity down. This fix has not been confirmed on a phone overnight yet.
- **Castling in UCI.** `dartchess` writes castling as king-takes-rook; engines want `e1g1`. Go
  through `uciOf` and `moveFromUci` in `chess_utils.dart`.
- **Bot strength.** At or above the engine's minimum `UCI_Elo` (1320) the bot uses Stockfish's own
  limit; below it, it samples from the top ten moves. The two were tuned to meet at 1320 with
  `tool/calibrate.dart`. Lower levels are extrapolated.
- **Glossary thresholds** in `glossary_screen.dart` are written out in prose and must match
  `judge()` in `judgment.dart`.
- **Board checks on Linux.** Under software rendering, Impeller draws gradients with hard edges;
  run with `FLUTTER_ENGINE_SWITCHES=1 FLUTTER_ENGINE_SWITCH_1=enable-impeller=false` to see them
  as they look on a phone.

- **Players and games in flight.** A `GameSession` saves to the player it was started for, not
  to whoever is active. `PlayScreen` swaps sessions when the active player changes.
- **Move scores and the board's selection.** `chessground` does not report which piece is
  selected, so `BoardView` follows it from touches (`_onTouched`, `_onPointerUp`). The badges come
  from `GameSession.selectPiece`; `integration_test/scores_test.dart` covers the whole path.
- **Formatting.** Plain `dart format` wraps at 80 here and rewrites every file. Use
  `dart format --page-width 100 lib test integration_test`.
- **Old data files.** Version 1 files (one player, fields at the top level) must keep loading;
  `store_test.dart` covers it. The owner's phone has real history in that format.

## Release state

Store release is being prepared; `docs/store-release.md` has the decisions, listing copy and the
remaining work. In short:

- The app is **Knightly** (store name "Knightly: Chess Practice"), ID `dev.hazelton.knightly` on
  both platforms, GPL v3. The Dart package, the data file and the backup format still say
  `chess_coach`; renaming those would break existing backups.
- iOS compiles and the engine passes its integration test in the simulator. It has never run on
  a real iPhone and no signing team is set.
- Release builds use the upload key in `android/key.properties` when that file exists, else the
  debug key. `scripts/build-apk.sh` always signs with the debug key, so its APKs install over
  each other but only when built on the same machine (`android/signing-cert.sha256`).
- The Play account is a newer personal one: 12 testers for 14 days before production.
- Never tested: tablets (iOS is iPhone-only), accessibility.
