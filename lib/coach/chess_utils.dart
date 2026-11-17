import 'package:dartchess/dartchess.dart';

import 'judgment.dart';

/// UCI notation for [move], with castling written as the king's two-square
/// move the way engines expect.
String uciOf(Position pos, Move move) {
  if (move is NormalMove && pos.board.roleAt(move.from) == Role.king) {
    final normalized = pos.normalizeMove(move);
    if (normalized is NormalMove && pos.board.sideAt(normalized.to) == pos.turn) {
      final file = normalized.to.file > move.from.file ? File.g : File.c;
      return move.from.name + Square.fromCoords(file, move.from.rank).name;
    }
  }
  return move.uci;
}

/// Parses an engine move and checks it is legal in [pos].
Move? moveFromUci(Position pos, String uci) {
  final move = Move.parse(uci);
  return move != null && pos.isLegal(move) ? move : null;
}

/// Replays UCI moves from the starting position. Stops at the first illegal move.
List<Position> replay(Iterable<String> uciMoves) {
  final positions = <Position>[Chess.initial];
  for (final uci in uciMoves) {
    final move = moveFromUci(positions.last, uci);
    if (move == null) break;
    positions.add(positions.last.play(move));
  }
  return positions;
}

GamePhase phaseOf(Position pos) {
  final board = pos.board;
  final pieces = board.occupied.size - board.pawns.size - board.kings.size;
  if (pieces <= 6) return GamePhase.endgame;
  if (pos.fullmoves <= 10) return GamePhase.opening;
  return GamePhase.middlegame;
}

/// Identifies a position for repetition counting.
String repetitionKey(Position pos) => pos.fen.split(' ').take(4).join(' ');

bool isPromotion(Position pos, NormalMove move) =>
    move.promotion == null &&
    pos.board.roleAt(move.from) == Role.pawn &&
    (move.to.rank == Rank.first || move.to.rank == Rank.eighth);

const _values = {Role.pawn: 1, Role.knight: 3, Role.bishop: 3, Role.rook: 5, Role.queen: 9};

/// Material [side] is ahead by, in pawns. Negative when behind.
int materialLead(Position pos, Side side) {
  var lead = 0;
  for (final e in _values.entries) {
    lead +=
        e.value *
        (pos.board.piecesOf(side, e.key).size - pos.board.piecesOf(side.opposite, e.key).size);
  }
  return lead;
}
