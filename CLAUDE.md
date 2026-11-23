# Chess Coach

A Flutter chess practice app: play Stockfish set just above the player's rating, with every move
checked for blunders before it is played. Android first; the iOS project exists but has never
been built. See `README.md` for what it does and how the opponent's strength works.

**Read `docs/handoff.md` first when picking this project up.** It has the history, what the owner
has asked for, what is verified and what is still waiting on their phone.

## Commands

```sh
flutter pub get
flutter analyze
flutter test                      # session tests need a `stockfish` binary on PATH, else they skip
flutter run -d linux              # or -d macos; uses the `stockfish` binary instead of the plugin
flutter build apk --release --target-platform android-arm64
flutter build appbundle --release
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

## Release state

Store release is being prepared; `docs/store-release.md` has the open decisions, proposed listing
copy and the remaining work. In short:

- The app name "Chess Coach" is taken on the App Store and needs replacing.
- The app IDs (`dev.hazelton.chess_coach`, `dev.hazelton.chessCoach`) were placeholders chosen
  without the owner's input and must be confirmed before any upload.
- The chess libraries are GPL v3, so the app must be too. No `LICENSE` file has been added yet.
- Release builds are still signed with the debug key. A build from a different machine cannot be
  installed over an existing one; the user must save a backup file, uninstall, and restore.
- Never tested: anything on iOS, tablets, accessibility.
