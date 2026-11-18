import 'dart:io';

import 'package:chess_coach/coach/bot.dart';
import 'package:chess_coach/coach/chess_utils.dart';
import 'package:chess_coach/coach/judgment.dart';
import 'package:chess_coach/data/models.dart';
import 'package:chess_coach/data/store.dart';
import 'package:chess_coach/engine/uci_engine.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';

SavedGame game({bool white = true}) => SavedGame(
  userIsWhite: white,
  botElo: 1100,
  moves: const [
    MoveRecord(
      san: 'e4',
      uci: 'e2e4',
      judgment: Judgment.good,
      drop: 0.4,
      best: 'e2e4',
      phase: GamePhase.opening,
    ),
    MoveRecord(san: 'e5', uci: 'e7e5'),
  ],
);

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('chess_coach_test'));
  tearDown(() => dir.delete(recursive: true));

  test('data survives a restart, and a backup restores into a fresh install', () async {
    final a = await AppStore.open(dir);
    await a.finishGame(game: game(), result: GameResult.win, ending: 'checkmate');
    await a.finishGame(game: game(white: false), result: GameResult.loss, ending: 'resignation');
    await a.updateSettings(a.settings.copyWith(challenge: 200));

    final reopened = await AppStore.open(dir);
    expect(reopened.games.length, 2);
    expect(reopened.rating, closeTo(a.rating, 0.1));
    expect(reopened.settings.challenge, 200);
    expect(reopened.games.first.moves.first.best, 'e2e4');

    final other = await Directory.systemTemp.createTemp('chess_coach_test');
    addTearDown(() => other.delete(recursive: true));
    final b = await AppStore.open(other);
    expect(await b.importJson(a.exportJson(), merge: false), 2);
    expect(b.rating, closeTo(a.rating, 0.1));
    expect(b.settings.challenge, 200);

    // Merging the same backup again adds nothing; a new game elsewhere is added.
    expect(await b.importJson(a.exportJson(), merge: true), 0);
    await a.finishGame(game: game(), result: GameResult.draw, ending: 'stalemate');
    expect(await b.importJson(a.exportJson(), merge: true), 1);
    expect(b.games.length, 3);
    expect(b.rating, closeTo(a.rating, 0.1));
  });

  test('rejects files that are not backups, leaving data untouched', () async {
    final s = await AppStore.open(dir);
    await s.finishGame(game: game(), result: GameResult.win, ending: 'checkmate');
    for (final bad in ['not json', '{"app":"other"}', '{"app":"chess_coach","games":[{"id":1}]}']) {
      await expectLater(s.importJson(bad, merge: false), throwsA(isA<BackupFormatException>()));
    }
    expect(s.games.length, 1);
  });

  test('an unreadable data file is kept aside rather than overwritten', () async {
    final f = File('${dir.path}/chess_coach_data.json');
    await f.writeAsString('{"app":"chess_coach","games":"oops"}');
    final s = await AppStore.open(dir);
    expect(s.loadError, isNotNull);
    expect(await File('${f.path}.unreadable').exists(), isTrue);
  });

  test('rating moves toward results', () {
    expect(updatedRating(1000, 1000, 1, 0), 1020);
    expect(updatedRating(1000, 1000, 0, 20), 990);
    // A long run of wins moves the rating up to three times as fast.
    expect(updatedRating(1000, 1000, 1, 20, streak: 3), 1015);
    expect(updatedRating(1000, 1000, 1, 20, streak: 9), 1030);
    expect(expectedScore(1000, 1100), closeTo(0.36, 0.005));
  });

  test('judgment thresholds', () {
    expect(winPercent(0), 50);
    expect(judge(winPercent(0) - winPercent(-300)), Judgment.blunder);
    expect(judge(winPercent(30) - winPercent(0)), Judgment.good);
    expect(moveAccuracy(0), closeTo(100, 0.01));
  });

  test('castling is written the way engines expect', () {
    final pos = Chess.fromSetup(Setup.parseFen('r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1'));
    expect(uciOf(pos, const NormalMove(from: Square.e1, to: Square.h1)), 'e1g1');
    expect(uciOf(pos, const NormalMove(from: Square.e1, to: Square.c1)), 'e1c1');
    expect(uciOf(pos, const NormalMove(from: Square.a1, to: Square.a8)), 'a1a8');
    expect(pos.play(moveFromUci(pos, 'e1g1')!).board.roleAt(Square.f1), Role.rook);
  });

  test('parses engine output', () {
    final (i, l) = parseInfo(
      'info depth 12 seldepth 18 multipv 2 score mate -3 nodes 1 pv e2e4 e7e5',
    )!;
    expect((i, l.mate, l.pv.join(' '), l.score < -9000), (2, -3, 'e2e4 e7e5', true));
    expect(parseInfo('info depth 5 score cp 20 lowerbound pv e2e4'), isNull);
    expect(parseInfo('info string hello'), isNull);
    expect(temperatureFor(400, 1320), greaterThan(temperatureFor(1300, 1320)));
  });
}
