import '../data/models.dart';
import 'judgment.dart';

class Record {
  const Record(this.wins, this.draws, this.losses);
  final int wins, draws, losses;

  int get total => wins + draws + losses;
  double? get scorePercent => total == 0 ? null : 100 * (wins + draws / 2) / total;

  factory Record.of(Iterable<GameRecord> games) {
    var w = 0, d = 0, l = 0;
    for (final g in games) {
      switch (g.result) {
        case GameResult.win:
          w++;
        case GameResult.draw:
          d++;
        case GameResult.loss:
          l++;
      }
    }
    return Record(w, d, l);
  }
}

/// Number of games won in a row up to the most recent one.
int winStreak(List<GameRecord> games) =>
    games.reversed.takeWhile((g) => g.result == GameResult.win).length;

double? _averageAccuracy(Iterable<GameRecord> games) {
  final values = [for (final g in games) ?g.accuracy];
  return values.isEmpty ? null : values.reduce((a, b) => a + b) / values.length;
}

/// Plain-language observations about the player's games, most useful first.
List<String> insights(List<GameRecord> games) {
  if (games.length < 3) {
    return ['Play a few more games and your patterns will show up here.'];
  }
  final out = <String>[];

  // Where the serious errors happen.
  final byPhase = {for (final p in GamePhase.values) p: 0};
  final movesByPhase = {for (final p in GamePhase.values) p: 0};
  for (final m in games.expand((g) => g.userMoves)) {
    final p = m.phase;
    if (p == null) continue;
    movesByPhase[p] = movesByPhase[p]! + 1;
    if (m.judgment == Judgment.blunder || m.judgment == Judgment.mistake) {
      byPhase[p] = byPhase[p]! + 1;
    }
  }
  final errors = byPhase.values.reduce((a, b) => a + b);
  if (errors >= 5) {
    GamePhase? worst;
    var worstRate = 0.0;
    for (final p in GamePhase.values) {
      if (movesByPhase[p]! < 10) continue;
      final rate = byPhase[p]! / movesByPhase[p]!;
      if (rate > worstRate) {
        worstRate = rate;
        worst = p;
      }
    }
    if (worst != null) {
      final advice = switch (worst) {
        GamePhase.opening => 'Develop pieces and castle before starting anything sharp.',
        GamePhase.middlegame =>
          'Before each move, check what your opponent can capture or attack next.',
        GamePhase.endgame => 'Slow down when few pieces are left; every pawn and tempo counts.',
      };
      out.add(
        'You make a mistake or blunder on ${(worstRate * 100).round()}% of your '
        '${worst.label} moves, more than in any other phase. $advice',
      );
    }
  }

  final white = Record.of(games.where((g) => g.userIsWhite));
  final black = Record.of(games.where((g) => !g.userIsWhite));
  final ws = white.scorePercent, bs = black.scorePercent;
  if (white.total >= 3 && black.total >= 3 && ws != null && bs != null && (ws - bs).abs() >= 15) {
    final weaker = ws < bs ? 'White' : 'Black';
    out.add(
      'You score ${ws.round()}% as White and ${bs.round()}% as Black. '
      'Try playing $weaker more often to even that out.',
    );
  }

  if (games.length >= 10) {
    final recent = _averageAccuracy(games.skip(games.length - 5));
    final earlier = _averageAccuracy(games.take(games.length - 5));
    if (recent != null && earlier != null && (recent - earlier).abs() >= 2) {
      out.add(
        recent > earlier
            ? 'Your accuracy over the last 5 games is ${recent.round()}%, up from ${earlier.round()}% before.'
            : 'Your accuracy over the last 5 games is ${recent.round()}%, down from ${earlier.round()}% before.',
      );
    }
  }

  final ignored = games.expand((g) => g.userMoves).where((m) => m.warned).length;
  if (ignored >= 3) {
    out.add(
      'You played on through $ignored blunder warnings. '
      'When one appears, look for the reply it shows before deciding.',
    );
  }

  final resigned = games.where((g) => g.ending == 'resignation').length;
  if (resigned >= 3 && resigned * 2 >= games.where((g) => g.result == GameResult.loss).length) {
    out.add(
      'Most of your losses are resignations. Playing lost positions out is good defensive practice.',
    );
  }

  if (out.isEmpty) out.add('No clear weak spot yet. Keep playing and this will fill in.');
  return out;
}
