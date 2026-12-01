import 'dart:math';

/// How a move compares with the engine's best move.
enum Judgment {
  good('Good'),
  inaccuracy('Inaccuracy'),
  mistake('Mistake'),
  blunder('Blunder');

  const Judgment(this.label);
  final String label;
}

enum GamePhase {
  opening('opening'),
  middlegame('middlegame'),
  endgame('endgame');

  const GamePhase(this.label);
  final String label;
}

/// Chance of winning (0-100) for the side with a [cp] centipawn advantage.
/// Same curve lichess uses.
double winPercent(int cp) => 50 + 50 * (2 / (1 + exp(-0.00368208 * cp)) - 1);

/// Classifies a move by how many win-percent points it gave away.
Judgment judge(double drop) {
  if (drop >= 15) return Judgment.blunder;
  if (drop >= 10) return Judgment.mistake;
  if (drop >= 5) return Judgment.inaccuracy;
  return Judgment.good;
}

/// What the engine makes of one possible move, from the mover's side.
class MoveScore {
  const MoveScore({required this.score, this.mate, required this.judgment});

  /// Centipawns the mover is ahead by after the move, with best play.
  final int score;

  /// Moves until mate, when one is forced: positive if the mover gives it.
  final int? mate;

  /// How the move compares with the best one available.
  final Judgment judgment;

  /// Short form for a badge: pawns ahead or behind, such as `+0.8`, `-6.4`
  /// or `+12`, or `M3` and `-M2` for a forced mate.
  String get label {
    final m = mate;
    if (m != null) return m > 0 ? 'M$m' : '-M${-m}';
    final pawns = score / 100;
    final text = pawns.abs() >= 9.95 ? '${pawns.abs().round()}' : pawns.abs().toStringAsFixed(1);
    if (text == '0.0') return text;
    return '${pawns < 0 ? '-' : '+'}$text';
  }
}

/// Accuracy (0-100) of one move that gave away [drop] win-percent points.
double moveAccuracy(double drop) =>
    (103.1668 * exp(-0.04354 * drop) - 3.1669).clamp(0, 100).toDouble();

/// Expected score of a [rating] player against [opponent].
double expectedScore(double rating, num opponent) => 1 / (1 + pow(10, (opponent - rating) / 400));

/// New rating after a game.
///
/// Early games move the rating faster so it finds the player's level quickly.
/// So does a run of wins or of losses: with [streak] results the same in a
/// row (counting this one), the rating is clearly off and each further game
/// moves it more, up to three times the usual step.
double updatedRating(double rating, int opponent, double score, int gamesPlayed, {int streak = 1}) {
  final k = (gamesPlayed < 10 ? 40.0 : 20.0) * (1 + (streak - 2) * 0.5).clamp(1.0, 3.0);
  return max(100, rating + k * (score - expectedScore(rating, opponent)));
}
