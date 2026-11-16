// Plays the sampling bot (used below Stockfish's minimum Elo) against
// Stockfish's own strength limit, to see where a temperature lands.
//
//   dart run tool/calibrate.dart <temperature-cp> <stockfish-elo> [games]
import 'dart:io';
import 'dart:math';

import 'package:chess_coach/coach/bot.dart';
import 'package:chess_coach/coach/chess_utils.dart';
import 'package:chess_coach/engine/process_transport.dart';
import 'package:chess_coach/engine/uci_engine.dart';
import 'package:dartchess/dartchess.dart' hide File;

Future<void> main(List<String> args) async {
  final temperature = double.parse(args[0]);
  final elo = int.parse(args[1]);
  final games = args.length > 2 ? int.parse(args[2]) : 20;
  final engine = UciEngine(await ProcessTransport.start());
  await engine.init();
  final rng = Random(7);
  var score = 0.0;
  for (var g = 0; g < games; g++) {
    final samplerIsWhite = g.isEven;
    Position pos = Chess.initial;
    final moves = <String>[];
    final seen = <String, int>{};
    double? result; // from the sampler's point of view
    while (result == null) {
      final command = moves.isEmpty ? 'startpos' : 'startpos moves ${moves.join(' ')}';
      final samplerToMove = (pos.turn == Side.white) == samplerIsWhite;
      final String? uci;
      if (samplerToMove) {
        final r = await engine.search(command, movetimeMs: 100, multiPv: 10);
        uci = r.lines.isEmpty ? r.bestMove : sampleMove(r.lines, temperature, rng);
      } else {
        uci = (await engine.search(command, movetimeMs: 100, limitElo: elo)).bestMove;
      }
      pos = pos.play(moveFromUci(pos, uci!)!);
      moves.add(uci);
      final n = seen.update(repetitionKey(pos), (v) => v + 1, ifAbsent: () => 1);
      if (pos.isCheckmate) {
        result = samplerToMove ? 1 : 0;
      } else if (pos.isGameOver || pos.halfmoves >= 100 || n >= 3 || moves.length > 300) {
        result = 0.5;
      }
    }
    score += result;
    stdout.write(
      result == 1
          ? '1'
          : result == 0
          ? '0'
          : '=',
    );
  }
  final p = (score / games).clamp(0.01, 0.99);
  final diff = -400 * log(1 / p - 1) / ln10;
  stdout.writeln('\nT=$temperature vs $elo: $score/$games, about ${diff.round()} Elo difference');
  await engine.dispose();
}
