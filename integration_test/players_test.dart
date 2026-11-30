// Two people sharing the app, on a real device or simulator:
//   flutter test integration_test/players_test.dart -d <device>
import 'dart:io';

import 'package:chess_coach/data/store.dart';
import 'package:chess_coach/engine/engine_factory.dart';
import 'package:chess_coach/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a second player gets their own game, and each comes back to theirs', (tester) async {
    final dir = await Directory.systemTemp.createTemp('players_test');
    addTearDown(() => dir.delete(recursive: true));
    final store = await AppStore.open(dir);
    final engine = await startEngine();
    addTearDown(engine.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(store: store, engine: engine),
      ),
    );

    // The Play button pulses for ever, so the screen never settles by itself.
    Future<void> wait([int seconds = 1]) async {
      for (var i = 0; i < seconds * 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await wait();
    }

    await tap(find.text('Player 1'));
    expect(find.text('Who is playing?'), findsOneWidget);
    await tap(find.text('Add player'));
    await tester.enterText(find.byType(TextField), 'player 1');
    await wait();
    expect(find.text('Someone here already has that name'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Grace');
    await wait();
    await tap(find.text('Add'));
    expect(find.text('Who is playing?'), findsNothing);
    expect(store.active.name, 'Grace');

    // Grace starts a game; her name is on the board.
    await tap(find.text('Play').first);
    await wait(3);
    expect(find.text('Grace 1000'), findsOneWidget);
    expect(store.current, isNotNull);

    // Hand over to Player 1 from Settings: no game of theirs, so the start screen.
    await tap(find.text('Settings'));
    await tap(find.text('Grace'));
    await tap(find.text('Player 1'));
    await tap(find.text('Play').last);
    expect(find.text('Grace 1000'), findsNothing);
    expect(find.text('YOUR RATING'), findsOneWidget);

    // And back: Grace's game is where she left it.
    await tap(find.text('Player 1'));
    await tap(find.text('Grace'));
    await wait(2);
    expect(find.text('Grace 1000'), findsOneWidget);
    expect(store.players.first.current, isNull);
  });
}
