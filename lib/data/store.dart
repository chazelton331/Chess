import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../coach/judgment.dart';
import 'models.dart';

const defaultRating = 1000.0;
// The app's original working name. It is written into every backup file, so it stays.
const _appId = 'chess_coach';

class BackupFormatException implements Exception {
  const BackupFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The longest name a player can have.
const maxPlayerNameLength = 20;

String _newId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);

/// One person who plays on this device: their own rating, settings, finished
/// games and game in progress.
class Player {
  Player({
    required this.id,
    required this.name,
    this.rating = defaultRating,
    this.settings = const Settings(),
    List<GameRecord>? games,
    this.current,
  }) : games = games ?? [];

  final String id;
  String name;
  double rating;
  Settings settings;
  List<GameRecord> games;
  SavedGame? current;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'rating': double.parse(rating.toStringAsFixed(1)),
    'settings': settings.toJson(),
    'games': [for (final g in games) g.toJson()],
    if (current != null) 'current': current!.toJson(),
  };

  /// Reads a player. Version 1 files held a single unnamed player at the top
  /// level, in the same shape, so this reads those too.
  factory Player.fromJson(Map<String, dynamic> j, {String? id, String? name}) => Player(
    id: id ?? j['id'] as String,
    name: name ?? j['name'] as String,
    rating: (j['rating'] as num?)?.toDouble() ?? defaultRating,
    settings: Settings.fromJson(j['settings'] as Map<String, dynamic>? ?? const {}),
    games: [
      for (final g in j['games'] as List? ?? const [])
        GameRecord.fromJson(g as Map<String, dynamic>),
    ],
    current: j['current'] == null ? null : SavedGame.fromJson(j['current'] as Map<String, dynamic>),
  );
}

/// The contents of a data or backup file.
typedef _Contents = ({List<Player> players, String? active, bool singlePlayerFormat});

/// Everything the app remembers, kept in one JSON file. The same JSON is the
/// backup format.
///
/// Several people can share the app. [rating], [settings], [games] and
/// [current] are those of the player who is playing now, [active].
class AppStore extends ChangeNotifier {
  AppStore(this._file);

  final File _file;

  /// Everyone who plays on this device. Never empty.
  List<Player> players = [Player(id: _newId(), name: 'Player 1')];
  late String _activeId = players.first.id;

  /// Set if the data file exists but could not be read.
  String? loadError;

  String get activeId => _activeId;
  Player get active => _player(_activeId) ?? players.first;
  Player? _player(String? id) => players.where((p) => p.id == id).firstOrNull;

  double get rating => active.rating;
  Settings get settings => active.settings;
  List<GameRecord> get games => active.games;
  SavedGame? get current => active.current;

  /// Finished games of every player together.
  int get totalGames => players.fold(0, (n, p) => n + p.games.length);

  static Future<AppStore> open(Directory dir) async {
    final store = AppStore(File('${dir.path}/chess_coach_data.json'));
    if (await store._file.exists()) {
      try {
        store._apply(store._parse(store._decode(await store._file.readAsString())));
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
      throw const BackupFormatException('This is not a Knightly backup file.');
    }
    return json;
  }

  _Contents _parse(Map<String, dynamic> j) {
    try {
      final list = j['players'] as List?;
      if (list == null) {
        // Version 1: one player, before the app had players.
        final only = Player.fromJson(j, id: _newId(), name: 'Player 1');
        return (players: [only], active: only.id, singlePlayerFormat: true);
      }
      final parsed = [for (final p in list) Player.fromJson(p as Map<String, dynamic>)];
      if (parsed.isEmpty || {for (final p in parsed) p.id}.length != parsed.length) {
        throw const FormatException();
      }
      return (players: parsed, active: j['active'] as String?, singlePlayerFormat: false);
    } on Object {
      throw const BackupFormatException('This backup file is damaged or from a newer version.');
    }
  }

  void _apply(_Contents c) {
    players = c.players;
    _activeId = (_player(c.active) ?? players.first).id;
  }

  Map<String, dynamic> toJson() => {
    'app': _appId,
    'version': 2,
    'exported': DateTime.now().toUtc().toIso8601String(),
    'active': _activeId,
    'players': [for (final p in players) p.toJson()],
  };

  String exportJson() => const JsonEncoder.withIndent(' ').convert(toJson());

  /// The current player's games.
  String exportPgn() => games.map((g) => g.pgnAs(active.name)).join('\n');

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
  /// When merging, a player in the backup who is also here (the same player,
  /// not just the same name) gets their games added, and anyone else in the
  /// backup is added as a new player. A backup from before the app had
  /// players goes to the current player.
  ///
  /// Returns the number of games added.
  Future<int> importJson(String text, {required bool merge}) async {
    final backup = _parse(_decode(text));
    final before = totalGames;
    if (merge) {
      for (final theirs in backup.players) {
        final ours = backup.singlePlayerFormat ? active : _player(theirs.id);
        if (ours == null) {
          players = [...players, theirs];
        } else {
          _mergeGames(ours, theirs);
        }
      }
    } else {
      _apply(backup);
    }
    await _changed();
    return merge ? totalGames - before : totalGames;
  }

  static void _mergeGames(Player ours, Player theirs) {
    final known = {for (final g in ours.games) g.id};
    final newestHere = ours.games.isEmpty ? null : ours.games.last.date;
    ours.games = [...ours.games, ...theirs.games.where((g) => !known.contains(g.id))]
      ..sort((a, b) => a.date.compareTo(b.date));
    // The rating follows whichever side played most recently.
    if (theirs.games.isNotEmpty &&
        (newestHere == null || theirs.games.last.date.isAfter(newestHere))) {
      ours.rating = theirs.rating;
    }
  }

  /// Adds a player and makes them the current one.
  Future<Player> addPlayer(String name) async {
    final player = Player(id: _newId(), name: name);
    players = [...players, player];
    _activeId = player.id;
    await _changed();
    return player;
  }

  Future<void> renamePlayer(String id, String name) {
    _player(id)?.name = name;
    return _changed();
  }

  /// Removes a player and everything of theirs. The last player stays.
  Future<void> removePlayer(String id) {
    if (players.length > 1) {
      players = players.where((p) => p.id != id).toList();
      if (_activeId == id) _activeId = players.first.id;
    }
    return _changed();
  }

  /// Hands the app to another player.
  Future<void> switchPlayer(String id) {
    if (_player(id) != null) _activeId = id;
    return _changed();
  }

  Future<void> updateSettings(Settings value) {
    active.settings = value;
    return _changed();
  }

  Future<void> setRating(double value) {
    active.rating = value;
    return _changed();
  }

  /// The player a game belongs to: [id] if given, else the current player.
  /// A game can outlast its player being removed; its results then go nowhere.
  Player _owner(String? id) => id == null ? active : _player(id) ?? Player(id: id, name: '');

  /// Saves [player]'s game in progress, or the current player's.
  Future<void> saveCurrent(SavedGame? game, {String? player}) {
    _owner(player).current = game;
    return _changed();
  }

  /// Stores a finished game and moves the rating of [player], or of the
  /// current player.
  Future<GameRecord> finishGame({
    required SavedGame game,
    required GameResult result,
    required String ending,
    String? player,
  }) async {
    final p = _owner(player);
    final now = DateTime.now();
    // Wins or losses in a row, counting this game. Draws do not make a streak.
    final streak = result == GameResult.draw
        ? 1
        : 1 + p.games.reversed.takeWhile((g) => g.result == result).length;
    final record = GameRecord(
      id: now.microsecondsSinceEpoch.toRadixString(36),
      date: now,
      userIsWhite: game.userIsWhite,
      result: result,
      ending: ending,
      botElo: game.botElo,
      ratingBefore: p.rating,
      ratingAfter: updatedRating(
        p.rating,
        game.botElo,
        result.score,
        p.games.length,
        streak: streak,
      ),
      moves: game.moves,
      hints: game.hints,
      takebacks: game.takebacks,
    );
    p.games = [...p.games, record];
    p.rating = record.ratingAfter;
    p.current = null;
    await _changed();
    return record;
  }

  Future<void> deleteGame(String id) {
    active.games = games.where((g) => g.id != id).toList();
    return _changed();
  }
}
