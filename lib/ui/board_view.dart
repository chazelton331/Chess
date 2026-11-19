import 'dart:math';

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import '../coach/chess_utils.dart';

const hintColor = Color(0xAA2E7D32);
const dangerColor = Color(0xAAC62828);

/// An arrow for a UCI move, or nothing if it cannot be parsed.
Set<Shape> arrowFor(String? uci, Color color) {
  final move = uci == null ? null : Move.parse(uci);
  if (move is! NormalMove) return const {};
  return {Arrow(color: color, orig: move.from, dest: move.to)};
}

/// A chessboard sized to the space available. Pass [onMove] to let [player]
/// move pieces; promotions ask which piece to take.
class BoardView extends StatefulWidget {
  const BoardView({
    super.key,
    required this.position,
    required this.orientation,
    this.lastMove,
    this.player,
    this.onMove,
    this.shapes = const {},
    this.annotations = const {},
  });

  final Position position;
  final Side orientation;
  final Move? lastMove;
  final Side? player;
  final void Function(Move move)? onMove;
  final Set<Shape> shapes;
  final Map<Square, Annotation> annotations;

  @override
  State<BoardView> createState() => _BoardViewState();
}

class _BoardViewState extends State<BoardView> {
  late final ChessboardController _controller = ChessboardController(game: _game());

  GameData _game() {
    final pos = widget.position;
    final canMove = widget.onMove != null && widget.player == pos.turn;
    return GameData(
      fen: pos.fen,
      lastMove: widget.lastMove,
      playerSide: !canMove
          ? PlayerSide.none
          : pos.turn == Side.white
          ? PlayerSide.white
          : PlayerSide.black,
      sideToMove: pos.turn,
      validMoves: canMove ? makeLegalMoves(pos) : const {},
      kingSquareInCheck: pos.isCheck ? pos.board.kingOf(pos.turn) : null,
    );
  }

  @override
  void didUpdateWidget(BoardView old) {
    super.didUpdateWidget(old);
    if (old.position != widget.position ||
        old.player != widget.player ||
        (old.onMove == null) != (widget.onMove == null)) {
      _controller.updatePosition(_game(), resetPremove: true);
      _burstIfCapture(old.position);
    }
  }

  /// Sets off a burst on the square of a capture, timed to land as the
  /// capturing piece arrives.
  void _burstIfCapture(Position before) {
    final move = widget.lastMove;
    final after = widget.position;
    // One piece fewer and the turn passed: a capture was just played, as
    // opposed to a take-back or a jump to another position.
    if (move is! NormalMove ||
        after.turn == before.turn ||
        after.board.occupied.size != before.board.occupied.size - 1) {
      return;
    }
    Future<void>.delayed(const Duration(milliseconds: 180), () {
      if (mounted && widget.position == after) _controller.triggerExplosion({move.to});
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onMove(Move move, {bool? viaDragAndDrop}) {
    if (move is NormalMove && isPromotion(widget.position, move)) {
      _controller.pendingPromotion = move;
      return;
    }
    widget.onMove?.call(move);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Chessboard(
        size: min(constraints.maxWidth, constraints.maxHeight),
        controller: _controller,
        orientation: widget.orientation,
        settings: const ChessboardSettings(
          colorScheme: ChessboardColorScheme.green,
          borderRadius: BorderRadius.all(Radius.circular(10)),
          boxShadow: [BoxShadow(color: Color(0x55000000), blurRadius: 16, offset: Offset(0, 6))],
          enablePremoves: false,
          drawShape: DrawShapeOptions(enable: false),
        ),
        shapes: widget.shapes,
        annotations: widget.annotations,
        onMove: _onMove,
      ),
    );
  }
}
