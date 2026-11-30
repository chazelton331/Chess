import 'package:material_ui/material_ui.dart';

import '../data/store.dart';

/// Lists the people who play on this device: tap one to hand the app over,
/// or add, rename and remove them.
Future<void> showPlayersSheet(BuildContext context, AppStore store) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _PlayersSheet(store: store),
  );
}

/// Asks for a player's name. Returns null if cancelled.
Future<String?> _askName(
  BuildContext context,
  AppStore store, {
  required String title,
  required String action,
  Player? renaming,
}) {
  final controller = TextEditingController(text: renaming?.name ?? '');
  String? problem(String text) {
    final name = text.trim();
    if (name.isEmpty) return '';
    final taken = store.players.any(
      (p) => p != renaming && p.name.toLowerCase() == name.toLowerCase(),
    );
    return taken ? 'Someone here already has that name' : null;
  }

  return showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final error = problem(controller.text);
        void submit() {
          if (error == null) Navigator.pop(context, controller.text.trim());
        }

        return AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLength: maxPlayerNameLength,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Name',
              errorText: error == null || error.isEmpty ? null : error,
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => submit(),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            FilledButton(onPressed: error == null ? submit : null, child: Text(action)),
          ],
        );
      },
    ),
  );
}

class _PlayersSheet extends StatelessWidget {
  const _PlayersSheet({required this.store});

  final AppStore store;

  Future<void> _add(BuildContext context) async {
    final name = await _askName(context, store, title: 'New player', action: 'Add');
    if (name == null) return;
    await store.addPlayer(name);
    if (context.mounted) Navigator.pop(context);
  }

  Future<void> _rename(BuildContext context, Player player) async {
    final name = await _askName(
      context,
      store,
      title: 'Rename player',
      action: 'Rename',
      renaming: player,
    );
    if (name != null) await store.renamePlayer(player.id, name);
  }

  Future<void> _remove(BuildContext context, Player player) async {
    final games = player.games.length;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${player.name}?'),
        content: Text(
          games == 0 && player.current == null
              ? 'Their rating and settings will be deleted.'
              : 'Their rating, settings and ${games == 1 ? '1 game' : '$games games'} will be '
                    'deleted. This cannot be undone, except by restoring a backup.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
        ],
      ),
    );
    if (yes == true) await store.removePlayer(player.id);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    return SafeArea(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) => ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                child: Text('Who is playing?', style: t.titleLarge),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(
                  'Each player has their own rating, games and settings, and can leave a game '
                  'unfinished while someone else plays.',
                  style: t.bodySmall,
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final p in store.players)
                      ListTile(
                        selected: p.id == store.activeId,
                        leading: CircleAvatar(
                          backgroundColor: p.id == store.activeId
                              ? c.primary
                              : c.surfaceContainerHighest,
                          foregroundColor: p.id == store.activeId ? c.onPrimary : c.onSurface,
                          child: Text(p.name.characters.first.toUpperCase()),
                        ),
                        title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          [
                            'Rating ${p.rating.round()}',
                            p.games.length == 1 ? '1 game' : '${p.games.length} games',
                            if (p.current != null) 'game in progress',
                          ].join(' · '),
                        ),
                        trailing: PopupMenuButton<String>(
                          tooltip: 'More for ${p.name}',
                          onSelected: (action) =>
                              action == 'rename' ? _rename(context, p) : _remove(context, p),
                          itemBuilder: (context) => [
                            const PopupMenuItem(value: 'rename', child: Text('Rename')),
                            PopupMenuItem(
                              value: 'remove',
                              enabled: store.players.length > 1,
                              child: const Text('Remove'),
                            ),
                          ],
                        ),
                        onTap: () async {
                          await store.switchPlayer(p.id);
                          if (context.mounted) Navigator.pop(context);
                        },
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: FilledButton.tonalIcon(
                  onPressed: () => _add(context),
                  icon: const Icon(Icons.person_add_alt_1_outlined),
                  label: const Text('Add player'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
