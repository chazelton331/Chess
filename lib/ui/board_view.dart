import 'dart:math';

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../coach/chess_utils.dart';
import '../coach/judgment.dart';
import 'effects.dart';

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
    this.scores = const {},
    this.onSelect,
  });

  final Position position;
  final Side orientation;
  final Move? lastMove;
  final Side? player;
  final void Function(Move move)? onMove;
  final Set<Shape> shapes;
  final Map<Square, Annotation> annotations;

  /// A badge for each of these squares, saying how good a move there is.
  final Map<Square, MoveScore> scores;

  /// Called with the square of the piece [player] picks up, and with null
  /// when they put it down again.
  final void Function(Square? from)? onSelect;

  @override
  State<BoardView> createState() => _BoardViewState();
}

class _BoardViewState extends State<BoardView> with SingleTickerProviderStateMixin {
  /// Drives the blast shown when the viewer captures a piece.
  late final AnimationController _blast = AnimationController(vsync: this);

  /// The square the blast is centred on, and how big a show it is.
  Square? _blastSquare;
  CaptureFx _fx = CaptureFx.pawn;

  /// The piece the player has picked up. The board keeps this to itself, so
  /// it is followed here from the touches it reports.
  Square? _selected;
  bool _deselectOnUp = false;
  Offset? _down;

  void _select(Square? square) {
    if (square == _selected) return;
    _selected = square;
    widget.onSelect?.call(square);
  }

  void _onTouched(Square square) {
    final pos = widget.position;
    final canMove = widget.onMove != null && widget.player == pos.turn;
    final selected = _selected;
    if (selected != null && square != selected) {
      // Either the selected piece moves there, or another piece is picked up.
      final moves = makeLegalMoves(pos)[selected]?.contains(square) ?? false;
      _select(!moves && canMove && pos.board.sideAt(square) == pos.turn ? square : null);
    } else if (selected == square) {
      _deselectOnUp = true;
    } else if (canMove && pos.board.sideAt(square) == pos.turn) {
      _select(square);
    }
  }

  void _onPointerUp(Offset at, double squareSize) {
    final selected = _selected, down = _down;
    if (selected != null && down != null) {
      final moved = (at - down).distance > squareSize * 0.35;
      final home = _squareAt(at, squareSize) == selected;
      // A second tap puts the piece down; so does dragging it somewhere.
      if ((home && !moved && _deselectOnUp) || (!home && moved)) _select(null);
    }
    _deselectOnUp = false;
    _down = null;
  }

  Square? _squareAt(Offset at, double squareSize) {
    final x = (at.dx / squareSize).floor(), y = (at.dy / squareSize).floor();
    if (x < 0 || x > 7 || y < 0 || y > 7) return null;
    final whiteDown = widget.orientation == Side.white;
    return Square.fromCoords(File(whiteDown ? x : 7 - x), Rank(whiteDown ? 7 - y : y));
  }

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
      _selected = null;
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
    // The viewer's own captures get a show sized to the piece taken. Nothing
    // stands on the destination square of an en passant capture: a pawn fell.
    final mine = before.turn == widget.orientation;
    final fx = CaptureFx.of(before.board.pieceAt(move.to)?.role ?? Role.pawn);
    Future<void>.delayed(const Duration(milliseconds: 180), () {
      if (!mounted || widget.position != after) return;
      _controller.triggerExplosion({move.to});
      if (!mine) return;
      setState(() {
        _blastSquare = move.to;
        _fx = fx;
      });
      _blast
        ..duration = fx.duration
        ..forward(from: 0);
      if (fx.value >= 5) {
        HapticFeedback.heavyImpact();
      } else if (fx.value >= 3) {
        HapticFeedback.mediumImpact();
      }
      if (fx.value >= 9) {
        Future<void>.delayed(const Duration(milliseconds: 140), HapticFeedback.heavyImpact);
      }
    });
  }

  @override
  void dispose() {
    _blast.dispose();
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
      builder: (context, constraints) {
        final size = min(constraints.maxWidth, constraints.maxHeight);
        final board = Chessboard(
          size: size,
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
          onTouchedSquare: widget.onSelect == null ? null : _onTouched,
        );
        // The wrapper below is always present, blast or not, so the board
        // keeps its state when one starts.
        final square = _blastSquare;
        final sq = size / 8;
        final whiteDown = widget.orientation == Side.white;
        Offset corner(Square s) => Offset(
          (whiteDown ? s.file.value : 7 - s.file.value) * sq,
          (whiteDown ? 7 - s.rank.value : s.rank.value) * sq,
        );
        final center = square == null
            ? null
            : Offset(
                ((whiteDown ? square.file.value : 7 - square.file.value) + 0.5) * sq,
                ((whiteDown ? 7 - square.rank.value : square.rank.value) + 0.5) * sq,
              );
        return AnimatedBuilder(
          animation: _blast,
          builder: (context, child) =>
              Transform.translate(offset: blastShake(_blast.value, _fx.shake), child: child),
          child: SizedBox.square(
            dimension: size,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Listener(
                  onPointerDown: (e) => _down = e.localPosition,
                  onPointerUp: (e) => _onPointerUp(e.localPosition, sq),
                  onPointerCancel: (_) => _onPointerUp(Offset.infinite, sq),
                  child: board,
                ),
                for (final MapEntry(key: to, value: score) in widget.scores.entries)
                  Positioned(
                    key: ValueKey(('score', _selected, to)),
                    left: corner(to).dx,
                    top: corner(to).dy,
                    width: sq,
                    height: sq,
                    child: IgnorePointer(
                      child: _ScoreBadge(score: score, squareSize: sq),
                    ),
                  ),
                if (center != null)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: CaptureBlastPainter(
                          fx: _fx,
                          progress: _blast,
                          center: center,
                          squareSize: sq,
                        ),
                      ),
                    ),
                  ),
                if (_fx.caption case final caption?)
                  IgnorePointer(
                    child: BlastCaption(progress: _blast, text: caption, size: _fx.captionSize),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The small coloured number in the corner of a square a piece could move to.
class _ScoreBadge extends StatelessWidget {
  const _ScoreBadge({required this.score, required this.squareSize});

  final MoveScore score;
  final double squareSize;

  @override
  Widget build(BuildContext context) {
    final (background, text) = switch (score.judgment) {
      Judgment.good => (const Color(0xFF2E7D32), Colors.white),
      Judgment.inaccuracy => (const Color(0xFFF9A825), Colors.black),
      Judgment.mistake => (const Color(0xFFEF6C00), Colors.white),
      Judgment.blunder => (const Color(0xFFC62828), Colors.white),
    };
    return Align(
      alignment: Alignment.topRight,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.5, end: 1),
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutBack,
        builder: (context, v, child) => Transform.scale(scale: v, child: child),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: squareSize * 0.07, vertical: squareSize * 0.02),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(squareSize * 0.1),
            boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 2)],
          ),
          child: Text(
            score.label,
            style: TextStyle(
              color: text,
              fontSize: squareSize * 0.26,
              height: 1.1,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}
