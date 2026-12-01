import 'dart:ui';

import 'package:chess_coach/ui/effects.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/animation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a capture gets a bigger show the more the piece is worth', () {
    final byWorth = [Role.pawn, Role.knight, Role.bishop, Role.rook, Role.queen].map(CaptureFx.of);
    for (final (a, b) in [
      for (var i = 1; i < 5; i++) (byWorth.elementAt(i - 1), byWorth.elementAt(i)),
    ]) {
      expect(b.value, greaterThanOrEqualTo(a.value));
      for (final measure in <num Function(CaptureFx)>[
        (f) => f.duration.inMilliseconds,
        (f) => f.sparks,
        (f) => f.reach,
        (f) => f.fireball,
        (f) => f.rings,
        (f) => f.ringReach,
        (f) => f.flash,
        (f) => f.shake,
      ]) {
        expect(measure(b), greaterThanOrEqualTo(measure(a)));
      }
      if (b.value > a.value) expect(b.sparks, greaterThan(a.sparks));
    }
    expect(blastShake(0.1, CaptureFx.pawn.shake), Offset.zero);
    expect(blastShake(0.1, CaptureFx.queen.shake).distance, greaterThan(1));
  });

  test('every blast paints from start to finish, in a corner too', () {
    for (final role in Role.values) {
      for (final center in const [Offset(20, 20), Offset(180, 140)]) {
        for (var t = 0.0; t <= 1; t += 0.05) {
          final recorder = PictureRecorder();
          CaptureBlastPainter(
            fx: CaptureFx.of(role),
            progress: AlwaysStoppedAnimation(t),
            center: center,
            squareSize: 40,
          ).paint(Canvas(recorder), const Size(320, 320));
          recorder.endRecording().dispose();
        }
      }
    }
  });
}
