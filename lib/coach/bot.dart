import 'dart:math';

import '../engine/uci_engine.dart';

const minBotElo = 400;

/// Softmax temperature, in centipawns, for a bot below the engine's own
/// weakest level. Higher means more random, weaker play.
double temperatureFor(int elo, int engineMinElo) {
  final t = ((engineMinElo - elo) / (engineMinElo - minBotElo)).clamp(0.0, 1.0);
  return 110 + t * 190;
}

/// Picks one of [lines] with probability falling off with how much worse it
/// is than the best line.
String sampleMove(List<PvLine> lines, double temperature, Random rng) {
  final best = lines.first.score.clamp(-1500, 1500);
  final weights = [for (final l in lines) exp(-(best - l.score.clamp(-1500, 1500)) / temperature)];
  var r = rng.nextDouble() * weights.reduce((a, b) => a + b);
  for (var i = 0; i < lines.length; i++) {
    r -= weights[i];
    if (r <= 0) return lines[i].move;
  }
  return lines.last.move;
}

/// Chooses the bot's move at roughly [elo] strength.
///
/// At or above the engine's minimum Elo this uses Stockfish's own calibrated
/// strength limit. Below it, the bot searches several candidate moves at full
/// strength and picks among them at random, favouring better moves less and
/// less as [elo] drops.
Future<String?> pickBotMove(
  UciEngine engine,
  String position,
  int elo,
  Random rng, {
  int movetimeMs = 300,
}) async {
  if (elo >= engine.minElo) {
    final r = await engine.search(position, movetimeMs: movetimeMs, limitElo: elo);
    return r.bestMove;
  }
  final r = await engine.search(position, movetimeMs: movetimeMs, multiPv: 10);
  if (r.lines.isEmpty) return r.bestMove;
  return sampleMove(r.lines, temperatureFor(elo, engine.minElo), rng);
}
