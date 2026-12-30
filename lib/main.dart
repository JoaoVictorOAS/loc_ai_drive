import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';

import 'screens/history_screen.dart';
import 'screens/map_screen.dart';
import 'screens/settings_screen.dart';
import 'services/background_sync_service.dart';
import 'state/app_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const backgroundSync = BackgroundSyncService();
  try {
    await backgroundSync.initialize();
  } catch (_) {
    // Supported on Android/iOS; safely skipped on other targets.
  }
  runApp(const LocAiDriveApp());
}

class LocAiDriveApp extends StatefulWidget {
  const LocAiDriveApp({
    super.key,
    this.controller,
    this.autoInit = true,
    this.mapPlaceholderBuilder,
    this.tileProvider,
  });

  final AppController? controller;
  final bool autoInit;
  final WidgetBuilder? mapPlaceholderBuilder;
  final TileProvider? tileProvider;

  @override
  State<LocAiDriveApp> createState() => _LocAiDriveAppState();
}

class _LocAiDriveAppState extends State<LocAiDriveApp> {
  late final AppController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? AppController();
    if (widget.autoInit) {
      _controller.init();
    }
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lightScheme = ColorScheme.fromSeed(
      seedColor: Colors.teal,
      secondary: Colors.indigo,
      brightness: Brightness.light,
    );
    final darkScheme = ColorScheme.fromSeed(
      seedColor: Colors.teal,
      secondary: Colors.indigoAccent,
      brightness: Brightness.dark,
    );

    return MaterialApp(
      title: 'LocAI Drive',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: lightScheme,
        cardTheme: const CardThemeData(elevation: 1),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: darkScheme,
        cardTheme: const CardThemeData(elevation: 1),
      ),
      home: HomeShell(
        controller: _controller,
        mapPlaceholderBuilder: widget.mapPlaceholderBuilder,
        tileProvider: widget.tileProvider,
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.controller,
    this.mapPlaceholderBuilder,
    this.tileProvider,
  });

  final AppController controller;
  final WidgetBuilder? mapPlaceholderBuilder;
  final TileProvider? tileProvider;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;
  String? _lastShownError;
  String? _lastShownStatus;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_handleMessages);
  }

  @override
  void didUpdateWidget(covariant HomeShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleMessages);
      widget.controller.addListener(_handleMessages);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleMessages);
    super.dispose();
  }

  void _handleMessages() {
    if (!mounted) return;
    final error = widget.controller.lastError;
    final status = widget.controller.lastStatusMessage;

    if (error != null && error != _lastShownError) {
      _lastShownError = error;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(error),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
    } else if (error == null) {
      _lastShownError = null;
    }

    if (status != null && status != _lastShownStatus) {
      _lastShownStatus = status;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(status),
          ),
        );
    } else if (status == null) {
      _lastShownStatus = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final screens = <Widget>[
          MapScreen(
            controller: widget.controller,
            mapPlaceholderBuilder: widget.mapPlaceholderBuilder,
            tileProvider: widget.tileProvider,
          ),
          HistoryScreen(controller: widget.controller),
          SettingsScreen(controller: widget.controller),
        ];

        return Scaffold(
          body: IndexedStack(index: _selectedIndex, children: screens),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (index) {
              setState(() => _selectedIndex = index);
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.map_outlined),
                selectedIcon: Icon(Icons.map),
                label: 'Mapa',
              ),
              NavigationDestination(
                icon: Icon(Icons.history_outlined),
                selectedIcon: Icon(Icons.history),
                label: 'Histórico & IA',
              ),
              NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings),
                label: 'Configurações',
              ),
            ],
          ),
        );
      },
    );
  }
}
