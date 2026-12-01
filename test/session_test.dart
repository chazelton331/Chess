// End-to-end tests of the coaching logic against a real Stockfish process.
// Skipped when no stockfish executable is installed.
import 'dart:io';
import 'dart:math';

import 'package:chess_coach/coach/chess_utils.dart';
import 'package:chess_coach/coach/game_session.dart';
import 'package:chess_coach/coach/judgment.dart';
import 'package:chess_coach/data/models.dart';
import 'package:chess_coach/data/store.dart';
import 'package:chess_coach/engine/process_transport.dart';
import 'package:chess_coach/engine/uci_engine.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> until(GameSession s, bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 20));
  while (!done()) {
    if (s.error != null) fail('session error: ${s.error}');
    if (DateTime.now().isAfter(deadline)) fail('timed out in phase ${s.phase}');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

Future<void> play(GameSession s, String uci) async {
  await until(s, () => s.phase == SessionPhase.userTurn);
  await s.userMove(moveFromUci(s.position, uci)!);
}

void main() {
  UciEngine? engine;
  late Directory dir;
  late AppStore store;

  setUpAll(() async {
    try {
      engine = UciEngine(ProcessTransport.start);
      await engine!.init();
    } on StateError {
      engine = null;
    }
  });
  tearDownAll(() async => engine?.dispose());

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('chess_coach_test');
    store = await AppStore.open(dir);
    await store.updateSettings(const Settings(side: SideChoice.white));
  });
  tearDown(() async {
    await store.flush();
    await dir.delete(recursive: true);
  });

  test('warns before hanging a bishop, and lets the player take it back', () async {
    final e = engine;
    if (e == null) return markTestSkipped('stockfish not installed');
    final s = GameSession.start(e, store, rng: Random(1));
    expect(s.userSide, Side.white);
    await play(s, 'e2e4');
    await until(s, () => s.phase == SessionPhase.userTurn);
    expect(s.moves.first.judgment, Judgment.good);
    expect(s.moves.length, 2);

    // Ba6?? gives a bishop away for nothing whatever Black just played.
    final before = s.moves.length;
    final blunder = moveFromUci(s.position, 'f1a6');
    if (blunder == null) return markTestSkipped('the bot blocked the diagonal');
    await s.userMove(blunder);
    expect(s.phase, SessionPhase.warning);
    expect(s.warning!.judgment, Judgment.blunder);
    expect(s.warning!.reply, isNotNull);
    expect(s.moves.length, before, reason: 'the move is not played until confirmed');

    s.reconsider(showBetter: true);
    expect(s.phase, SessionPhase.userTurn);
    expect(s.hint, isNotNull);
    expect(s.hintLine, isNotEmpty);
    expect(s.hints, 1);

    // Insist this time.
    await s.userMove(blunder);
    await s.playAnyway();
    await until(s, () => s.phase == SessionPhase.userTurn || s.phase == SessionPhase.over);
    expect(s.winChance, lessThan(35), reason: 'a bishop down');
    final played = s.moves[before];
    expect(played.warned, isTrue);
    expect(played.judgment, Judgment.blunder);

    s.takeBack();
    expect(s.moves.length, before);
    expect(s.takebacks, 1);

    await s.resign();
    expect(s.finished!.result, GameResult.loss);
    expect(store.games.single.ending, 'resignation');
    expect(store.rating, lessThan(defaultRating));
    expect(store.current, isNull);
    s.dispose();
  });

  test('the engine comes back after being suspended', () async {
    final e = engine;
    if (e == null) return markTestSkipped('stockfish not installed');
    final s = GameSession.start(e, store, rng: Random(4));
    await play(s, 'e2e4');
    await until(s, () => s.phase == SessionPhase.userTurn);
    // What happens when the app goes to the background and returns.
    await e.suspend();
    await e.suspend();
    await play(s, 'g1f3');
    await until(s, () => s.phase == SessionPhase.userTurn);
    expect(s.moves.length, 4);
    expect(s.error, isNull);
    s.dispose();
  });

  test('a saved game resumes where it stopped', () async {
    final e = engine;
    if (e == null) return markTestSkipped('stockfish not installed');
    final s = GameSession.start(e, store, rng: Random(2));
    await play(s, 'd2d4');
    await until(s, () => s.phase == SessionPhase.userTurn);
    final fen = s.position.fen;
    s.dispose();
    await store.flush();

    final reopened = await AppStore.open(dir);
    final r = GameSession.resume(e, reopened, reopened.current!);
    expect(r.position.fen, fen);
    expect(r.phase, SessionPhase.userTurn);
    r.dispose();
  });

  test('a game keeps saving to its own player after the app is handed to someone else', () async {
    final e = engine;
    if (e == null) return markTestSkipped('stockfish not installed');
    final first = store.active;
    final s = GameSession.start(e, store, rng: Random(1));
    await play(s, 'e2e4');
    await until(s, () => s.phase == SessionPhase.userTurn);

    final second = await store.addPlayer('Grace');
    expect(store.current, isNull);
    await store.updateSettings(const Settings(side: SideChoice.white));
    final theirs = GameSession.start(e, store, rng: Random(2));
    await play(theirs, 'd2d4');
    await until(theirs, () => theirs.phase == SessionPhase.userTurn);

    // The first player's game goes on in the background and ends.
    await play(s, 'd2d4');
    await until(s, () => s.phase == SessionPhase.userTurn);
    await s.resign();
    expect(first.games.single.result, GameResult.loss);
    expect(first.current, isNull);
    expect(first.rating, lessThan(defaultRating));
    expect(second.games, isEmpty);
    expect(second.rating, defaultRating);
    expect(second.current!.moves.first.uci, 'd2d4');
    s.dispose();
    theirs.dispose();
  });

  test('scores every move of a picked-up piece, and stops when turned off', () async {
    final e = engine;
    if (e == null) return markTestSkipped('stockfish not installed');
    final s = GameSession.start(e, store, rng: Random(1));
    await play(s, 'e2e4');
    await until(s, () => s.phase == SessionPhase.userTurn);
    final pos = s.position;
    // Ba6 hangs the bishop; the other bishop moves are fine.
    if (moveFromUci(pos, 'f1a6') == null) return markTestSkipped('the bot blocked the diagonal');
    expect(s.moveScores, isEmpty);
    await s.selectPiece(Square.f1);
    expect(s.moveScores.keys.toSet(), pos.legalMoves[Square.f1]!.squares.toSet());
    expect(s.moveScores[Square.a6]!.judgment, Judgment.blunder);
    expect(s.moveScores[Square.a6]!.score, lessThan(-150));
    expect(s.moveScores[Square.e2]!.judgment, isNot(Judgment.blunder));

    // Putting the piece down clears the badges; another piece gets its own.
    await s.selectPiece(null);
    expect(s.moveScores, isEmpty);
    await s.selectPiece(Square.g1);
    expect(s.moveScores, isNotEmpty);

    await play(s, 'g1f3');
    expect(s.moveScores, isEmpty);
    await until(s, () => s.phase == SessionPhase.userTurn);
    await store.updateSettings(store.settings.copyWith(moveScores: false));
    await s.selectPiece(Square.f1);
    expect(s.moveScores, isEmpty);
    expect(s.error, isNull);
    s.dispose();
  });

  test('a full game against the weakest bot reaches a result and is rated', () async {
    final e = engine;
    if (e == null) return markTestSkipped('stockfish not installed');
    await store.setRating(300);
    await store.updateSettings(const Settings(side: SideChoice.black, warnLevel: WarnLevel.off));
    final s = GameSession.start(e, store, rng: Random(3));
    expect(s.botElo, 400);
    // The "player" here is full-strength Stockfish, so it should win.
    while (true) {
      await until(s, () => s.phase == SessionPhase.userTurn || s.phase == SessionPhase.over);
      if (s.phase == SessionPhase.over) break;
      await s.showHint();
      await s.userMove(moveFromUci(s.position, s.hint!)!);
    }
    await until(s, () => s.finished != null);
    final g = s.finished!;
    expect(g.result, GameResult.win);
    expect(s.winChance, 100);
    expect(g.ending, 'checkmate');
    expect(g.accuracy, greaterThan(90));
    expect(store.rating, greaterThan(300));
    expect(replay(g.moves.map((m) => m.uci)).length, g.moves.length + 1);
    expect(g.pgnAs('Ada'), allOf(contains('0-1'), contains('[Black "Ada"]')));
    s.dispose();
  }, timeout: const Timeout(Duration(minutes: 5)));
}
