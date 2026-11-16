import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../coach/insights.dart';
import '../coach/judgment.dart';
import '../data/models.dart';
import '../data/store.dart';
import 'review_screen.dart';

class RecordScreen extends StatelessWidget {
  const RecordScreen({super.key, required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final games = store.games;
        final t = Theme.of(context).textTheme;
        if (games.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                'No games yet.\nFinish a game and your record, rating and habits show up here.',
                textAlign: TextAlign.center,
                style: t.bodyLarge,
              ),
            ),
          );
        }
        final all = Record.of(games);
        final white = Record.of(games.where((g) => g.userIsWhite));
        final black = Record.of(games.where((g) => !g.userIsWhite));
        final accuracies = [for (final g in games) ?g.accuracy];
        final blunders = games.fold(0, (n, g) => n + g.count(Judgment.blunder)) / games.length;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                _Stat(label: 'Rating', value: '${store.rating.round()}'),
                _Stat(label: 'Won', value: '${all.wins}'),
                _Stat(label: 'Drawn', value: '${all.draws}'),
                _Stat(label: 'Lost', value: '${all.losses}'),
              ],
            ),
            const SizedBox(height: 16),
            Text('Rating after each game', style: t.titleSmall),
            const SizedBox(height: 8),
            SizedBox(
              height: 120,
              child: CustomPaint(
                painter: _RatingChart(
                  [games.first.ratingBefore, for (final g in games) g.ratingAfter],
                  line: Theme.of(context).colorScheme.primary,
                  label: t.labelSmall!.copyWith(color: Theme.of(context).colorScheme.outline),
                ),
                size: Size.infinite,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                _Stat(label: 'As White', value: _wdl(white)),
                _Stat(label: 'As Black', value: _wdl(black)),
                _Stat(
                  label: 'Accuracy',
                  value: accuracies.isEmpty
                      ? '–'
                      : '${(accuracies.reduce((a, b) => a + b) / accuracies.length).round()}%',
                ),
                _Stat(label: 'Blunders/game', value: blunders.toStringAsFixed(1)),
              ],
            ),
            const SizedBox(height: 24),
            Text('What to work on', style: t.titleMedium),
            const SizedBox(height: 8),
            for (final tip in insights(games))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2, right: 8),
                      child: Icon(Icons.lightbulb_outline, size: 18),
                    ),
                    Expanded(child: Text(tip, style: t.bodyMedium)),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            Text('Games', style: t.titleMedium),
            for (final g in games.reversed) _GameTile(game: g, store: store),
          ],
        );
      },
    );
  }
}

String _wdl(Record r) => r.total == 0 ? '–' : '${r.wins}–${r.draws}–${r.losses}';

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Expanded(
      child: Column(
        children: [
          FittedBox(child: Text(value, style: t.headlineSmall)),
          Text(label, style: t.labelSmall, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

class _GameTile extends StatelessWidget {
  const _GameTile({required this.game, required this.store});

  final GameRecord game;
  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final g = game;
    final scheme = Theme.of(context).colorScheme;
    final d = g.date.toLocal();
    final change = g.ratingAfter.round() - g.ratingBefore.round();
    final accuracy = g.accuracy;
    final (color, letter) = switch (g.result) {
      GameResult.win => (Colors.green.shade700, 'W'),
      GameResult.draw => (scheme.outline, 'D'),
      GameResult.loss => (scheme.error, 'L'),
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: color,
        foregroundColor: Colors.white,
        child: Text(letter),
      ),
      title: Text(
        '${g.userIsWhite ? 'White' : 'Black'} vs Stockfish (${g.botElo}) · ${g.ending}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        [
          '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}',
          '${(g.moves.length + 1) ~/ 2} moves',
          if (accuracy != null) '${accuracy.round()}% accuracy',
          '${change >= 0 ? '+' : ''}$change',
        ].join(' · '),
      ),
      onTap: () =>
          Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ReviewScreen(game: g))),
      onLongPress: () async {
        final yes = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete this game?'),
            content: const Text('It is removed from your record. Your rating stays as it is.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        );
        if (yes == true) await store.deleteGame(g.id);
      },
    );
  }
}

class _RatingChart extends CustomPainter {
  _RatingChart(this.values, {required this.line, required this.label});

  final List<double> values;
  final Color line;
  final TextStyle label;

  @override
  void paint(Canvas canvas, Size size) {
    const gutter = 36.0;
    final lo = values.reduce(min), hi = values.reduce(max);
    final span = max(hi - lo, 50.0);
    final mid = (hi + lo) / 2;
    double y(double v) => size.height * (0.5 - (v - mid) / span * 0.4);
    double x(int i) => gutter + (size.width - gutter - 4) * i / max(values.length - 1, 1);

    for (final v in {hi, lo}) {
      final tp = TextPainter(
        text: TextSpan(text: '${v.round()}', style: label),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(0, y(v) - tp.height / 2));
      canvas.drawLine(
        Offset(gutter, y(v)),
        Offset(size.width, y(v)),
        Paint()..color = label.color!.withValues(alpha: 0.3),
      );
    }
    final path = Path()..moveTo(x(0), y(values.first));
    for (var i = 1; i < values.length; i++) {
      path.lineTo(x(i), y(values[i]));
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(Offset(x(values.length - 1), y(values.last)), 4, Paint()..color = line);
  }

  @override
  bool shouldRepaint(_RatingChart old) => old.values != values || old.line != line;
}
