import 'package:flutter/services.dart';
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
  late final TextEditingController _roomCodeController;
  late final String _sessionPlayerId;
  late int _selectedSeat;
  late String _selectedMode;
  late String _selectedDifficulty;
  String _roomVisibility = 'private';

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
    _roomCodeController = TextEditingController();
    _selectedSeat = widget.initialConfig.playerPosition;
    _selectedMode = widget.initialConfig.mode;
    _selectedDifficulty = widget.initialConfig.botDifficulty;
    _sessionPlayerId =
        'player_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}_${identityHashCode(this).toRadixString(36)}';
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
    _roomCodeController.dispose();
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
          final errorText = 'Invalid server URL: $e';
          setState(() {
            _healthError = errorText;
            if (!_showServerSettings) {
              _showServerSettings = true;
            }
          });
          if (mounted) {
            final messenger = ScaffoldMessenger.maybeOf(context);
            messenger?.hideCurrentSnackBar();
            messenger?.showSnackBar(SnackBar(content: Text(errorText)));
          }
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
        final error =
            widget.controller.errorMessage ?? widget.controller.roomsError;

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
                        _buildOnlineRoomCard(context, theme, palette, isBusy),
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
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                visualDensity: VisualDensity.compact,
              ),
              segments: [
                for (var pos = 0; pos < TafaronSeat.names.length; pos++)
                  ButtonSegment<int>(
                    value: pos,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        TafaronSeat.names[pos],
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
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
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _ChoiceTile(
                      title: 'Standard · 24 Deals',
                      subtitle: '4 announcer series × 6 contracts',
                      selected: _selectedMode == 'standard_24',
                      enabled: !isBusy,
                      onTap: () =>
                          setState(() => _selectedMode = 'standard_24'),
                    ),
                  ),
                  const SizedBox(width: 12),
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

  Future<void> _createOnlineRoom() async {
    final config = _currentConfig;
    widget.onConfigChanged?.call(config);
    final activeController = _resolveControllerForUrl();
    if (activeController == null) {
      return;
    }
    await activeController.createOnlineRoom(
      visibility: _roomVisibility,
      playerId: _sessionPlayerId,
      playerName: config.playerName,
      mode: config.mode,
    );
  }

  Future<void> _matchmakePublic() async {
    final config = _currentConfig;
    widget.onConfigChanged?.call(config);
    final activeController = _resolveControllerForUrl();
    if (activeController == null) {
      return;
    }
    await activeController.matchmakePublic(
      playerId: _sessionPlayerId,
      playerName: config.playerName,
      mode: config.mode,
    );
  }

  Future<void> _refreshPublicRooms() async {
    final activeController = _resolveControllerForUrl();
    if (activeController == null) {
      return;
    }
    await activeController.refreshPublicRooms();
  }

  Future<void> _joinRoomByCode([String? explicitCode]) async {
    final config = _currentConfig;
    widget.onConfigChanged?.call(config);
    final activeController = _resolveControllerForUrl();
    if (activeController == null) {
      return;
    }
    await activeController.joinPrivateRoom(
      code: explicitCode ?? _roomCodeController.text,
      playerId: _sessionPlayerId,
      playerName: config.playerName,
    );
  }

  Future<void> _copyRoomCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Room code $code copied to clipboard'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Widget _buildOnlineRoomCard(
    BuildContext context,
    ThemeData theme,
    TafaronColors palette,
    bool isBusy,
  ) {
    final room = widget.controller.currentRoom;
    if (room != null) {
      return _buildWaitingRoomCard(context, theme, palette, room, isBusy);
    }

    final publicRooms = widget.controller.publicRooms;

    return Card(
      key: const Key('online_room_card'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.public_rounded, color: palette.brassGold, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Online Multiplayer Room',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Play with 4 human players in a public or private room.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Room Visibility',
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              key: const Key('room_visibility_selector'),
              segments: const [
                ButtonSegment<String>(
                  value: 'private',
                  icon: Icon(Icons.lock_outline_rounded, size: 16),
                  label: Text('Private'),
                ),
                ButtonSegment<String>(
                  value: 'public',
                  icon: Icon(Icons.public_rounded, size: 16),
                  label: Text('Public'),
                ),
              ],
              selected: <String>{_roomVisibility},
              onSelectionChanged: isBusy
                  ? null
                  : (selection) =>
                        setState(() => _roomVisibility = selection.first),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  key: const Key('create_room_button'),
                  onPressed: isBusy ? null : _createOnlineRoom,
                  icon: const Icon(Icons.add_circle_outline_rounded),
                  label: Text(
                    _roomVisibility == 'public'
                        ? 'Create Public Room'
                        : 'Create Private Room',
                  ),
                ),
                if (_roomVisibility == 'public')
                  OutlinedButton.icon(
                    key: const Key('matchmake_public_button'),
                    onPressed: isBusy ? null : _matchmakePublic,
                    icon: const Icon(Icons.search_rounded),
                    label: const Text('Find Public Match'),
                  ),
              ],
            ),
            if (_roomVisibility == 'public') ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Open Public Rooms',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    key: const Key('refresh_public_rooms_button'),
                    onPressed: isBusy ? null : _refreshPublicRooms,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Refresh'),
                  ),
                ],
              ),
              if (publicRooms.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    'No open public rooms loaded. Tap Refresh or Find Public Match.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                for (final openRoom in publicRooms)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Room ${openRoom.code}',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${openRoom.mode} · ${openRoom.playerCount}/${openRoom.maxPlayers} players',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        FilledButton.tonal(
                          key: Key('join_public_room_${openRoom.roomId}'),
                          onPressed: isBusy
                              ? null
                              : () => _joinRoomByCode(openRoom.code),
                          child: Text(openRoom.isFull ? 'Full' : 'Join'),
                        ),
                      ],
                    ),
                  ),
            ],
            const Divider(height: 28),
            Text(
              'Join Private Room by Code',
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('join_room_code_field'),
                    controller: _roomCodeController,
                    enabled: !isBusy,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Room Code',
                      hintText: 'e.g. TAF123',
                      isDense: true,
                      prefixIcon: Icon(Icons.vpn_key_outlined),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  key: const Key('join_room_button'),
                  onPressed: isBusy ? null : () => _joinRoomByCode(),
                  child: const Text('Join'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWaitingRoomCard(
    BuildContext context,
    ThemeData theme,
    TafaronColors palette,
    RoomModel room,
    bool isBusy,
  ) {
    final canStart = room.playerCount == 4;

    return Card(
      key: const Key('waiting_room_card'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      room.isPublic
                          ? Icons.public_rounded
                          : Icons.lock_outline_rounded,
                      color: palette.brassGold,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      room.isPublic ? 'Public Room' : 'Private Room',
                      style: theme.textTheme.titleLarge,
                    ),
                  ],
                ),
                Container(
                  key: const Key('room_player_count_badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: canStart
                        ? palette.positiveScore.withValues(alpha: 0.16)
                        : palette.brassGold.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: canStart
                          ? palette.positiveScore.withValues(alpha: 0.5)
                          : palette.brassGold.withValues(alpha: 0.55),
                    ),
                  ),
                  child: Text(
                    '${room.playerCount}/${room.maxPlayers} Players',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: canStart
                          ? palette.positiveScore
                          : palette.brassBright,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: palette.brassGold.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Shareable Room Code',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          room.code,
                          key: const Key('room_code_display'),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('copy_room_code_button'),
                    onPressed: () => _copyRoomCode(room.code),
                    tooltip: 'Copy room code',
                    icon: const Icon(Icons.copy_rounded),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              '4-Seat Roster',
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            for (var seat = 0; seat < 4; seat++)
              _buildSeatRow(context, theme, palette, room, seat),
            if (!canStart) ...[
              const SizedBox(height: 10),
              Text(
                room.playerCount < 4
                    ? 'Waiting for ${4 - room.playerCount} more player(s). Cannot start without 4 players.'
                    : 'Room exceeds 4 players.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  key: const Key('start_room_button'),
                  onPressed: isBusy
                      ? null
                      : () => widget.controller.startCurrentRoom(
                          playerId: _sessionPlayerId,
                        ),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Start Match'),
                ),
                OutlinedButton.icon(
                  key: const Key('refresh_room_button'),
                  onPressed: isBusy
                      ? null
                      : () => widget.controller.refreshCurrentRoom(),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Refresh'),
                ),
                TextButton.icon(
                  key: const Key('leave_room_button'),
                  onPressed: isBusy
                      ? null
                      : () => widget.controller.leaveCurrentRoom(
                          playerId: _sessionPlayerId,
                        ),
                  icon: const Icon(Icons.exit_to_app_rounded),
                  label: const Text('Leave'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSeatRow(
    BuildContext context,
    ThemeData theme,
    TafaronColors palette,
    RoomModel room,
    int seatIndex,
  ) {
    RoomPlayerModel? occupant;
    for (final p in room.players) {
      if (p.position == seatIndex) {
        occupant = p;
        break;
      }
    }
    if (occupant == null && seatIndex < room.players.length) {
      final candidate = room.players[seatIndex];
      if (!TafaronSeat.isValid(candidate.position)) {
        occupant = candidate;
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: occupant != null
                ? palette.brassGold.withValues(alpha: 0.45)
                : theme.colorScheme.outlineVariant,
          ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 56,
              child: Text(
                TafaronSeat.nameOf(seatIndex),
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            Expanded(
              child: Text(
                occupant != null
                    ? occupant.playerName
                    : 'Waiting for player...',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: occupant != null
                      ? FontWeight.w700
                      : FontWeight.w400,
                  color: occupant != null
                      ? theme.colorScheme.onSurface
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            if (occupant != null && occupant.isHost)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: palette.brassGold.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Host',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: palette.brassBright,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSecondaryActions(BuildContext context, bool isBusy) {
    final buttonStyle = OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            key: const Key('open_rules_button'),
            style: buttonStyle,
            onPressed: isBusy ? null : _openRules,
            icon: const Icon(Icons.menu_book_rounded),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Rules', maxLines: 1, softWrap: false),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton.icon(
            key: const Key('open_stats_button'),
            style: buttonStyle,
            onPressed: isBusy ? null : _openStatsHistory,
            icon: const Icon(Icons.bar_chart_rounded),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Stats & History', maxLines: 1, softWrap: false),
            ),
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
