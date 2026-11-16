import 'dart:io';

import 'process_transport.dart';
import 'stockfish_transport.dart';
import 'uci_engine.dart';

Future<UciEngine> startEngine() async {
  final UciTransport transport = Platform.isAndroid || Platform.isIOS
      ? await StockfishTransport.start()
      : await ProcessTransport.start();
  final engine = UciEngine(transport);
  await engine.init();
  return engine;
}
