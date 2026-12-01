import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../coach/bot.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../engine/uci_engine.dart';
import 'glossary_screen.dart';
import 'players_sheet.dart';

/// Where the app's source is published, as the GPL requires.
const sourceUrl = 'https://github.com/chazelton331/Knightly';

const _challenges = {-100: 'Easier', 0: 'Even', 100: 'Hard', 200: 'Harder'};

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.store, required this.engine});

  final AppStore store;
  final UciEngine engine;

  void _say(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _export(BuildContext context, {required bool pgn}) async {
    final d = DateTime.now();
    final stamp = '${d.year}${'${d.month}'.padLeft(2, '0')}${'${d.day}'.padLeft(2, '0')}';
    try {
      final saved = await FilePicker.saveFile(
        fileName: pgn ? 'knightly-games-$stamp.pgn' : 'knightly-backup-$stamp.json',
        bytes: utf8.encode(pgn ? store.exportPgn() : store.exportJson()),
        mimeType: pgn ? 'application/x-chess-pgn' : 'application/json',
      );
      if (saved != null && context.mounted) _say(context, pgn ? 'Games saved' : 'Backup saved');
    } on Object catch (e) {
      if (context.mounted) _say(context, 'Could not save the file: $e');
    }
  }

  Future<void> _import(BuildContext context) async {
    final String text;
    try {
      final file = await FilePicker.pickFile();
      if (file == null) return;
      text = utf8.decode(await file.readAsBytes());
    } on Object catch (e) {
      if (context.mounted) _say(context, 'Could not read the file: $e');
      return;
    }
    if (!context.mounted) return;
    // Nothing here worth keeping: one player who has not finished a game.
    final fresh = store.totalGames == 0 && store.players.length == 1;
    final merge = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restore backup'),
        content: Text(
          fresh
              ? 'Load the players, games, ratings and settings from this backup?'
              : 'Add the backup\'s games to the ${store.totalGames} on this device, or replace '
                    'everything here, for every player, with the backup?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          if (!fresh)
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Replace'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(context, !fresh),
            child: Text(fresh ? 'Restore' : 'Add'),
          ),
        ],
      ),
    );
    if (merge == null) return;
    try {
      final n = await store.importJson(text, merge: merge);
      if (context.mounted) _say(context, merge ? 'Added $n new games' : 'Restored $n games');
    } on BackupFormatException catch (e) {
      if (context.mounted) _say(context, e.message);
    }
  }

  Future<void> _editRating(BuildContext context) async {
    final controller = TextEditingController(text: '${store.rating.round()}');
    final value = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Set your rating'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: InputDecoration(
            helperText: 'Between $minBotElo and ${engine.maxElo}. About 800 if you are new.',
            helperMaxLines: 2,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(context, int.tryParse(controller.text.trim())),
            child: const Text('Set'),
          ),
        ],
      ),
    );
    if (value == null) return;
    await store.setRating(value.clamp(minBotElo, engine.maxElo).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final s = store.settings;
        final t = Theme.of(context).textTheme;
        Widget header(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
          child: Text(text, style: t.titleSmall),
        );
        return ListView(
          children: [
            header('Players'),
            ListTile(
              leading: const Icon(Icons.group_outlined),
              title: Text(store.active.name),
              subtitle: Text(
                store.players.length == 1
                    ? 'Add a player to share the app. Each has their own rating and games.'
                    : 'Playing now, of ${store.players.length} players. The settings below '
                          'are ${store.active.name}\'s own.',
              ),
              trailing: const Icon(Icons.swap_horiz),
              onTap: () => showPlayersSheet(context, store),
            ),
            header('Opponent strength'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SegmentedButton<int>(
                showSelectedIcon: false,
                segments: [
                  for (final e in _challenges.entries)
                    ButtonSegment(value: e.key, label: Text(e.value)),
                ],
                selected: {_challenges.containsKey(s.challenge) ? s.challenge : 100},
                onSelectionChanged: (v) => store.updateSettings(s.copyWith(challenge: v.first)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                'The opponent is set ${s.challenge.abs()} points '
                '${s.challenge < 0 ? 'below' : 'above'} your rating, and follows it as you '
                'win and lose.',
                style: t.bodySmall,
              ),
            ),
            ListTile(
              title: const Text('Your rating'),
              subtitle: Text('${store.rating.round()}'),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () => _editRating(context),
            ),
            header('Warn me before I play'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SegmentedButton<WarnLevel>(
                showSelectedIcon: false,
                segments: [
                  for (final w in WarnLevel.values) ButtonSegment(value: w, label: Text(w.label)),
                ],
                selected: {s.warnLevel},
                onSelectionChanged: (v) => store.updateSettings(s.copyWith(warnLevel: v.first)),
              ),
            ),
            SwitchListTile(
              title: const Text('Score each move'),
              subtitle: const Text(
                'Pick up a piece to see how many pawns ahead or behind each of its moves leaves '
                'you. Green is a good move, yellow and orange lose ground, red is a blunder.',
              ),
              value: s.moveScores,
              onChanged: (v) => store.updateSettings(s.copyWith(moveScores: v)),
            ),
            header('Backup'),
            ListTile(
              leading: const Icon(Icons.save_alt),
              title: const Text('Save backup file'),
              subtitle: const Text('Every player\'s games, rating and settings as one JSON file'),
              onTap: () => _export(context, pgn: false),
            ),
            ListTile(
              leading: const Icon(Icons.restore),
              title: const Text('Restore from backup file'),
              onTap: () => _import(context),
            ),
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text('Export games as PGN'),
              subtitle: const Text('For lichess, chess.com or other chess software'),
              enabled: store.games.isNotEmpty,
              onTap: () => _export(context, pgn: true),
            ),
            header('Help'),
            ListTile(
              leading: const Icon(Icons.menu_book_outlined),
              title: const Text('Glossary'),
              subtitle: const Text('What blunder, mistake, accuracy and the rest mean'),
              onTap: () => GlossaryScreen.open(context),
            ),
            header('About'),
            ListTile(
              title: Text(engine.name),
              subtitle: const Text(
                'Runs on this device. Nothing leaves your phone.\n'
                'Stockfish and the lichess board are open source under the GPL v3.',
              ),
              onTap: () => showLicensePage(context: context, applicationName: 'Knightly'),
            ),
            ListTile(
              title: const Text('Source code'),
              subtitle: const Text(
                'Knightly is free software under the GNU General Public License v3.\n'
                '$sourceUrl\n'
                'Tap to copy the address.',
              ),
              onTap: () async {
                await Clipboard.setData(const ClipboardData(text: sourceUrl));
                if (context.mounted) _say(context, 'Address copied');
              },
            ),
          ],
        );
      },
    );
  }
}
