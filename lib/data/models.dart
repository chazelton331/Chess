import '../coach/judgment.dart';

/// One half-move. The coaching fields are only set for the player's moves.
class MoveRecord {
  const MoveRecord({
    required this.san,
    required this.uci,
    this.judgment,
    this.drop,
    this.best,
    this.phase,
    this.warned = false,
  });

  final String san;
  final String uci;
  final Judgment? judgment;

  /// Win-percent points given away compared with the best move.
  final double? drop;

  /// The engine's preferred move, in UCI notation.
  final String? best;
  final GamePhase? phase;

  /// Played despite a blunder warning.
  final bool warned;

  bool get isUserMove => judgment != null;

  Map<String, dynamic> toJson() => {
    's': san,
    'u': uci,
    if (judgment != null) 'j': judgment!.index,
    if (drop != null) 'd': double.parse(drop!.toStringAsFixed(1)),
    if (best != null) 'b': best,
    if (phase != null) 'p': phase!.index,
    if (warned) 'w': true,
  };

  factory MoveRecord.fromJson(Map<String, dynamic> j) => MoveRecord(
    san: j['s'] as String,
    uci: j['u'] as String,
    judgment: j['j'] == null ? null : Judgment.values[j['j'] as int],
    drop: (j['d'] as num?)?.toDouble(),
    best: j['b'] as String?,
    phase: j['p'] == null ? null : GamePhase.values[j['p'] as int],
    warned: j['w'] == true,
  );
}

enum GameResult {
  win('Win', 1, 'Won'),
  draw('Draw', 0.5, 'Drew'),
  loss('Loss', 0, 'Lost');

  const GameResult(this.label, this.score, this.verb);
  final String label;
  final double score;
  final String verb;
}

class GameRecord {
  const GameRecord({
    required this.id,
    required this.date,
    required this.userIsWhite,
    required this.result,
    required this.ending,
    required this.botElo,
    required this.ratingBefore,
    required this.ratingAfter,
    required this.moves,
    this.hints = 0,
    this.takebacks = 0,
  });

  final String id;
  final DateTime date;
  final bool userIsWhite;
  final GameResult result;

  /// How the game ended, e.g. "checkmate" or "resignation".
  final String ending;
  final int botElo;
  final double ratingBefore;
  final double ratingAfter;
  final List<MoveRecord> moves;
  final int hints;
  final int takebacks;

  Iterable<MoveRecord> get userMoves => moves.where((m) => m.isUserMove);

  int count(Judgment j) => userMoves.where((m) => m.judgment == j).length;

  /// Average move accuracy, 0-100, or null if the player made no moves.
  double? get accuracy {
    final drops = userMoves.map((m) => m.drop ?? 0).toList();
    if (drops.isEmpty) return null;
    return drops.map(moveAccuracy).reduce((a, b) => a + b) / drops.length;
  }

  String get pgnResult => switch (result) {
    GameResult.draw => '1/2-1/2',
    GameResult.win => userIsWhite ? '1-0' : '0-1',
    GameResult.loss => userIsWhite ? '0-1' : '1-0',
  };

  /// The game as PGN, with the player called [player].
  String pgnAs(String player) {
    final bot = 'Stockfish ($botElo)';
    final d = date.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    final b = StringBuffer()
      ..writeln('[Event "Knightly practice"]')
      ..writeln('[Date "${d.year}.${two(d.month)}.${two(d.day)}"]')
      ..writeln('[White "${userIsWhite ? player : bot}"]')
      ..writeln('[Black "${userIsWhite ? bot : player}"]')
      ..writeln('[Result "$pgnResult"]')
      ..writeln('[WhiteElo "${userIsWhite ? ratingBefore.round() : botElo}"]')
      ..writeln('[BlackElo "${userIsWhite ? botElo : ratingBefore.round()}"]')
      ..writeln('[Termination "$ending"]')
      ..writeln();
    for (var i = 0; i < moves.length; i++) {
      if (i.isEven) b.write('${i ~/ 2 + 1}. ');
      b.write('${moves[i].san} ');
    }
    b.writeln(pgnResult);
    return b.toString();
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date.toUtc().toIso8601String(),
    'white': userIsWhite,
    'result': result.name,
    'ending': ending,
    'botElo': botElo,
    'ratingBefore': double.parse(ratingBefore.toStringAsFixed(1)),
    'ratingAfter': double.parse(ratingAfter.toStringAsFixed(1)),
    'hints': hints,
    'takebacks': takebacks,
    'moves': [for (final m in moves) m.toJson()],
  };

  factory GameRecord.fromJson(Map<String, dynamic> j) => GameRecord(
    id: j['id'] as String,
    date: DateTime.parse(j['date'] as String),
    userIsWhite: j['white'] as bool,
    result: GameResult.values.byName(j['result'] as String),
    ending: j['ending'] as String? ?? '',
    botElo: j['botElo'] as int,
    ratingBefore: (j['ratingBefore'] as num).toDouble(),
    ratingAfter: (j['ratingAfter'] as num).toDouble(),
    hints: j['hints'] as int? ?? 0,
    takebacks: j['takebacks'] as int? ?? 0,
    moves: [for (final m in j['moves'] as List) MoveRecord.fromJson(m as Map<String, dynamic>)],
  );
}

/// A game in progress, saved after every move so it survives the app closing.
class SavedGame {
  const SavedGame({
    required this.userIsWhite,
    required this.botElo,
    required this.moves,
    this.hints = 0,
    this.takebacks = 0,
  });

  final bool userIsWhite;
  final int botElo;
  final List<MoveRecord> moves;
  final int hints;
  final int takebacks;

  Map<String, dynamic> toJson() => {
    'white': userIsWhite,
    'botElo': botElo,
    'hints': hints,
    'takebacks': takebacks,
    'moves': [for (final m in moves) m.toJson()],
  };

  factory SavedGame.fromJson(Map<String, dynamic> j) => SavedGame(
    userIsWhite: j['white'] as bool,
    botElo: j['botElo'] as int,
    hints: j['hints'] as int? ?? 0,
    takebacks: j['takebacks'] as int? ?? 0,
    moves: [for (final m in j['moves'] as List) MoveRecord.fromJson(m as Map<String, dynamic>)],
  );
}

enum WarnLevel {
  off('Off'),
  blunders('Blunders'),
  mistakes('Mistakes too');

  const WarnLevel(this.label);
  final String label;

  bool warnsAbout(Judgment j) => switch (this) {
    off => false,
    blunders => j == Judgment.blunder,
    mistakes => j == Judgment.blunder || j == Judgment.mistake,
  };
}

enum SideChoice {
  white('White'),
  random('Random'),
  black('Black');

  const SideChoice(this.label);
  final String label;
}

class Settings {
  const Settings({
    this.challenge = 100,
    this.warnLevel = WarnLevel.blunders,
    this.side = SideChoice.random,
    this.moveScores = true,
  });

  /// Elo points the opponent is set above the player's rating.
  final int challenge;
  final WarnLevel warnLevel;
  final SideChoice side;

  /// Show how good each move of a picked-up piece is, on the board.
  final bool moveScores;

  Settings copyWith({int? challenge, WarnLevel? warnLevel, SideChoice? side, bool? moveScores}) =>
      Settings(
        challenge: challenge ?? this.challenge,
        warnLevel: warnLevel ?? this.warnLevel,
        side: side ?? this.side,
        moveScores: moveScores ?? this.moveScores,
      );

  Map<String, dynamic> toJson() => {
    'challenge': challenge,
    'warnLevel': warnLevel.name,
    'side': side.name,
    'moveScores': moveScores,
  };

  factory Settings.fromJson(Map<String, dynamic> j) => Settings(
    challenge: j['challenge'] as int? ?? 100,
    warnLevel: WarnLevel.values.asNameMap()[j['warnLevel']] ?? WarnLevel.blunders,
    side: SideChoice.values.asNameMap()[j['side']] ?? SideChoice.random,
    moveScores: j['moveScores'] as bool? ?? true,
  );
}
