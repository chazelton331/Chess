// Runs the bundled Stockfish on a real device or simulator:
//   flutter test integration_test -d <device>
// The unit tests use a desktop `stockfish` process instead, so this is the
// only automated check of the plugin the phone builds ship.
import 'package:chess_coach/engine/engine_factory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('bundled engine searches, limits its strength, and restarts after a suspend', (
    tester,
  ) async {
    final engine = await startEngine();
    addTearDown(engine.dispose);

    final full = await engine.search('startpos', movetimeMs: 300, multiPv: 3);
    expect(full.bestMove, matches(RegExp(r'^[a-h][1-8][a-h][1-8]$')));
    expect(full.lines, hasLength(3));

    final limited = await engine.search(
      'startpos moves e2e4',
      movetimeMs: 300,
      limitElo: engine.minElo,
    );
    expect(limited.bestMove, isNotNull);

    await engine.suspend();
    final again = await engine.search('startpos moves e2e4 e7e5', movetimeMs: 300);
    expect(again.bestMove, isNotNull);
  });
}
