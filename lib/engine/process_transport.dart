import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'uci_engine.dart';

/// Talks to a UCI engine executable. Used on desktop and in tests.
class ProcessTransport implements UciTransport {
  ProcessTransport._(this._process)
    : lines = _process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .asBroadcastStream();

  static Future<ProcessTransport> start([String? executable]) async {
    final candidates = [
      ?executable,
      ?Platform.environment['STOCKFISH'],
      'stockfish',
      '/usr/games/stockfish',
      '/opt/homebrew/bin/stockfish',
      '/usr/local/bin/stockfish',
    ];
    for (final c in candidates) {
      try {
        return ProcessTransport._(await Process.start(c, const []));
      } on ProcessException {
        continue;
      }
    }
    throw StateError('No stockfish executable found. Install it or set STOCKFISH.');
  }

  final Process _process;

  @override
  final Stream<String> lines;

  @override
  void send(String command) => _process.stdin.writeln(command);

  @override
  Future<void> dispose() async {
    send('quit');
    await _process.exitCode.timeout(
      const Duration(seconds: 2),
      onTimeout: () {
        _process.kill();
        return -1;
      },
    );
  }
}
