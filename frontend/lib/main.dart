import 'package:material_ui/material_ui.dart';

import 'models/tafaron_models.dart';
import 'screens/game_table_screen.dart';
import 'screens/lobby_screen.dart';
import 'services/api_client.dart';
import 'services/match_ws_client.dart';
import 'state/match_controller.dart';
import 'theme/tafaron_theme.dart';

void main() {
  runApp(const TafaronApp());
}

/// Root widget for the Tafaron card game application.
///
/// Accepts an optional [controller] for dependency injection in tests; by default
/// wires a live [TafaronApiClient], [MatchWsClient], and [MatchController].
class TafaronApp extends StatefulWidget {
  const TafaronApp({
    super.key,
    this.controller,
    this.initialBaseUrl,
    this.onCheckHealth,
    this.controllerBuilder,
  });

  final MatchController? controller;
  final String? initialBaseUrl;
  final Future<HealthStatusModel> Function(String baseUrl)? onCheckHealth;
  final MatchController Function(String baseUrl)? controllerBuilder;

  @override
  State<TafaronApp> createState() => _TafaronAppState();
}

class _TafaronAppState extends State<TafaronApp> {
  late String _baseUrl;
  MatchController? _ownedController;
  ThemeMode _themeMode = ThemeMode.dark;
  MatchLaunchConfig _launchConfig = const MatchLaunchConfig(
    playerName: 'Player',
    playerPosition: TafaronSeat.south,
    mode: 'standard_24',
    botDifficulty: 'player',
  );

  MatchController get _activeController =>
      widget.controller ?? _ownedController!;

  @override
  void initState() {
    super.initState();
    _baseUrl = TafaronApiClient.normalizeBaseUrl(
      widget.initialBaseUrl ?? TafaronApiClient.resolveDefaultBaseUrl(),
    );
    if (widget.controller == null) {
      _ownedController = _buildController(_baseUrl);
    }
  }

  @override
  void didUpdateWidget(covariant TafaronApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      if (widget.controller != null) {
        _ownedController?.dispose();
        _ownedController = null;
      } else {
        _ownedController ??= _buildController(_baseUrl);
      }
    }
  }

  @override
  void dispose() {
    _ownedController?.dispose();
    super.dispose();
  }

  MatchController _buildController(String baseUrl) {
    final custom = widget.controllerBuilder;
    if (custom != null) {
      return custom(baseUrl);
    }
    final apiClient = TafaronApiClient(baseUrl: baseUrl);
    final wsClient = MatchWsClient(baseUrl: baseUrl);
    return MatchController(apiClient: apiClient, wsClient: wsClient);
  }

  MatchController _updateBaseUrl(String newBaseUrl) {
    final normalized = TafaronApiClient.normalizeBaseUrl(newBaseUrl);
    if (normalized == _baseUrl) {
      return _activeController;
    }
    setState(() {
      _baseUrl = normalized;
      if (widget.controller == null) {
        _ownedController?.dispose();
        _ownedController = _buildController(normalized);
      }
    });
    return _activeController;
  }

  void _toggleTheme() {
    setState(() {
      _themeMode = _themeMode == ThemeMode.dark
          ? ThemeMode.light
          : ThemeMode.dark;
    });
  }

  Future<void> _playAgain() async {
    await _activeController.createMatch(
      mode: _launchConfig.mode,
      category: _launchConfig.category,
      playerName: _launchConfig.playerName,
      playerPosition: _launchConfig.playerPosition,
      botDifficulty: _launchConfig.botDifficulty,
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tafaron',
      debugShowCheckedModeBanner: false,
      theme: TafaronTheme.lightTheme,
      darkTheme: TafaronTheme.darkTheme,
      themeMode: _themeMode,
      home: AnimatedBuilder(
        animation: _activeController,
        builder: (context, _) {
          if (_activeController.matchState == null) {
            return LobbyScreen(
              controller: _activeController,
              currentBaseUrl: _baseUrl,
              initialConfig: _launchConfig,
              onConfigChanged: (cfg) => _launchConfig = cfg,
              onBaseUrlChanged: _updateBaseUrl,
              onCheckHealth: widget.onCheckHealth,
              isDarkMode: _themeMode == ThemeMode.dark,
              onToggleTheme: _toggleTheme,
            );
          }

          return GameTableScreen(
            controller: _activeController,
            humanPlayerName: _launchConfig.playerName,
            onPlayAgain: _playAgain,
          );
        },
      ),
    );
  }
}
