// Picking up a piece shows a score on each square it can go to:
//   flutter test integration_test/scores_test.dart -d <device>
import 'dart:io';

import 'package:chess_coach/data/models.dart';
import 'package:chess_coach/data/store.dart';
import 'package:chess_coach/engine/engine_factory.dart';
import 'package:chess_coach/main.dart';
import 'package:chess_coach/ui/board_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('tapping a piece scores its moves; tapping again clears them', (tester) async {
    final dir = await Directory.systemTemp.createTemp('scores_test');
    addTearDown(() => dir.delete(recursive: true));
    final store = await AppStore.open(dir);
    await store.updateSettings(const Settings(side: SideChoice.white));
    final engine = await startEngine();
    addTearDown(engine.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(store: store, engine: engine),
      ),
    );

    Future<void> wait([int seconds = 1]) async {
      for (var i = 0; i < seconds * 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.tap(find.text('Play').first);
    await wait(3);

    final board = tester.getRect(find.byType(BoardView));
    final sq = board.width / 8;
    // White is at the bottom: file a is on the left, rank 1 at the bottom.
    Offset square(int file, int rank) =>
        board.topLeft + Offset((file + 0.5) * sq, (7 - rank + 0.5) * sq);
    final badges = find.descendant(
      of: find.byType(BoardView),
      matching: find.textContaining(RegExp(r'^([+-]?\d+(\.\d)?|-?M\d+)$')),
    );

    // The knight on g1 can go to f3 and h3.
    await tester.tapAt(square(6, 0));
    await wait(3);
    expect(badges, findsNWidgets(2));
    // Left on screen for a moment, for anyone watching or taking a picture.
    await wait(int.fromEnvironment('HOLD', defaultValue: 0));

    // The e-pawn instead: e3 and e4.
    await tester.tapAt(square(4, 1));
    await wait(3);
    expect(badges, findsNWidgets(2));
    final e4 = tester.getCenter(badges.last);
    expect((e4 - square(4, 3)).distance, lessThan(sq));

    // Tapped again, it is put down.
    await tester.tapAt(square(4, 1));
    await wait();
    expect(badges, findsNothing);

    // Switched off in Settings, nothing is shown.
    await store.updateSettings(store.settings.copyWith(moveScores: false));
    await tester.tapAt(square(6, 0));
    await wait(3);
    expect(badges, findsNothing);
  });
}
