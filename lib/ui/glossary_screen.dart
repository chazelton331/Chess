import 'package:material_ui/material_ui.dart';

class _Term {
  const _Term(this.name, this.meaning, {this.badge, this.color});

  final String name;
  final String meaning;

  /// The mark this term gets on the board and in move lists.
  final String? badge;
  final Color? color;
}

const _sections = <String, List<_Term>>{
  'How your moves are judged': [
    _Term(
      'Winning chances',
      'How likely you are to win from a position, from 0% to 100%, worked out from '
          "Stockfish's evaluation. An equal position is 50%. The bar under the board shows it "
          'live. It assumes both sides play well from here, so against a weaker opponent '
          'your real chances are better than it says. Every move you make is compared '
          'with the best move available: the more winning chances it gives away, the worse '
          'the label.',
    ),
    _Term(
      'Best move',
      'You played the move Stockfish would have played.',
      badge: '★',
      color: Color(0xFF2E9E57),
    ),
    _Term(
      'Good move',
      'Not the top choice, but it gives away fewer than 5 points of winning chances. '
          'Most moves in a well-played game are good moves.',
    ),
    _Term(
      'Inaccuracy',
      'Gives away 5 to 10 points of winning chances. A slightly careless move: there was '
          'something clearly better, but your position is still fine.',
      badge: '?!',
      color: Color(0xFFF9A825),
    ),
    _Term(
      'Mistake',
      'Gives away 10 to 15 points of winning chances. It makes your position noticeably '
          'worse, for example by losing a pawn for nothing or missing a strong tactic, '
          'but the game is still a fight.',
      badge: '?',
      color: Color(0xFFEF6C00),
    ),
    _Term(
      'Blunder',
      'Gives away 15 points of winning chances or more. A move that can decide the game '
          'on its own: hanging a piece, walking into checkmate, or throwing away a win. '
          'These are what the coach warns you about before you play them.',
      badge: '??',
      color: Color(0xFFD32F2F),
    ),
    _Term(
      'Accuracy',
      'A score from 0 to 100% for a whole game, averaged over your moves. Best moves count '
          'as 100 and the score drops the more winning chances a move gives away.',
    ),
  ],
  'Rating and opponent': [
    _Term(
      'Rating',
      'A number for your playing strength. It goes up when you win and down when you lose, '
          'by more when the result is a surprise. It moves fastest over your first ten games, '
          'and speeds up again during a run of wins or losses. '
          "It is this app's own scale, so it will not match your rating on other sites.",
    ),
    _Term(
      'Expected score',
      'How well a player of your rating should do against the opponent on offer. '
          '50% means evenly matched; 36% is what to expect against someone 100 points higher.',
    ),
    _Term(
      'Material lead (+3)',
      'The number beside a name during a game: how far ahead that side is in pieces, '
          'counting a pawn as 1, knight or bishop as 3, rook as 5 and queen as 9.',
    ),
  ],
  'Phases of the game': [
    _Term('Opening', 'The first ten moves or so, while pieces are still being brought out.'),
    _Term('Middlegame', 'After the opening, while most of the pieces are still on the board.'),
    _Term(
      'Endgame',
      'When few pieces are left: six or fewer knights, bishops, rooks and queens in total.',
    ),
  ],
  'How games end': [
    _Term('Checkmate', 'The king is attacked and has no way to escape. The game is over.'),
    _Term(
      'Stalemate',
      'The side to move is not in check but has no legal move. The game is a draw.',
    ),
    _Term(
      'Threefold repetition',
      'The same position has come up three times with the same side to move. A draw.',
    ),
    _Term(
      'Fifty-move rule',
      'Fifty moves by each side have passed with no capture and no pawn move. A draw.',
    ),
    _Term(
      'Insufficient material',
      'Neither side has enough pieces left to checkmate, such as king against king and bishop. '
          'A draw.',
    ),
  ],
  'Other terms': [
    _Term(
      'Hint',
      'A green arrow showing the move Stockfish would play. Hints are counted for each game.',
    ),
    _Term(
      'PGN',
      'Portable Game Notation, the standard text format for chess games. Almost any chess '
          'site or program can open it.',
    ),
  ],
};

/// Explains the chess and coaching terms the app uses.
class GlossaryScreen extends StatelessWidget {
  const GlossaryScreen({super.key});

  static void open(BuildContext context) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const GlossaryScreen()));

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Glossary')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          for (final section in _sections.entries) ...[
            Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 4),
              child: Text(
                section.key,
                style: t.titleSmall?.copyWith(color: Theme.of(context).colorScheme.primary),
              ),
            ),
            for (final term in section.value)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 40,
                      child: term.badge == null
                          ? null
                          : Align(
                              alignment: Alignment.topLeft,
                              child: CircleAvatar(
                                radius: 14,
                                backgroundColor: term.color,
                                child: Text(
                                  term.badge!,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(term.name, style: t.titleMedium),
                          const SizedBox(height: 2),
                          Text(term.meaning, style: t.bodyMedium),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
