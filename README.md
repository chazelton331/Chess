# Knightly

A Flutter app for practising chess against Stockfish on your own phone. It is built for Android;
the iOS project is included but untested.

- **An opponent at your level.** You have a rating. Each game the bot is set a little above it
  (100 points by default), and the rating moves after every game, quickly at first.
- **Blunder warnings.** Every move you make is checked before it is played. If it is a blunder
  you see the reply that punishes it and can take it back, ask for a better move, or play it anyway.
- **Move scores.** Pick up a piece and each square it can go to shows how many pawns ahead or
  behind that move leaves you, coloured from green (good) to red (blunder). On by default; there
  is a switch in Settings.
- **Captures with a bang.** Taking a piece sets off a blast sized to what it was worth, from a
  pop for a pawn to a board-shaking explosion for a queen.
- **Your record.** Wins, draws and losses, a rating chart, accuracy, and notes on where your
  mistakes tend to happen. Any finished game can be replayed with its mistakes marked.
- **Shared phones.** Add a player for each person. Everyone has their own rating, games,
  settings and unfinished game, and the app picks up where each left off.
- **Local only.** Everything is one JSON file in the app's private storage. Settings has
  "Save backup file" and "Restore from backup file", plus PGN export.

## Build

Needs Flutter 3.47 or newer and the Android SDK with the NDK.

```sh
flutter pub get
scripts/build-apk.sh              # an APK to install on your own phone, in dist/
flutter build appbundle --release # the bundle for Google Play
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

Knightly is free software under the GNU General Public License v3; see `LICENSE`. It is built on
Stockfish, and on the lichess `chessground` board and `dartchess` rules library, all GPL v3.
