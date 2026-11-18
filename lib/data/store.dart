import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../coach/judgment.dart';
import 'models.dart';

const defaultRating = 1000.0;
const _appId = 'chess_coach';

class BackupFormatException implements Exception {
  const BackupFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Everything the app remembers, kept in one JSON file. The same JSON is the
/// backup format.
class AppStore extends ChangeNotifier {
  AppStore(this._file);

  final File _file;

  double rating = defaultRating;
  Settings settings = const Settings();
  List<GameRecord> games = [];
  SavedGame? current;

  /// Set if the data file exists but could not be read.
  String? loadError;

  static Future<AppStore> open(Directory dir) async {
    final store = AppStore(File('${dir.path}/chess_coach_data.json'));
    if (await store._file.exists()) {
      try {
        store._apply(store._decode(await store._file.readAsString()));
      } on Object catch (e) {
        // Keep the unreadable file so nothing is lost when we next save.
        await store._file.copy('${store._file.path}.unreadable');
        store.loadError = '$e';
      }
    }
    return store;
  }

  Map<String, dynamic> _decode(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw const BackupFormatException('This file is not valid JSON.');
    }
    if (json is! Map<String, dynamic> || json['app'] != _appId) {
      throw const BackupFormatException('This is not a Chess Coach backup file.');
    }
    return json;
  }

  ({double rating, Settings settings, List<GameRecord> games, SavedGame? current}) _parse(
    Map<String, dynamic> j,
  ) {
    try {
      return (
        rating: (j['rating'] as num?)?.toDouble() ?? defaultRating,
        settings: Settings.fromJson(j['settings'] as Map<String, dynamic>? ?? const {}),
        games: [
          for (final g in j['games'] as List? ?? const [])
            GameRecord.fromJson(g as Map<String, dynamic>),
        ],
        current: j['current'] == null
            ? null
            : SavedGame.fromJson(j['current'] as Map<String, dynamic>),
      );
    } on Object {
      throw const BackupFormatException('This backup file is damaged or from a newer version.');
    }
  }

  void _apply(Map<String, dynamic> j) {
    final p = _parse(j);
    rating = p.rating;
    settings = p.settings;
    games = p.games;
    current = p.current;
  }

  Map<String, dynamic> toJson() => {
    'app': _appId,
    'version': 1,
    'exported': DateTime.now().toUtc().toIso8601String(),
    'rating': double.parse(rating.toStringAsFixed(1)),
    'settings': settings.toJson(),
    'games': [for (final g in games) g.toJson()],
    if (current != null) 'current': current!.toJson(),
  };

  String exportJson() => const JsonEncoder.withIndent(' ').convert(toJson());

  String exportPgn() => games.map((g) => g.pgn).join('\n');

  Future<void> _pendingSave = Future.value();

  /// Writes the file, one write at a time so saves cannot overlap.
  Future<void> _save() {
    final text = jsonEncode(toJson());
    return _pendingSave = _pendingSave.catchError((_) {}).then((_) async {
      final tmp = File('${_file.path}.tmp');
      await tmp.writeAsString(text, flush: true);
      await tmp.rename(_file.path);
    });
  }

  /// Completes once every change so far is on disk.
  Future<void> flush() => _pendingSave;

  Future<void> _changed() {
    notifyListeners();
    return _save();
  }

  /// Restores a backup. With [merge], games from the backup are added to the
  /// ones already here; otherwise the backup replaces everything.
  ///
  /// Returns the number of games added.
  Future<int> importJson(String text, {required bool merge}) async {
    final p = _parse(_decode(text));
    final before = games.length;
    if (merge) {
      final known = {for (final g in games) g.id};
      final newestHere = games.isEmpty ? null : games.last.date;
      games = [...games, ...p.games.where((g) => !known.contains(g.id))]
        ..sort((a, b) => a.date.compareTo(b.date));
      // The rating follows whichever side played most recently.
      if (p.games.isNotEmpty && (newestHere == null || p.games.last.date.isAfter(newestHere))) {
        rating = p.rating;
      }
    } else {
      rating = p.rating;
      settings = p.settings;
      games = p.games;
      current = p.current;
    }
    await _changed();
    return merge ? games.length - before : games.length;
  }

  Future<void> updateSettings(Settings value) {
    settings = value;
    return _changed();
  }

  Future<void> setRating(double value) {
    rating = value;
    return _changed();
  }

  Future<void> saveCurrent(SavedGame? game) {
    current = game;
    return _changed();
  }

  /// Stores a finished game and moves the rating.
  Future<GameRecord> finishGame({
    required SavedGame game,
    required GameResult result,
    required String ending,
  }) async {
    final now = DateTime.now();
    // Wins or losses in a row, counting this game. Draws do not make a streak.
    final streak = result == GameResult.draw
        ? 1
        : 1 + games.reversed.takeWhile((g) => g.result == result).length;
    final record = GameRecord(
      id: now.microsecondsSinceEpoch.toRadixString(36),
      date: now,
      userIsWhite: game.userIsWhite,
      result: result,
      ending: ending,
      botElo: game.botElo,
      ratingBefore: rating,
      ratingAfter: updatedRating(rating, game.botElo, result.score, games.length, streak: streak),
      moves: game.moves,
      hints: game.hints,
      takebacks: game.takebacks,
    );
    games = [...games, record];
    rating = record.ratingAfter;
    current = null;
    await _changed();
    return record;
  }

  Future<void> deleteGame(String id) {
    games = games.where((g) => g.id != id).toList();
    return _changed();
  }
}
