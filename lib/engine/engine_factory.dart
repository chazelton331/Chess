import 'dart:io';

import 'process_transport.dart';
import 'stockfish_transport.dart';
import 'uci_engine.dart';

Future<UciEngine> startEngine() async {
  final engine = UciEngine(
    () async => Platform.isAndroid || Platform.isIOS
        ? await StockfishTransport.start()
        : await ProcessTransport.start(),
  );
  await engine.init();
  return engine;
}
