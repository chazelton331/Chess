import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'data/store.dart';
import 'engine/engine_factory.dart';
import 'engine/uci_engine.dart';
import 'ui/effects.dart';
import 'ui/play_screen.dart';
import 'ui/record_screen.dart';
import 'ui/settings_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ChessCoachApp());
}

class ChessCoachApp extends StatelessWidget {
  const ChessCoachApp({super.key});

  @override
  Widget build(BuildContext context) {
    ThemeData theme(Brightness b) => ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2E9E57), brightness: b),
    );
    return MaterialApp(
      title: 'Chess Coach',
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      home: const _Loader(),
    );
  }
}

class _Loader extends StatefulWidget {
  const _Loader();

  @override
  State<_Loader> createState() => _LoaderState();
}

class _LoaderState extends State<_Loader> {
  late Future<(AppStore, UciEngine)> _ready = _load();

  Future<(AppStore, UciEngine)> _load() async {
    final store = await AppStore.open(await getApplicationSupportDirectory());
    return (store, await startEngine());
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _ready,
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (data != null) return HomeScreen(store: data.$1, engine: data.$2);
        return Scaffold(
          body: Center(
            child: snapshot.hasError
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Chess Coach could not start.\n${snapshot.error}\n\n'
                          'If trying again does not help, close the app fully and reopen it.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () => setState(() => _ready = _load()),
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
                  )
                : const CircularProgressIndicator(),
          ),
        );
      },
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store, required this.engine});

  final AppStore store;
  final UciEngine engine;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _tab = 0;

  /// Stops the engine whenever the app leaves the screen; the next move
  /// starts it again. Left running in the background, it can outlive the
  /// app's screen being torn down by Android, and a stranded engine blocks a
  /// new one from starting until the whole app is killed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      widget.engine.suspend();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final error = widget.store.loadError;
    if (error != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Saved data could not be read'),
            content: const Text(
              'Your data file is damaged, so the app started empty. The damaged file was kept '
              'next to it with ".unreadable" added to its name. You can restore a backup from '
              'Settings.',
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
          ),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Backdrop(
        child: SafeArea(
          child: IndexedStack(
            index: _tab,
            children: [
              PlayScreen(store: widget.store, engine: widget.engine),
              RecordScreen(store: widget.store),
              SettingsScreen(store: widget.store, engine: widget.engine),
            ],
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.sports_esports_outlined), label: 'Play'),
          NavigationDestination(icon: Icon(Icons.insights_outlined), label: 'Record'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'Settings'),
        ],
      ),
    );
  }
}
