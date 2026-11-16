import 'package:material_ui/material_ui.dart';

import '../coach/game_session.dart';
import '../coach/judgment.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../engine/uci_engine.dart';
import 'board_view.dart';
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

  @override
  void initState() {
    super.initState();
    final saved = widget.store.current;
    if (saved != null) _session = GameSession.resume(widget.engine, widget.store, saved);
  }

  @override
  void dispose() {
    _session?.dispose();
    super.dispose();
  }

  void _start() {
    setState(() {
      _session?.dispose();
      _session = GameSession.start(widget.engine, widget.store);
    });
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
    if (session == null) {
      return ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) =>
            _NewGame(store: widget.store, engine: widget.engine, onStart: _start),
      );
    }
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) =>
          _Game(session: session, store: widget.store, onNewGame: _start, onClose: _close),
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
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Your rating', style: t.titleMedium),
            Text('${store.rating.round()}', style: t.displayLarge),
            if (store.games.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'This is a starting guess. It moves quickly over your first games; '
                  'you can also set it in Settings.',
                  textAlign: TextAlign.center,
                  style: t.bodyMedium,
                ),
              ),
            const SizedBox(height: 32),
            Text('Next opponent: Stockfish at $botElo', style: t.titleMedium),
            Text('You are expected to score about $chance%', style: t.bodyMedium),
            const SizedBox(height: 24),
            Text('Play as', style: t.labelLarge),
            const SizedBox(height: 8),
            SegmentedButton<SideChoice>(
              showSelectedIcon: false,
              segments: [
                for (final s in SideChoice.values) ButtonSegment(value: s, label: Text(s.label)),
              ],
              selected: {settings.side},
              onSelectionChanged: (s) => store.updateSettings(settings.copyWith(side: s.first)),
            ),
            const SizedBox(height: 32),
            FilledButton.icon(
              onPressed: onStart,
              icon: const Icon(Icons.play_arrow),
              label: const Text('Start game'),
              style: FilledButton.styleFrom(minimumSize: const Size(200, 56)),
            ),
          ],
        ),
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

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(child: Text('Stockfish (${s.botElo})', style: t.titleMedium)),
              Text(_status(), style: t.bodyMedium),
            ],
          ),
        ),
        Flexible(
          child: AspectRatio(
            aspectRatio: 1,
            child: BoardView(
              position: s.shownPosition,
              orientation: s.userSide,
              lastMove: s.shownLastMove,
              player: s.userSide,
              onMove: userTurn ? (m) => s.userMove(m) : null,
              shapes: shapes,
            ),
          ),
        ),
        _MoveList(moves: s.moves),
        if (s.error != null)
          _Banner(
            color: Theme.of(context).colorScheme.errorContainer,
            title: 'The engine stopped responding',
            body: '${s.error}\nYour game is saved. Close and reopen the app to continue it.',
          )
        else if (warning != null)
          _WarningCard(session: s, warning: warning)
        else if (s.phase == SessionPhase.over)
          _ResultCard(session: s, store: store, onNewGame: onNewGame, onClose: onClose)
        else
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                TextButton.icon(
                  onPressed: userTurn && s.hint == null ? s.showHint : null,
                  icon: const Icon(Icons.lightbulb_outline),
                  label: const Text('Hint'),
                ),
                TextButton.icon(
                  onPressed: s.canTakeBack ? s.takeBack : null,
                  icon: const Icon(Icons.undo),
                  label: const Text('Take back'),
                ),
                TextButton.icon(
                  onPressed: () => _confirmResign(context),
                  icon: const Icon(Icons.flag_outlined),
                  label: const Text('Resign'),
                ),
              ],
            ),
          ),
      ],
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
  const _Banner({required this.color, required this.title, required this.body, this.actions});

  final Color color;
  final String title;
  final String body;
  final List<Widget>? actions;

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
            Text(title, style: t.titleMedium),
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
  const _WarningCard({required this.session, required this.warning});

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
    return _Banner(
      color: Theme.of(context).colorScheme.secondaryContainer,
      title: '$winner by ${g.ending}',
      body: [
        'Rating ${g.ratingAfter.round()} (${change >= 0 ? '+' : ''}$change)',
        if (accuracy != null) 'Accuracy ${accuracy.round()}%',
        '${_plural(g.count(Judgment.blunder), 'blunder')}, '
            '${_plural(g.count(Judgment.mistake), 'mistake')}',
      ].join('  ·  '),
      actions: [
        TextButton(onPressed: onClose, child: const Text('Done')),
        OutlinedButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => ReviewScreen(game: g)),
          ),
          child: const Text('Review'),
        ),
        FilledButton(onPressed: onNewGame, child: const Text('New game')),
      ],
    );
  }
}

String _plural(int n, String word) => '$n $word${n == 1 ? '' : 's'}';
