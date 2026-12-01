import 'package:chessground/chessground.dart' show Annotation;
import 'package:dartchess/dartchess.dart' show Move, NormalMove, Square;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../coach/chess_utils.dart';
import '../coach/game_session.dart';
import '../coach/insights.dart';
import '../coach/judgment.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../engine/uci_engine.dart';
import 'board_view.dart';
import 'effects.dart';
import 'players_sheet.dart';
import 'review_screen.dart';

class PlayScreen extends StatefulWidget {
  const PlayScreen({super.key, required this.store, required this.engine});

  final AppStore store;
  final UciEngine engine;

  @override
  State<PlayScreen> createState() => _PlayScreenState();
}

class _PlayScreenState extends State<PlayScreen> {
  GameSession? _session;
  int _seenMoves = 0;
  SessionPhase? _seenPhase;

  /// The player whose game is on screen.
  late String _playerId = widget.store.activeId;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_followPlayer);
    _resume();
  }

  /// Picks up the current player's unfinished game, if they have one.
  void _resume() {
    final saved = widget.store.current;
    if (saved != null) _watch(GameSession.resume(widget.engine, widget.store, saved));
  }

  /// When the app is handed to another player, puts the game on screen away
  /// (it is saved after every move) and brings back theirs.
  void _followPlayer() {
    if (widget.store.activeId == _playerId) return;
    _playerId = widget.store.activeId;
    setState(() {
      _session?.dispose();
      _session = null;
      _resume();
    });
  }

  void _watch(GameSession session) {
    _session?.dispose();
    _session = session..addListener(_feedback);
    _seenMoves = session.moves.length;
    _seenPhase = session.phase;
  }

  /// A tap of vibration for each move, and a firmer one for warnings and the
  /// end of the game.
  void _feedback() {
    final s = _session;
    if (s == null) return;
    if (s.phase != _seenPhase) {
      if (s.phase == SessionPhase.warning) HapticFeedback.heavyImpact();
      if (s.phase == SessionPhase.over) HapticFeedback.mediumImpact();
    } else if (s.moves.length > _seenMoves) {
      // Captures land harder than quiet moves.
      if (s.moves.last.san.contains('x')) {
        HapticFeedback.mediumImpact();
      } else {
        HapticFeedback.lightImpact();
      }
    }
    _seenMoves = s.moves.length;
    _seenPhase = s.phase;
  }

  @override
  void dispose() {
    widget.store.removeListener(_followPlayer);
    _session?.dispose();
    super.dispose();
  }

  void _start() {
    setState(() => _watch(GameSession.start(widget.engine, widget.store)));
  }

  void _close() {
    setState(() {
      _session?.dispose();
      _session = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      child: session == null
          ? ListenableBuilder(
              key: const ValueKey('new'),
              listenable: widget.store,
              builder: (context, _) =>
                  _NewGame(store: widget.store, engine: widget.engine, onStart: _start),
            )
          : ListenableBuilder(
              key: ObjectKey(session),
              listenable: session,
              builder: (context, _) =>
                  _Game(session: session, store: widget.store, onNewGame: _start, onClose: _close),
            ),
    );
  }
}

class _NewGame extends StatelessWidget {
  const _NewGame({required this.store, required this.engine, required this.onStart});

  final AppStore store;
  final UciEngine engine;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final settings = store.settings;
    final botElo = botEloFor(store.rating, settings.challenge, engine.maxElo);
    final chance = (expectedScore(store.rating, botElo) * 100).round();
    final streak = winStreak(store.games);
    final record = Record.of(store.games);
    const onCard = Colors.white;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GlowCard(
              child: Column(
                children: [
                  PopIn(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Image.asset('assets/icon.png', width: 84, height: 84),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Tooltip(
                    message: 'Change player',
                    child: Material(
                      color: Colors.white.withValues(alpha: 0.14),
                      shape: const StadiumBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => showPlayersSheet(context, store),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.person_outline, size: 18, color: onCard),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  store.active.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: onCard,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Icon(Icons.swap_horiz, size: 18, color: onCard),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'YOUR RATING',
                    style: t.labelLarge?.copyWith(
                      color: onCard.withValues(alpha: 0.75),
                      letterSpacing: 2,
                    ),
                  ),
                  CountUp(
                    value: store.rating.round(),
                    from: store.games.isEmpty ? 0 : store.games.last.ratingBefore.round(),
                    style: t.displayLarge?.copyWith(color: onCard, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      if (streak >= 2)
                        _Pill(
                          icon: Icons.local_fire_department,
                          text: '$streak wins in a row',
                          color: const Color(0xFFFFB300),
                        ),
                      if (record.total > 0)
                        _Pill(
                          icon: Icons.emoji_events_outlined,
                          text: '${record.wins}W  ${record.draws}D  ${record.losses}L',
                          color: onCard,
                        ),
                    ],
                  ),
                  if (store.games.isEmpty)
                    Text(
                      'A starting guess. It finds your level over the first few games, '
                      'or set it yourself in Settings.',
                      textAlign: TextAlign.center,
                      style: t.bodyMedium?.copyWith(color: onCard.withValues(alpha: 0.85)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const _Avatar(icon: Icons.smart_toy_outlined),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Next up: Stockfish $botElo', style: t.titleMedium),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0, end: chance / 100),
                              duration: const Duration(milliseconds: 900),
                              curve: Curves.easeOutCubic,
                              builder: (context, v, _) =>
                                  LinearProgressIndicator(value: v, minHeight: 8),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text('You are expected to score about $chance%', style: t.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Center(
              child: SegmentedButton<SideChoice>(
                showSelectedIcon: false,
                segments: [
                  for (final s in SideChoice.values) ButtonSegment(value: s, label: Text(s.label)),
                ],
                selected: {settings.side},
                onSelectionChanged: (s) => store.updateSettings(settings.copyWith(side: s.first)),
              ),
            ),
            const SizedBox(height: 28),
            Center(
              child: Pulse(
                child: FilledButton.icon(
                  onPressed: onStart,
                  icon: const Icon(Icons.play_arrow_rounded, size: 28),
                  label: const Text('Play'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(220, 64),
                    textStyle: t.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                    elevation: 6,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(color: color, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return CircleAvatar(
      radius: 18,
      backgroundColor: c.primaryContainer,
      foregroundColor: c.onPrimaryContainer,
      child: Icon(icon, size: 20),
    );
  }
}

/// One side's name plate beside the board.
class _PlayerBar extends StatelessWidget {
  const _PlayerBar({required this.icon, required this.name, required this.lead, this.trailing});

  final IconData icon;
  final String name;

  /// Material this player is ahead by, in pawns.
  final int lead;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          _Avatar(icon: icon),
          const SizedBox(width: 10),
          Flexible(
            child: Text(name, style: t.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          if (lead > 0) ...[
            const SizedBox(width: 8),
            Text(
              '+$lead',
              style: t.labelLarge?.copyWith(color: Theme.of(context).colorScheme.primary),
            ),
          ],
          const SizedBox(width: 12),
          ?trailing,
        ],
      ),
    );
  }
}

class _Game extends StatelessWidget {
  const _Game({
    required this.session,
    required this.store,
    required this.onNewGame,
    required this.onClose,
  });

  final GameSession session;
  final AppStore store;
  final VoidCallback onNewGame;
  final VoidCallback onClose;

  String _status() {
    final s = session;
    return switch (s.phase) {
      SessionPhase.userTurn => s.position.isCheck ? 'Check. Your move.' : 'Your move',
      SessionPhase.checking => 'Checking your move…',
      SessionPhase.warning => 'Have another look',
      SessionPhase.botThinking => 'Stockfish is thinking…',
      SessionPhase.over => 'Game over',
    };
  }

  Future<void> _confirmResign(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Resign this game?'),
        content: const Text('It will count as a loss.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep playing'),
          ),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Resign')),
        ],
      ),
    );
    if (yes == true) await session.resign();
  }

  @override
  Widget build(BuildContext context) {
    final s = session;
    final t = Theme.of(context).textTheme;
    final warning = s.warning;
    final shapes = {
      ...arrowFor(s.hint, hintColor),
      if (warning != null) ...arrowFor(warning.reply, dangerColor),
    };
    final userTurn = s.phase == SessionPhase.userTurn;
    final won = s.finished?.result == GameResult.win;

    final Widget panel;
    if (s.error != null) {
      panel = _Banner(
        key: const ValueKey('error'),
        color: Theme.of(context).colorScheme.errorContainer,
        title: 'The engine stopped responding',
        body: '${s.error}\nYour game is saved. Close and reopen the app to continue it.',
      );
    } else if (warning != null) {
      panel = _WarningCard(key: const ValueKey('warning'), session: s, warning: warning);
    } else if (s.phase == SessionPhase.over) {
      panel = _ResultCard(
        key: const ValueKey('result'),
        session: s,
        store: store,
        onNewGame: onNewGame,
        onClose: onClose,
      );
    } else {
      panel = Padding(
        key: const ValueKey('controls'),
        padding: const EdgeInsets.all(12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            FilledButton.tonalIcon(
              onPressed: userTurn && s.hint == null ? s.showHint : null,
              icon: const Icon(Icons.lightbulb_outline),
              label: const Text('Hint'),
            ),
            FilledButton.tonalIcon(
              onPressed: s.canTakeBack ? s.takeBack : null,
              icon: const Icon(Icons.undo),
              label: const Text('Undo'),
            ),
            FilledButton.tonalIcon(
              onPressed: () => _confirmResign(context),
              icon: const Icon(Icons.flag_outlined),
              label: const Text('Resign'),
            ),
          ],
        ),
      );
    }

    return Stack(
      children: [
        Column(
          children: [
            _PlayerBar(
              icon: Icons.smart_toy_outlined,
              name: 'Stockfish ${s.botElo}',
              lead: materialLead(s.shownPosition, s.userSide.opposite),
              trailing: s.phase == SessionPhase.botThinking ? const ThinkingDots() : null,
            ),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: BoardView(
                    position: s.shownPosition,
                    orientation: s.userSide,
                    lastMove: s.shownLastMove,
                    player: s.userSide,
                    onMove: userTurn ? (m) => s.userMove(m) : null,
                    shapes: shapes,
                    annotations: _annotations(context),
                    scores: s.moveScores,
                    onSelect: s.selectPiece,
                  ),
                ),
              ),
            ),
            _PlayerBar(
              icon: Icons.person_outline,
              name:
                  '${store.players.length > 1 ? store.active.name : 'You'} ${store.rating.round()}',
              lead: materialLead(s.shownPosition, s.userSide),
              trailing: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Text(_status(), key: ValueKey(_status()), style: t.bodyMedium),
              ),
            ),
            _WinChanceBar(chance: s.winChance),
            _MoveList(moves: s.moves),
            if (s.hintLine.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Row(
                  children: [
                    Icon(Icons.lightbulb, size: 18, color: Theme.of(context).colorScheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.hintLine.length == 1
                            ? 'Try ${s.hintLine.first}'
                            : 'Try ${s.hintLine.first}, expecting '
                                  '${s.hintLine.skip(1).join(' then ')}',
                        style: t.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              switchInCurve: Curves.easeOutBack,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(0, 0.25),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: panel,
            ),
          ],
        ),
        if (won) const Positioned.fill(child: Confetti()),
      ],
    );
  }

  /// A badge on the square of the player's latest move saying how good it was.
  Map<Square, Annotation> _annotations(BuildContext context) {
    final s = session;
    if (s.phase == SessionPhase.checking || s.phase == SessionPhase.warning) return const {};
    final recent = s.moves.reversed.take(2).where((m) => m.isUserMove).firstOrNull;
    final move = recent == null ? null : Move.parse(recent.uci);
    if (recent == null || move is! NormalMove) return const {};
    final badge = switch (recent.judgment!) {
      Judgment.blunder => const Annotation(symbol: '??', color: Color(0xFFD32F2F)),
      Judgment.mistake => const Annotation(symbol: '?', color: Color(0xFFEF6C00)),
      Judgment.inaccuracy => const Annotation(symbol: '?!', color: Color(0xFFF9A825)),
      Judgment.good =>
        recent.uci == recent.best ? const Annotation(symbol: '★', color: Color(0xFF2E9E57)) : null,
    };
    return badge == null ? const {} : {move.to: badge};
  }
}

/// The player's chance of winning, as a bar that slides with each move.
class _WinChanceBar extends StatelessWidget {
  const _WinChanceBar({required this.chance});

  /// 0 to 100.
  final double chance;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: chance),
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) {
          // Red when losing, amber when level, green when winning.
          const amber = Color(0xFFE0A100), green = Color(0xFF2E9E57);
          final color = value < 50
              ? Color.lerp(scheme.error, amber, value / 50)!
              : Color.lerp(amber, green, (value - 50) / 50)!;
          return Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: value / 100,
                    minHeight: 10,
                    color: color,
                    backgroundColor: scheme.surfaceContainerHighest,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 112,
                child: Text(
                  '${value.round()}% to win',
                  textAlign: TextAlign.end,
                  style: t.titleSmall?.copyWith(color: color, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _MoveList extends StatelessWidget {
  const _MoveList({required this.moves});

  final List<MoveRecord> moves;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme.bodyMedium!;
    final faint = t.copyWith(color: Theme.of(context).colorScheme.outline);
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        reverse: true,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          Center(
            child: Text.rich(
              TextSpan(
                children: [
                  for (var i = 0; i < moves.length; i++) ...[
                    if (i.isEven) TextSpan(text: '${i ~/ 2 + 1}. ', style: faint),
                    TextSpan(
                      text: '${moves[i].san}${judgmentMark(moves[i].judgment)}  ',
                      style: t.copyWith(color: judgmentColor(context, moves[i].judgment)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String judgmentMark(Judgment? j) => switch (j) {
  Judgment.blunder => '??',
  Judgment.mistake => '?',
  Judgment.inaccuracy => '?!',
  _ => '',
};

Color? judgmentColor(BuildContext context, Judgment? j) => switch (j) {
  Judgment.blunder => Theme.of(context).colorScheme.error,
  Judgment.mistake => Colors.orange.shade800,
  _ => null,
};

class _Banner extends StatelessWidget {
  const _Banner({
    super.key,
    required this.color,
    required this.title,
    required this.body,
    this.actions,
    this.header,
  });

  final Color color;
  final String title;
  final String body;
  final List<Widget>? actions;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Card(
      color: color,
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ?header,
            Text(title, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(body, style: t.bodyMedium),
            if (actions != null) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.end, children: actions!),
            ],
          ],
        ),
      ),
    );
  }
}

class _WarningCard extends StatelessWidget {
  const _WarningCard({super.key, required this.session, required this.warning});

  final GameSession session;
  final MoveWarning warning;

  @override
  Widget build(BuildContext context) {
    final w = warning;
    final what = w.judgment == Judgment.blunder ? 'a blunder' : 'a mistake';
    final String why;
    if (w.mateIn != null) {
      why = 'It lets Stockfish force checkmate in ${w.mateIn}.';
    } else if (w.reply != null) {
      why = 'The red arrow shows the reply that punishes it.';
    } else {
      why = 'There is a much stronger move here.';
    }
    return _Banner(
      color: Theme.of(context).colorScheme.errorContainer,
      title: 'That looks like $what',
      body:
          '$why Your winning chances would fall from about '
          '${w.chanceBefore.round()}% to ${w.chanceAfter.round()}%.',
      actions: [
        TextButton(onPressed: session.playAnyway, child: const Text('Play it anyway')),
        OutlinedButton(
          onPressed: () => session.reconsider(showBetter: true),
          child: const Text('Show a better move'),
        ),
        FilledButton(onPressed: session.reconsider, child: const Text('Take it back')),
      ],
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    super.key,
    required this.session,
    required this.store,
    required this.onNewGame,
    required this.onClose,
  });

  final GameSession session;
  final AppStore store;
  final VoidCallback onNewGame;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final g = session.finished;
    if (g == null) {
      return const Padding(padding: EdgeInsets.all(24), child: LinearProgressIndicator());
    }
    final change = g.ratingAfter.round() - g.ratingBefore.round();
    final accuracy = g.accuracy;
    final winner = switch (g.result) {
      GameResult.win => 'You won',
      GameResult.loss => 'You lost',
      GameResult.draw => 'Draw',
    };
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final (icon, tint) = switch (g.result) {
      GameResult.win => (Icons.emoji_events, const Color(0xFFFFB300)),
      GameResult.draw => (Icons.handshake_outlined, scheme.primary),
      GameResult.loss => (Icons.fitness_center, scheme.primary),
    };
    return _Banner(
      color: g.result == GameResult.win ? scheme.primaryContainer : scheme.secondaryContainer,
      header: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            PopIn(child: Icon(icon, size: 44, color: tint)),
            const Spacer(),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                CountUp(
                  value: g.ratingAfter.round(),
                  from: g.ratingBefore.round(),
                  style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                Text(
                  '${change >= 0 ? '+' : ''}$change rating',
                  style: t.labelLarge?.copyWith(
                    color: change >= 0 ? scheme.primary : scheme.error,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      title: '$winner by ${g.ending}',
      body: [
        if (accuracy != null) 'Accuracy ${accuracy.round()}%',
        '${_plural(g.count(Judgment.blunder), 'blunder')}, '
            '${_plural(g.count(Judgment.mistake), 'mistake')}',
      ].join('  ·  '),
      actions: [
        TextButton(onPressed: onClose, child: const Text('Done')),
        OutlinedButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => ReviewScreen(game: g, player: store.active.name),
            ),
          ),
          child: const Text('Review'),
        ),
        FilledButton(onPressed: onNewGame, child: const Text('New game')),
      ],
    );
  }
}

String _plural(int n, String word) => '$n $word${n == 1 ? '' : 's'}';
