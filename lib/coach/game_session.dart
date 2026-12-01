import 'dart:async';
import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../engine/uci_engine.dart';
import 'bot.dart';
import 'chess_utils.dart';
import 'judgment.dart';

enum SessionPhase { userTurn, checking, warning, botThinking, over }

/// A move the player tried that the coach wants them to reconsider.
class MoveWarning {
  const MoveWarning({
    required this.move,
    required this.judgment,
    required this.drop,
    required this.chanceBefore,
    required this.chanceAfter,
    required this.best,
    required this.bestLine,
    required this.reply,
    required this.mateIn,
  });

  final Move move;
  final Judgment judgment;
  final double drop;

  /// The player's winning chances (0-100) with the best move, and with this one.
  final double chanceBefore;
  final double chanceAfter;

  /// The engine's preferred move instead, in UCI notation.
  final String best;

  /// The play the engine expects after [best], starting with it.
  final List<String> bestLine;

  /// The opponent's strongest answer to [move], in UCI notation.
  final String? reply;

  /// Set when [move] allows a forced mate in this many moves.
  final int? mateIn;
}

/// Bot Elo for a player rated [rating] with [challenge] points of handicap.
int botEloFor(double rating, int challenge, int engineMaxElo) =>
    (((rating + challenge) / 25).round() * 25).clamp(minBotElo, engineMaxElo);

/// One game against the bot, with the coach watching the player's moves.
class GameSession extends ChangeNotifier {
  GameSession._(this._engine, this._store, this._rng, this.userSide, this.botElo)
    : _playerId = _store.activeId;

  /// Starts a new game.
  factory GameSession.start(UciEngine engine, AppStore store, {Random? rng}) {
    rng ??= Random();
    final side = switch (store.settings.side) {
      SideChoice.white => Side.white,
      SideChoice.black => Side.black,
      SideChoice.random => rng.nextBool() ? Side.white : Side.black,
    };
    final elo = botEloFor(store.rating, store.settings.challenge, engine.maxElo);
    return GameSession._(engine, store, rng, side, elo).._begin();
  }

  /// Picks up a game saved by an earlier run of the app.
  factory GameSession.resume(UciEngine engine, AppStore store, SavedGame saved, {Random? rng}) {
    final s = GameSession._(
      engine,
      store,
      rng ?? Random(),
      saved.userIsWhite ? Side.white : Side.black,
      saved.botElo,
    );
    s._positions = replay(saved.moves.map((m) => m.uci));
    s._moves.addAll(saved.moves.take(s._positions.length - 1));
    s._hints = saved.hints;
    s._takebacks = saved.takebacks;
    return s.._begin();
  }

  final UciEngine _engine;
  final AppStore _store;

  /// Whose game this is. The game keeps saving to this player even if the
  /// app is handed to someone else while a move is being worked out.
  final String _playerId;
  final Random _rng;
  final Side userSide;
  final int botElo;

  /// Thinking time for the coach's look at each position, and for the bot.
  static const analysisMs = 700;
  static const checkMs = 350;
  static const botMs = 300;
  static const scoreMs = 300;

  List<Position> _positions = [Chess.initial];
  final List<MoveRecord> _moves = [];
  int _hints = 0;
  int _takebacks = 0;

  /// Bumped whenever the game is rewound or ended, so that engine results
  /// that arrive afterwards are dropped.
  int _generation = 0;
  Future<SearchResult>? _analysis;
  bool _disposed = false;

  SessionPhase phase = SessionPhase.botThinking;
  MoveWarning? warning;

  /// The player's chance of winning from the current position, 0 to 100, as
  /// the engine sees it with both sides playing well. Updated after each move.
  double winChance = 50;
  String? hint;
  List<String> _hintLine = const [];

  Square? _scoreFrom;
  final Map<Square, Map<Square, MoveScore>> _scoreCache = {};

  /// The engine's view of each move of the piece the player has picked up,
  /// by the square the piece would land on. Empty until worked out.
  Map<Square, MoveScore> get moveScores =>
      phase == SessionPhase.userTurn && _store.settings.moveScores
      ? _scoreCache[_scoreFrom] ?? const {}
      : const {};

  /// Tells the session which of their pieces the player has picked up, or
  /// null when they put it down, so that its moves can be scored.
  Future<void> selectPiece(Square? from) => _guard((generation) async {
    _scoreFrom = from;
    _notify();
    if (from == null || phase != SessionPhase.userTurn || !_store.settings.moveScores) return;
    if (_scoreCache.containsKey(from)) return;
    final pos = position;
    final command = _positionCommand;
    final moveCount = _moves.length;
    // Engine move to landing square. A castling king lands two squares over,
    // not on the rook; a pawn reaching the last rank is scored as a queen.
    final landing = <String, Square>{};
    for (final to in pos.legalMoves[from]?.squares ?? const <Square>[]) {
      var move = NormalMove(from: from, to: to);
      if (isPromotion(pos, move)) move = move.withPromotion(Role.queen);
      final uci = uciOf(pos, move);
      landing[uci] = Square.fromName(uci.substring(2, 4));
    }
    if (landing.isEmpty) return;
    bool stale() => generation != _generation || moveCount != _moves.length;
    final analysis = await _analysis!;
    if (stale()) return;
    final r = await _engine.search(
      command,
      movetimeMs: (200 + 20 * landing.length).clamp(scoreMs, 2 * scoreMs),
      multiPv: landing.length,
      searchMoves: landing.keys.toList(),
    );
    if (stale()) return;
    // The turn's own, deeper look decides the moves it covered, so that a
    // badge and a warning never disagree about them.
    final lines = {...r.byMove, for (final l in analysis.lines) l.move: l};
    final best = analysis.lines.firstOrNull?.score ?? r.lines.firstOrNull?.score ?? 0;
    _scoreCache[from] = {
      for (final MapEntry(key: uci, value: to) in landing.entries)
        if (lines[uci] case final line?)
          to: MoveScore(
            score: line.score,
            mate: line.mate,
            judgment: judge(max(0.0, winPercent(best) - winPercent(line.score))),
          ),
    };
    _notify();
  });

  /// The hinted move and the next couple of moves the engine expects after
  /// it, in standard notation. Shows why a surprising hint works.
  List<String> get hintLine {
    if (hint == null) return const [];
    final out = <String>[];
    var pos = position;
    for (final uci in _hintLine.take(3)) {
      final move = moveFromUci(pos, uci);
      if (move == null) break;
      final String san;
      (pos, san) = pos.makeSan(move);
      out.add(san);
    }
    return out;
  }

  GameRecord? finished;
  Object? error;

  Position get position => _positions.last;
  List<MoveRecord> get moves => List.unmodifiable(_moves);
  int get hints => _hints;
  int get takebacks => _takebacks;
  bool get canTakeBack =>
      (phase == SessionPhase.userTurn || phase == SessionPhase.warning) &&
      _moves.any((m) => m.isUserMove);

  /// The player's move while the coach is still looking at it.
  Move? _tentative;

  /// The position to draw, including a move the coach has not let through yet.
  Position get shownPosition {
    final t = _tentative;
    return t == null ? position : position.play(t);
  }

  Move? get shownLastMove => _tentative ?? (_moves.isEmpty ? null : Move.parse(_moves.last.uci));

  String get _positionCommand =>
      _moves.isEmpty ? 'startpos' : 'startpos moves ${_moves.map((m) => m.uci).join(' ')}';

  SavedGame get _saved => SavedGame(
    userIsWhite: userSide == Side.white,
    botElo: botElo,
    moves: List.of(_moves),
    hints: _hints,
    takebacks: _takebacks,
  );

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }

  void _begin() {
    if (_checkGameOver()) return;
    if (position.turn == userSide) {
      _beginUserTurn();
    } else {
      _botMove();
    }
  }

  void _beginUserTurn() {
    phase = SessionPhase.userTurn;
    _scoreFrom = null;
    _scoreCache.clear();
    final generation = _generation;
    final moveCount = _moves.length;
    _analysis = _engine.search(_positionCommand, movetimeMs: analysisMs, multiPv: 3)
      ..then((r) {
        final best = r.lines.firstOrNull;
        // Skip if the game moved on while the engine was looking.
        if (best == null || generation != _generation || moveCount != _moves.length) return;
        winChance = winPercent(best.score);
        _notify();
      }).ignore();
    _notify();
  }

  Future<void> _guard(Future<void> Function(int generation) body) async {
    final generation = _generation;
    try {
      await body(generation);
    } on Object catch (e) {
      if (generation != _generation) return;
      error = e;
      _notify();
    }
  }

  /// Called when the player makes a move on the board.
  Future<void> userMove(Move move) => _guard((generation) async {
    if (phase != SessionPhase.userTurn || !position.isLegal(move)) return;
    phase = SessionPhase.checking;
    _scoreFrom = null;
    _tentative = move;
    hint = null;
    _notify();

    final pos = position;
    final command = _positionCommand;
    final uci = uciOf(pos, move);
    final analysis = await _analysis!;
    if (generation != _generation) return;
    final best = analysis.lines.first;
    var played = analysis.lines.where((l) => l.move == uci).firstOrNull;
    if (played == null) {
      final r = await _engine.search(command, movetimeMs: checkMs, searchMoves: [uci]);
      if (generation != _generation) return;
      played = r.lines.firstOrNull;
    }
    final drop = played == null ? 0.0 : max(0.0, winPercent(best.score) - winPercent(played.score));
    _lastBestChance = winPercent(best.score);
    final judgment = judge(drop);
    final record = MoveRecord(
      san: pos.makeSan(move).$2,
      uci: uci,
      judgment: judgment,
      drop: drop,
      best: best.move,
      phase: phaseOf(pos),
    );

    if (_store.settings.warnLevel.warnsAbout(judgment)) {
      final mate = played?.mate;
      _pending = record;
      warning = MoveWarning(
        move: move,
        judgment: judgment,
        drop: drop,
        chanceBefore: winPercent(best.score),
        chanceAfter: winPercent(best.score) - drop,
        best: best.move,
        bestLine: best.pv,
        reply: played != null && played.pv.length > 1 ? played.pv[1] : null,
        mateIn: mate != null && mate < 0 ? -mate : null,
      );
      phase = SessionPhase.warning;
      _notify();
      return;
    }
    await _commitUserMove(move, record);
  });

  MoveRecord? _pending;

  /// Winning chances with the best move in the position being checked.
  double? _lastBestChance;

  /// Plays the move the coach warned about.
  Future<void> playAnyway() => _guard((_) async {
    final w = warning, record = _pending;
    if (phase != SessionPhase.warning || w == null || record == null) return;
    warning = null;
    _tentative = null;
    _pending = null;
    await _commitUserMove(
      w.move,
      MoveRecord(
        san: record.san,
        uci: record.uci,
        judgment: record.judgment,
        drop: record.drop,
        best: record.best,
        phase: record.phase,
        warned: true,
      ),
    );
  });

  /// Withdraws the move the coach warned about. With [showBetter] the
  /// engine's preferred move is revealed, which counts as a hint.
  void reconsider({bool showBetter = false}) {
    final w = warning;
    if (phase != SessionPhase.warning || w == null) return;
    if (showBetter) {
      hint = w.best;
      _hintLine = w.bestLine;
      _hints++;
    }
    warning = null;
    _tentative = null;
    _pending = null;
    phase = SessionPhase.userTurn;
    _notify();
  }

  Future<void> _commitUserMove(Move move, MoveRecord record) async {
    _tentative = null;
    final before = record.best == null ? null : _lastBestChance;
    if (before != null) winChance = (before - (record.drop ?? 0)).clamp(0, 100);
    _positions.add(position.play(move));
    _moves.add(record);
    if (_checkGameOver()) return;
    await _botMove();
  }

  Future<void> _botMove() => _guard((generation) async {
    phase = SessionPhase.botThinking;
    _notify();
    unawaited(_store.saveCurrent(_saved, player: _playerId));
    final pos = position;
    // A short pause so the reply does not land the instant the piece is dropped.
    final results = await Future.wait([
      pickBotMove(_engine, _positionCommand, botElo, _rng, movetimeMs: botMs),
      Future<String?>.delayed(const Duration(milliseconds: 500)),
    ]);
    if (generation != _generation) return;
    final uci = results.first;
    final move = uci == null ? null : moveFromUci(pos, uci);
    if (move == null) throw StateError('The engine returned no legal move ($uci).');
    _positions.add(pos.play(move));
    _moves.add(MoveRecord(san: pos.makeSan(move).$2, uci: uciOf(pos, move)));
    unawaited(_store.saveCurrent(_saved, player: _playerId));
    if (_checkGameOver()) return;
    _beginUserTurn();
  });

  /// Reveals the engine's preferred move for the current position.
  Future<void> showHint() => _guard((generation) async {
    if (phase != SessionPhase.userTurn || hint != null) return;
    final analysis = await _analysis!;
    if (generation != _generation || phase != SessionPhase.userTurn) return;
    hint = analysis.lines.firstOrNull?.move;
    _hintLine = analysis.lines.firstOrNull?.pv ?? const [];
    _hints++;
    _notify();
  });

  /// Undoes the player's last move, and the bot's reply to it.
  void takeBack() {
    if (!canTakeBack) return;
    _generation++;
    warning = null;
    _tentative = null;
    _pending = null;
    hint = null;
    if (phase == SessionPhase.userTurn) {
      while (_moves.isNotEmpty) {
        _positions.removeLast();
        if (_moves.removeLast().isUserMove) break;
      }
    }
    _takebacks++;
    unawaited(_store.saveCurrent(_saved, player: _playerId));
    _beginUserTurn();
  }

  Future<void> resign() async {
    if (phase == SessionPhase.over) return;
    await _finish(GameResult.loss, 'resignation');
  }

  /// Ends the game if the position on the board is decisive or drawn.
  bool _checkGameOver() {
    final pos = position;
    GameResult? result;
    var ending = '';
    if (pos.isCheckmate) {
      result = pos.turn == userSide ? GameResult.loss : GameResult.win;
      ending = 'checkmate';
    } else if (pos.isStalemate) {
      (result, ending) = (GameResult.draw, 'stalemate');
    } else if (pos.isInsufficientMaterial) {
      (result, ending) = (GameResult.draw, 'insufficient material');
    } else if (pos.halfmoves >= 100) {
      (result, ending) = (GameResult.draw, 'fifty-move rule');
    } else {
      final key = repetitionKey(pos);
      if (_positions.where((p) => repetitionKey(p) == key).length >= 3) {
        (result, ending) = (GameResult.draw, 'threefold repetition');
      }
    }
    if (result == null) return false;
    unawaited(_finish(result, ending));
    return true;
  }

  Future<void> _finish(GameResult result, String ending) async {
    _generation++;
    warning = null;
    _tentative = null;
    _pending = null;
    hint = null;
    phase = SessionPhase.over;
    winChance = result.score * 100;
    _notify();
    finished = await _store.finishGame(
      game: _saved,
      result: result,
      ending: ending,
      player: _playerId,
    );
    _notify();
  }
}
