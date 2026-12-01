import 'dart:async';

/// A raw line-based connection to a UCI chess engine.
abstract class UciTransport {
  Stream<String> get lines;
  void send(String command);
  Future<void> dispose();
}

/// One principal variation reported by the engine.
///
/// Scores are from the point of view of the side to move.
class PvLine {
  const PvLine({required this.depth, this.cp, this.mate, required this.pv});

  final int depth;
  final int? cp;
  final int? mate;
  final List<String> pv;

  String get move => pv.first;

  /// Score in centipawns, with mates mapped to large values.
  int get score {
    final m = mate;
    if (m != null) return m > 0 ? 10000 - m * 10 : -10000 - m * 10;
    return cp ?? 0;
  }
}

class SearchResult {
  const SearchResult({required this.bestMove, required this.lines, this.byMove = const {}});

  /// The engine's chosen move, or null when the position has no legal move.
  final String? bestMove;

  /// Lines ordered best first.
  final List<PvLine> lines;

  /// The deepest line seen for each first move. When time runs out part way
  /// through a depth, [lines] can name one move twice and drop another; this
  /// does not.
  final Map<String, PvLine> byMove;
}

/// Serialises searches on a single UCI engine.
///
/// The engine can be shut down with [suspend] and comes back by itself on the
/// next search, so it need not be kept running while the app is in the
/// background.
class UciEngine {
  UciEngine(this._connect);

  /// Starts the engine and returns the connection to it.
  final Future<UciTransport> Function() _connect;

  /// The running engine, or null while suspended.
  UciTransport? _transport;
  final Map<String, String> _options = {};
  StreamSubscription<String>? _sub;
  void Function(String line)? _onLine;
  Future<void> _queue = Future.value();

  String name = 'Engine';
  int minElo = 1320;
  int maxElo = 3190;

  /// Starts the engine. Completes once it is ready to search.
  Future<void> init() => _enqueue(_start);

  /// Shuts the engine down after any search in progress. The next search
  /// starts it again.
  Future<void> suspend() => _enqueue(_stop);

  Future<void> dispose() => suspend();

  /// Runs [task] after everything already asked of the engine.
  Future<T> _enqueue<T>(Future<T> Function() task) {
    final result = _queue.then((_) => task());
    _queue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<void> _stop() async {
    final transport = _transport;
    if (transport == null) return;
    _transport = null;
    _options.clear();
    await _sub?.cancel();
    _sub = null;
    await transport.dispose();
  }

  Future<void> _start() async {
    if (_transport != null) return;
    final transport = _transport = await _connect();
    _sub = transport.lines.listen((l) => _onLine?.call(l.trim()));
    await _exchange('uci', (line) {
      if (line.startsWith('id name ')) name = line.substring(8);
      if (line.startsWith('option name UCI_Elo ')) {
        final min = RegExp(r'min (\d+)').firstMatch(line);
        final max = RegExp(r'max (\d+)').firstMatch(line);
        if (min != null) minElo = int.parse(min.group(1)!);
        if (max != null) maxElo = int.parse(max.group(1)!);
      }
      return line == 'uciok';
    });
    await _exchange('isready', (line) => line == 'readyok');
  }

  Future<void> _exchange(String command, bool Function(String) isDone) {
    final done = Completer<void>();
    _onLine = (line) {
      if (!done.isCompleted && isDone(line)) done.complete();
    };
    _transport!.send(command);
    return done.future.timeout(const Duration(seconds: 20)).whenComplete(() => _onLine = null);
  }

  void _setOption(String name, String value) {
    if (_options[name] == value) return;
    _options[name] = value;
    _transport!.send('setoption name $name value $value');
  }

  /// Runs a search on [position], a UCI `position` command argument such as
  /// `startpos moves e2e4` or `fen <fen>`.
  ///
  /// With [limitElo] the engine plays at reduced strength; otherwise it
  /// searches at full strength.
  Future<SearchResult> search(
    String position, {
    required int movetimeMs,
    int multiPv = 1,
    int? limitElo,
    List<String>? searchMoves,
  }) {
    return _enqueue(() async {
      await _start();
      return _search(position, movetimeMs, multiPv, limitElo, searchMoves);
    });
  }

  Future<SearchResult> _search(
    String position,
    int movetimeMs,
    int multiPv,
    int? limitElo,
    List<String>? searchMoves,
  ) async {
    _setOption('UCI_LimitStrength', limitElo != null ? 'true' : 'false');
    if (limitElo != null) _setOption('UCI_Elo', '${limitElo.clamp(minElo, maxElo)}');
    _setOption('MultiPV', '$multiPv');

    final lines = <int, PvLine>{};
    final byMove = <String, PvLine>{};
    String? best;
    _transport!.send('position $position');
    final moves = searchMoves == null ? '' : ' searchmoves ${searchMoves.join(' ')}';
    await _exchange('go movetime $movetimeMs$moves', (line) {
      if (line.startsWith('info ')) {
        final parsed = parseInfo(line);
        if (parsed != null) {
          lines[parsed.$1] = parsed.$2;
          byMove[parsed.$2.move] = parsed.$2;
        }
        return false;
      }
      if (line.startsWith('bestmove')) {
        final parts = line.split(' ');
        if (parts.length > 1 && parts[1] != '(none)') best = parts[1];
        return true;
      }
      return false;
    });
    final ordered = (lines.keys.toList()..sort()).map((k) => lines[k]!).toList();
    return SearchResult(bestMove: best, lines: ordered, byMove: byMove);
  }
}

/// Parses a UCI `info` line into (multipv index, line). Returns null for lines
/// without an exact score and a pv.
(int, PvLine)? parseInfo(String line) {
  final t = line.split(RegExp(r'\s+'));
  int? depth, cp, mate;
  var multipv = 1;
  List<String>? pv;
  for (var i = 1; i < t.length; i++) {
    switch (t[i]) {
      case 'depth':
        depth = int.tryParse(t[++i]);
      case 'multipv':
        multipv = int.tryParse(t[++i]) ?? 1;
      case 'score':
        final kind = t[++i];
        final value = int.tryParse(t[++i]);
        if (kind == 'cp') cp = value;
        if (kind == 'mate') mate = value;
      case 'lowerbound' || 'upperbound':
        return null;
      case 'pv':
        pv = t.sublist(i + 1);
        i = t.length;
    }
  }
  if (depth == null || pv == null || pv.isEmpty || (cp == null && mate == null)) return null;
  return (multipv, PvLine(depth: depth, cp: cp, mate: mate, pv: pv));
}
