import 'package:material_ui/material_ui.dart';

import '../models/tafaron_models.dart';
import '../services/api_client.dart';
import '../state/match_controller.dart';
import '../theme/tafaron_theme.dart';
import '../widgets/playing_card.dart';
import 'rules_screen.dart';
import 'stats_history_screen.dart';

/// Captures match preferences chosen by the player in [LobbyScreen].
@immutable
class MatchLaunchConfig {
  const MatchLaunchConfig({
    required this.playerName,
    required this.playerPosition,
    required this.mode,
    required this.botDifficulty,
  });

  final String playerName;
  final int playerPosition;
  final String mode;
  final String botDifficulty;

  String get category => 'offline_$botDifficulty';
}

/// Entry lobby screen for configuring and launching a single-player Tafaron match.
class LobbyScreen extends StatefulWidget {
  const LobbyScreen({
    super.key,
    required this.controller,
    required this.currentBaseUrl,
    this.initialConfig = const MatchLaunchConfig(
      playerName: 'Player',
      playerPosition: TafaronSeat.south,
      mode: 'standard_24',
      botDifficulty: 'player',
    ),
    this.onConfigChanged,
    this.onBaseUrlChanged,
    this.onCheckHealth,
    this.isDarkMode = true,
    this.onToggleTheme,
  });

  final MatchController controller;
  final String currentBaseUrl;
  final MatchLaunchConfig initialConfig;
  final ValueChanged<MatchLaunchConfig>? onConfigChanged;
  final MatchController? Function(String baseUrl)? onBaseUrlChanged;
  final Future<HealthStatusModel> Function(String baseUrl)? onCheckHealth;
  final bool isDarkMode;
  final VoidCallback? onToggleTheme;

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _urlController;
  late int _selectedSeat;
  late String _selectedMode;
  late String _selectedDifficulty;

  bool _showServerSettings = false;
  bool _checkingHealth = false;
  HealthStatusModel? _healthStatus;
  String? _healthError;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.initialConfig.playerName,
    );
    _urlController = TextEditingController(text: widget.currentBaseUrl);
    _selectedSeat = widget.initialConfig.playerPosition;
    _selectedMode = widget.initialConfig.mode;
    _selectedDifficulty = widget.initialConfig.botDifficulty;
  }

  @override
  void didUpdateWidget(covariant LobbyScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentBaseUrl != widget.currentBaseUrl &&
        _urlController.text.trim() != widget.currentBaseUrl) {
      _urlController.text = widget.currentBaseUrl;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  MatchLaunchConfig get _currentConfig {
    final trimmed = _nameController.text.trim();
    return MatchLaunchConfig(
      playerName: trimmed.isEmpty ? 'Player' : trimmed,
      playerPosition: _selectedSeat,
      mode: _selectedMode,
      botDifficulty: _selectedDifficulty,
    );
  }

  MatchController? _resolveControllerForUrl() {
    var activeController = widget.controller;
    if (widget.onBaseUrlChanged != null) {
      final candidateUrl = _urlController.text.trim();
      if (candidateUrl.isNotEmpty) {
        try {
          final normalized = TafaronApiClient.normalizeBaseUrl(candidateUrl);
          if (normalized != widget.currentBaseUrl) {
            activeController =
                widget.onBaseUrlChanged!(normalized) ?? activeController;
          }
        } catch (e) {
          setState(() => _healthError = 'Invalid server URL: $e');
          return null;
        }
      }
    }
    return activeController;
  }

  Future<void> _startMatch() async {
    final config = _currentConfig;
    widget.onConfigChanged?.call(config);
    final activeController = _resolveControllerForUrl();
    if (activeController == null) {
      return;
    }

    await activeController.createMatch(
      mode: config.mode,
      category: config.category,
      playerName: config.playerName,
      playerPosition: config.playerPosition,
      botDifficulty: config.botDifficulty,
    );
  }

  Future<void> _pingHealth() async {
    final rawUrl = _urlController.text.trim();
    final String normalizedUrl;
    try {
      normalizedUrl = TafaronApiClient.normalizeBaseUrl(
        rawUrl.isEmpty ? widget.currentBaseUrl : rawUrl,
      );
    } catch (e) {
      setState(() {
        _healthStatus = null;
        _healthError = 'Invalid URL: $e';
      });
      return;
    }

    widget.onBaseUrlChanged?.call(normalizedUrl);
    setState(() {
      _checkingHealth = true;
      _healthError = null;
    });

    try {
      final HealthStatusModel status;
      if (widget.onCheckHealth != null) {
        status = await widget.onCheckHealth!(normalizedUrl);
      } else {
        final tempClient = TafaronApiClient(baseUrl: normalizedUrl);
        try {
          status = await tempClient.checkHealth();
        } finally {
          tempClient.close();
        }
      }
      if (!mounted) return;
      setState(() {
        _healthStatus = status;
        _healthError = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _healthStatus = null;
        _healthError = e.displayMessage;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _healthStatus = null;
        _healthError = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() => _checkingHealth = false);
      }
    }
  }

  void _openRules() {
    final activeController = _resolveControllerForUrl();
    if (activeController == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RulesScreen(controller: activeController),
      ),
    );
  }

  void _openStatsHistory() {
    final activeController = _resolveControllerForUrl();
    if (activeController == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StatsHistoryScreen(controller: activeController),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final isBusy = widget.controller.isBusy;
        final error = widget.controller.errorMessage;

        return Scaffold(
          body: DecoratedBox(
            decoration: TafaronTheme.tableFeltDecoration(isDark: isDark),
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 20,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 660),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildHeroHeader(context, theme, palette, isDark),
                        const SizedBox(height: 18),
                        if (error != null) ...[
                          _ErrorBanner(
                            message: error,
                            onDismiss: widget.controller.clearError,
                          ),
                          const SizedBox(height: 14),
                        ],
                        _buildSetupCard(context, theme, palette, isBusy),
                        const SizedBox(height: 14),
                        _buildSecondaryActions(context, isBusy),
                        const SizedBox(height: 14),
                        _buildServerConfigCard(context, theme, palette),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeroHeader(
    BuildContext context,
    ThemeData theme,
    TafaronColors palette,
    bool isDark,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 72,
          height: 76,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                top: 4,
                child: Transform.rotate(
                  angle: -0.14,
                  child: const CardBackWidget(isCompact: true),
                ),
              ),
              Positioned(
                left: 18,
                top: 0,
                child: Transform.rotate(
                  angle: 0.08,
                  child: const PlayingCardWidget(
                    suit: 'Cœur',
                    rank: 7,
                    rankName: 'Roi',
                    shortLabel: 'R♥',
                    isCompact: true,
                    isPlayable: true,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'TAFARON',
                          maxLines: 1,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.4,
                            color: isDark
                                ? palette.brassBright
                                : theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (widget.onToggleTheme != null)
                    IconButton(
                      onPressed: widget.onToggleTheme,
                      tooltip: widget.isDarkMode
                          ? 'Switch to light surface'
                          : 'Switch to emerald table',
                      icon: Icon(
                        widget.isDarkMode
                            ? Icons.light_mode_outlined
                            : Icons.dark_mode_outlined,
                      ),
                    ),
                ],
              ),
              Text(
                'French Barbu · 4 Players · 6 Classic Contracts',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSetupCard(
    BuildContext context,
    ThemeData theme,
    TafaronColors palette,
    bool isBusy,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('New Table Setup', style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              controller: _nameController,
              enabled: !isBusy,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Player Name',
                hintText: 'Player',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Table Seat (Counter-Clockwise Order)',
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              segments: [
                for (var pos = 0; pos < TafaronSeat.names.length; pos++)
                  ButtonSegment<int>(
                    value: pos,
                    label: Text(TafaronSeat.names[pos]),
                  ),
              ],
              selected: <int>{_selectedSeat},
              onSelectionChanged: isBusy
                  ? null
                  : (selection) =>
                        setState(() => _selectedSeat = selection.first),
            ),
            const SizedBox(height: 18),
            Text(
              'Match Length',
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _ChoiceTile(
                    title: 'Standard · 24 Deals',
                    subtitle: '4 announcer series × 6 contracts',
                    selected: _selectedMode == 'standard_24',
                    enabled: !isBusy,
                    onTap: () => setState(() => _selectedMode = 'standard_24'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ChoiceTile(
                    title: 'Quick · 6 Deals',
                    subtitle: '1 deal per contract',
                    selected: _selectedMode == 'quick_6',
                    enabled: !isBusy,
                    onTap: () => setState(() => _selectedMode = 'quick_6'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              'Bot Difficulty',
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment<String>(value: 'baby', label: Text('Baby')),
                ButtonSegment<String>(value: 'player', label: Text('Player')),
                ButtonSegment<String>(value: 'expert', label: Text('Expert')),
              ],
              selected: <String>{_selectedDifficulty},
              onSelectionChanged: isBusy
                  ? null
                  : (selection) =>
                        setState(() => _selectedDifficulty = selection.first),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              key: const Key('start_match_button'),
              onPressed: isBusy ? null : _startMatch,
              icon: isBusy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.style_rounded),
              label: Text(isBusy ? 'Dealing Cards...' : 'Start Match'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSecondaryActions(BuildContext context, bool isBusy) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            key: const Key('open_rules_button'),
            onPressed: isBusy ? null : _openRules,
            icon: const Icon(Icons.menu_book_rounded),
            label: const Text('Rules'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton.icon(
            key: const Key('open_stats_button'),
            onPressed: isBusy ? null : _openStatsHistory,
            icon: const Icon(Icons.bar_chart_rounded),
            label: const Text('Stats & History'),
          ),
        ),
      ],
    );
  }

  Widget _buildServerConfigCard(
    BuildContext context,
    ThemeData theme,
    TafaronColors palette,
  ) {
    return Card(
      child: Column(
        children: [
          ListTile(
            key: const Key('server_settings_toggle'),
            leading: Icon(
              _healthStatus?.isOk == true
                  ? Icons.cloud_done_rounded
                  : _healthError != null
                  ? Icons.cloud_off_rounded
                  : Icons.dns_outlined,
              color: _healthStatus?.isOk == true
                  ? palette.positiveScore
                  : _healthError != null
                  ? palette.negativeScore
                  : theme.colorScheme.onSurfaceVariant,
            ),
            title: const Text('Backend Server'),
            subtitle: Text(
              widget.currentBaseUrl,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_healthStatus != null)
                  Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: palette.positiveScore.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${_healthStatus!.status} v${_healthStatus!.version}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: palette.positiveScore,
                      ),
                    ),
                  ),
                Icon(
                  _showServerSettings
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                ),
              ],
            ),
            onTap: () =>
                setState(() => _showServerSettings = !_showServerSettings),
          ),
          if (_showServerSettings)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('backend_url_field'),
                          controller: _urlController,
                          decoration: const InputDecoration(
                            labelText: 'API Base URL',
                            hintText: 'http://localhost:8080',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton.icon(
                        key: const Key('ping_health_button'),
                        onPressed: _checkingHealth ? null : _pingHealth,
                        icon: _checkingHealth
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.network_check_rounded, size: 18),
                        label: const Text('Ping'),
                      ),
                    ],
                  ),
                  if (_healthError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _healthError!,
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.negativeScore,
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);

    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected
              ? theme.colorScheme.primaryContainer.withValues(alpha: 0.55)
              : theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? palette.brassGold
                : theme.colorScheme.outlineVariant,
            width: selected ? 1.8 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.error.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            color: theme.colorScheme.onErrorContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: theme.colorScheme.onErrorContainer),
            ),
          ),
          IconButton(
            onPressed: onDismiss,
            icon: Icon(
              Icons.close_rounded,
              color: theme.colorScheme.onErrorContainer,
            ),
            tooltip: 'Dismiss',
          ),
        ],
      ),
    );
  }
}
