import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../coach/chess_utils.dart';
import '../coach/judgment.dart';
import '../data/models.dart';
import 'board_view.dart';
import 'glossary_screen.dart';
import 'play_screen.dart' show judgmentColor, judgmentMark;

/// Steps through a finished game, showing what the coach thought of each move.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key, required this.game, required this.player});

  final GameRecord game;

  /// The name of the player whose game this is.
  final String player;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  late final List<Position> _positions = replay(widget.game.moves.map((m) => m.uci));

  /// Number of moves played in the position shown.
  int _ply = 0;

  void _go(int ply) => setState(() => _ply = ply.clamp(0, _positions.length - 1));

  /// Jumps to the player's next move judged a mistake or worse.
  void _nextError() {
    final moves = widget.game.moves;
    for (var i = _ply; i < moves.length && i < _positions.length - 1; i++) {
      final j = moves[i].judgment;
      if (j == Judgment.mistake || j == Judgment.blunder) return _go(i + 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.game;
    final t = Theme.of(context).textTheme;
    final move = _ply == 0 ? null : g.moves[_ply - 1];
    final missed = move != null && move.judgment != null && move.judgment != Judgment.good;
    final hasLaterError = g.moves
        .skip(_ply)
        .any((m) => m.judgment == Judgment.mistake || m.judgment == Judgment.blunder);

    final String title;
    final String detail;
    if (move == null) {
      title = 'Start of the game';
      detail = 'You played ${g.userIsWhite ? 'White' : 'Black'} against Stockfish (${g.botElo}).';
    } else {
      final number = '${(_ply + 1) ~/ 2}${_ply.isOdd ? '.' : '...'}';
      title = '$number ${move.san}${judgmentMark(move.judgment)}';
      if (!move.isUserMove) {
        detail = "Stockfish's move.";
      } else if (missed) {
        final best = moveFromUci(_positions[_ply - 1], move.best ?? '');
        final bestSan = best == null ? null : _positions[_ply - 1].makeSan(best).$2;
        detail =
            '${move.judgment!.label}. Your winning chances dropped by about '
            '${move.drop!.round()} points.${bestSan == null ? '' : ' Better was $bestSan (green arrow).'}'
            '${move.warned ? ' You played it despite a warning.' : ''}';
      } else {
        detail = 'A good move.';
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('${g.result.verb} by ${g.ending}'),
        actions: [
          IconButton(
            tooltip: 'Glossary',
            icon: const Icon(Icons.menu_book_outlined),
            onPressed: () => GlossaryScreen.open(context),
          ),
          IconButton(
            tooltip: 'Copy PGN',
            icon: const Icon(Icons.copy),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: g.pgnAs(widget.player)));
              if (!context.mounted) return;
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('PGN copied')));
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Flexible(
              child: AspectRatio(
                aspectRatio: 1,
                child: BoardView(
                  // After a poor move, show the position it was played from so
                  // the better move can be drawn on it.
                  position: missed ? _positions[_ply - 1] : _positions[_ply],
                  orientation: g.userIsWhite ? Side.white : Side.black,
                  lastMove: missed || move == null ? null : Move.parse(move.uci),
                  shapes: missed
                      ? {...arrowFor(move.uci, dangerColor), ...arrowFor(move.best, hintColor)}
                      : const {},
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    style: t.titleLarge?.copyWith(color: judgmentColor(context, move?.judgment)),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(height: 64, child: Text(detail, style: t.bodyMedium)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    tooltip: 'First move',
                    onPressed: _ply > 0 ? () => _go(0) : null,
                    icon: const Icon(Icons.first_page),
                  ),
                  IconButton(
                    tooltip: 'Previous move',
                    onPressed: _ply > 0 ? () => _go(_ply - 1) : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  IconButton(
                    tooltip: 'Next move',
                    onPressed: _ply < _positions.length - 1 ? () => _go(_ply + 1) : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                  FilledButton.tonal(
                    onPressed: hasLaterError ? _nextError : null,
                    child: const Text('Next mistake'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
