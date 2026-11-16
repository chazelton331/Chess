# Chess Coach

A Flutter app for practising chess against Stockfish on your own phone. It is built for Android;
the iOS project is included but untested.

- **An opponent at your level.** You have a rating. Each game the bot is set a little above it
  (100 points by default), and the rating moves after every game, quickly at first.
- **Blunder warnings.** Every move you make is checked before it is played. If it is a blunder
  you see the reply that punishes it and can take it back, ask for a better move, or play it anyway.
- **Your record.** Wins, draws and losses, a rating chart, accuracy, and notes on where your
  mistakes tend to happen. Any finished game can be replayed with its mistakes marked.
- **Local only.** Everything is one JSON file in the app's private storage. Settings has
  "Save backup file" and "Restore from backup file", plus PGN export.

## Build

Needs Flutter 3.47 or newer and the Android SDK with the NDK.

```sh
flutter pub get
flutter build apk --release
# build/app/outputs/flutter-apk/app-release.apk
```

The first Android build downloads Stockfish's small neural net (about 1 MB) from
stockfishchess.org.

## Develop

The app also runs as a Linux desktop app, using a `stockfish` executable from your PATH
(or the `STOCKFISH` environment variable) instead of the bundled engine:

```sh
flutter run -d linux
flutter test        # the session tests are skipped if stockfish is not installed
```

## How the opponent's strength works

At 1320 Elo and above the bot uses Stockfish's own `UCI_Elo` strength limit. Below that, which
Stockfish does not support, the bot looks at its ten best moves and picks one at random, favouring
weaker moves more as the target rating drops (`lib/coach/bot.dart`). The randomness was set so the
two methods meet at 1320 (`dart run tool/calibrate.dart` measures it), but the levels below that
are extrapolated, and none of it is calibrated against human ratings. Treat the number as the
app's own scale.

## Licence note

Stockfish and the lichess `chessground` board are GPL v3. That is fine for personal use; if you
distribute the app, it has to be under the GPL v3 too.
