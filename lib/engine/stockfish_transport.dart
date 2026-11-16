import 'package:multistockfish/multistockfish.dart';

import 'uci_engine.dart';

/// The bundled Stockfish (Android and iOS).
class StockfishTransport implements UciTransport {
  StockfishTransport._(this._stockfish);

  static Future<StockfishTransport> start() async => StockfishTransport._(await Stockfish.create());

  final Stockfish _stockfish;

  @override
  Stream<String> get lines => _stockfish.stdout;

  @override
  void send(String command) => _stockfish.stdin = command;

  @override
  Future<void> dispose() => _stockfish.dispose();
}
