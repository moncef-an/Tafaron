import 'package:material_ui/material_ui.dart';

import '../models/tafaron_models.dart';
import '../state/match_controller.dart';
import '../theme/tafaron_theme.dart';
import '../widgets/playing_card.dart';
import '../widgets/reussite_board_view.dart';
import '../widgets/seat_badge.dart';
import 'rules_screen.dart';
import 'stats_history_screen.dart';

/// Main emerald-felt card table screen for active Tafaron gameplay.
class GameTableScreen extends StatelessWidget {
  const GameTableScreen({
    super.key,
    required this.controller,
    this.humanPlayerName = 'Player',
    this.onPlayAgain,
  });

  final MatchController controller;
  final String humanPlayerName;
  final Future<void> Function()? onPlayAgain;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final state = controller.matchState;
        if (state == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final humanPos = controller.humanPosition ?? TafaronSeat.north;
        final order = TafaronSeat.relativeOrder(humanPos);
        final error = controller.errorMessage;

        return Scaffold(
          body: DecoratedBox(
            decoration: TafaronTheme.tableFeltDecoration(isDark: isDark),
            child: SafeArea(
              child: Stack(
                children: [
                  Column(
                    children: [
                      _TopHudBar(
                        controller: controller,
                        state: state,
                        onOpenRules: () => _openRules(context),
                        onRequestLeave: () => _confirmLeave(context, state),
                      ),
                      if (controller.recentBotEvents.isNotEmpty)
                        _BotEventsStrip(events: controller.recentBotEvents),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final isWide = constraints.maxWidth >= 720;
                            final isCompact = constraints.maxWidth < 540;
                            return _buildTableBody(
                              context: context,
                              state: state,
                              humanPos: humanPos,
                              order: order,
                              isWide: isWide,
                              isCompact: isCompact,
                            );
                          },
                        ),
                      ),
                      _HumanHandTray(
                        controller: controller,
                        state: state,
                        humanPos: humanPos,
                        humanName: _displayNameForSeat(
                          humanPos,
                          state,
                          humanPos,
                        ),
                      ),
                    ],
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      ignoring: !controller.isDealFinished,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        child: controller.isDealFinished
                            ? _DealFinishedOverlay(
                                key: const ValueKey<String>('deal_overlay'),
                                controller: controller,
                                state: state,
                                humanPos: humanPos,
                                nameOfSeat: (pos) =>
                                    _displayNameForSeat(pos, state, humanPos),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      ignoring: !controller.isMatchFinished,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 240),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        child: controller.isMatchFinished
                            ? _MatchFinishedOverlay(
                                key: const ValueKey<String>('match_overlay'),
                                controller: controller,
                                state: state,
                                humanPos: humanPos,
                                onPlayAgain: onPlayAgain,
                                onOpenStats: () => _openStats(context),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                  ),
                  if (error != null)
                    Positioned(
                      top: 8,
                      left: 12,
                      right: 12,
                      child: _TableErrorBanner(
                        message: error,
                        onDismiss: controller.clearError,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTableBody({
    required BuildContext context,
    required MatchStateModel state,
    required int humanPos,
    required List<int> order,
    required bool isWide,
    required bool isCompact,
  }) {
    final rightSeat = order[1];
    final topSeat = order[2];
    final leftSeat = order[3];

    final dealDeltas = controller.currentDealScoreDelta;
    Widget buildBadge(int seat, {bool compact = false}) {
      return SeatBadgeWidget(
        key: Key('seat_badge_$seat'),
        playerName: _displayNameForSeat(seat, state, humanPos),
        seatLabel: TafaronSeat.nameOf(seat),
        cardCount: _cardCountForSeat(seat, state, humanPos),
        isAnnouncer: state.announcer == seat,
        isCurrentTurn:
            (state.isPlayingDeal || state.isWaitingContract) &&
            state.currentTurn == seat,
        isHuman: seat == humanPos,
        score: state.scoreForSeat(seat),
        isCompact: compact,
        statusText: _statusTextForSeat(seat, state),
        lastDelta: dealDeltas?[TafaronSeat.nameOf(seat)],
      );
    }

    final centerArena = _CenterArena(
      controller: controller,
      state: state,
      order: order,
      isCompact: isCompact,
      nameOfSeat: (pos) => _displayNameForSeat(pos, state, humanPos),
    );

    if (isWide) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          children: [
            buildBadge(topSeat),
            const SizedBox(height: 8),
            Expanded(
              child: Row(
                children: [
                  buildBadge(leftSeat),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(child: centerArena),
                    ),
                  ),
                  const SizedBox(width: 12),
                  buildBadge(rightSeat),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                buildBadge(leftSeat, compact: true),
                const SizedBox(width: 6),
                buildBadge(topSeat, compact: true),
                const SizedBox(width: 6),
                buildBadge(rightSeat, compact: true),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Center(child: SingleChildScrollView(child: centerArena)),
          ),
        ],
      ),
    );
  }

  String _displayNameForSeat(int seat, MatchStateModel state, int humanPos) {
    if (seat == humanPos && humanPlayerName.trim().isNotEmpty) {
      return humanPlayerName.trim();
    }
    for (final rank in state.rankings) {
      if (rank.position == seat && rank.playerName.trim().isNotEmpty) {
        return rank.playerName.trim();
      }
    }
    for (final evt in controller.recentBotEvents) {
      if (evt.position == seat && evt.playerName.trim().isNotEmpty) {
        return evt.playerName.trim();
      }
    }
    return TafaronSeat.nameOf(seat);
  }

  int _cardCountForSeat(int seat, MatchStateModel state, int humanPos) {
    if (seat == humanPos) {
      return state.humanHand.length;
    }
    return state.opponentCardCountForSeat(seat) ?? 0;
  }

  String? _statusTextForSeat(int seat, MatchStateModel state) {
    final finishers = state.reussiteBoard?.finishers ?? const <int>[];
    final finishIdx = finishers.indexOf(seat);
    if (finishIdx == 0) return '1st Out (+200)';
    if (finishIdx == 1) return '2nd Out (+120)';

    for (final evt in controller.recentBotEvents.reversed) {
      if (evt.position == seat) {
        if (evt.isPass) return 'Passed';
        if (evt.action == 'contract_selected' && evt.contract != null) {
          return 'Chose ${ContractMapper.toDisplayName(evt.contract!)}';
        }
        break;
      }
    }
    return null;
  }

  void _openRules(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RulesScreen(controller: controller),
      ),
    );
  }

  void _openStats(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StatsHistoryScreen(controller: controller),
      ),
    );
  }

  Future<void> _confirmLeave(
    BuildContext context,
    MatchStateModel state,
  ) async {
    if (state.isMatchFinished) {
      await controller.leaveMatch();
      return;
    }
    final shouldLeave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Leave Match?'),
        content: const Text(
          'Leaving returns to the lobby and disconnects from the current table.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (shouldLeave == true) {
      await controller.leaveMatch();
    }
  }
}

class _TopHudBar extends StatelessWidget {
  const _TopHudBar({
    required this.controller,
    required this.state,
    required this.onOpenRules,
    required this.onRequestLeave,
  });

  final MatchController controller;
  final MatchStateModel state;
  final VoidCallback onOpenRules;
  final VoidCallback onRequestLeave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);
    final activeContract = state.activeContract;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest.withValues(alpha: 0.72),
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _HudPill(
                icon: Icons.layers_outlined,
                label:
                    'Deal ${state.currentDeal}/${state.totalDeals} · Series ${state.currentSeries}',
              ),
              if (activeContract != null)
                Tooltip(
                  message: activeContract.description,
                  child: _HudPill(
                    icon: Icons.style_rounded,
                    label:
                        '${activeContract.name} (${activeContract.totalDealPoints > 0 ? '+${activeContract.totalDealPoints}' : activeContract.totalDealPoints})',
                    accentColor: palette.brassGold,
                  ),
                )
              else
                _HudPill(
                  icon: Icons.hourglass_top_rounded,
                  label: 'Waiting Contract',
                  accentColor: palette.brassGold,
                ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _WsStatusChip(
                connected: controller.wsConnected,
                onReconnect: controller.wsConnected
                    ? null
                    : () => controller.reconnectWebSocket(),
              ),
              IconButton(
                key: const Key('table_rules_button'),
                onPressed: onOpenRules,
                tooltip: 'Rules',
                icon: const Icon(Icons.menu_book_rounded, size: 20),
              ),
              IconButton(
                key: const Key('leave_match_button'),
                onPressed: onRequestLeave,
                tooltip: 'Leave Match',
                icon: const Icon(Icons.exit_to_app_rounded, size: 20),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HudPill extends StatelessWidget {
  const _HudPill({required this.icon, required this.label, this.accentColor});

  final IconData icon;
  final String label;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: (accentColor ?? theme.colorScheme.outlineVariant).withValues(
            alpha: accentColor != null ? 0.65 : 1.0,
          ),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 14,
            color: accentColor ?? theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _WsStatusChip extends StatelessWidget {
  const _WsStatusChip({required this.connected, this.onReconnect});

  final bool connected;
  final VoidCallback? onReconnect;

  @override
  Widget build(BuildContext context) {
    final palette = TafaronColors.of(context);
    final color = connected ? palette.positiveScore : palette.brassBright;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: color.withValues(alpha: 0.45)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 5),
              Text(
                connected ? 'Live' : 'REST',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ),
        if (!connected && onReconnect != null)
          IconButton(
            key: const Key('ws_reconnect_button'),
            onPressed: onReconnect,
            tooltip: 'Reconnect WebSocket',
            icon: const Icon(Icons.sync_rounded, size: 19),
          ),
      ],
    );
  }
}

class _TableErrorBanner extends StatelessWidget {
  const _TableErrorBanner({required this.message, required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      key: const Key('table_error_banner'),
      color: theme.colorScheme.errorContainer,
      elevation: 6,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: theme.colorScheme.error.withValues(alpha: 0.7),
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              size: 18,
              color: theme.colorScheme.onErrorContainer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onErrorContainer,
                ),
              ),
            ),
            IconButton(
              key: const Key('dismiss_error_button'),
              onPressed: onDismiss,
              visualDensity: VisualDensity.compact,
              tooltip: 'Dismiss error',
              icon: Icon(
                Icons.close_rounded,
                size: 18,
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BotEventsStrip extends StatelessWidget {
  const _BotEventsStrip({required this.events});

  final List<BotEventModel> events;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest.withValues(alpha: 0.45),
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            Icon(Icons.smart_toy_outlined, size: 14, color: palette.brassGold),
            const SizedBox(width: 6),
            for (final evt in events)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Tooltip(
                  message: evt.commentary ?? '',
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                    child: Text(
                      _formatEvent(evt),
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _formatEvent(BotEventModel evt) {
    final who = evt.playerName.isNotEmpty ? evt.playerName : evt.seatName;
    if (evt.isPass) {
      return '$who: Pass';
    }
    if (evt.isCardPlayed && evt.card != null) {
      return '$who: ${evt.card!.effectiveShort}';
    }
    if (evt.contract != null) {
      return '$who: ${ContractMapper.toDisplayName(evt.contract!)}';
    }
    return '$who: ${evt.action}';
  }
}

class _CenterArena extends StatelessWidget {
  const _CenterArena({
    required this.controller,
    required this.state,
    required this.order,
    required this.isCompact,
    required this.nameOfSeat,
  });

  final MatchController controller;
  final MatchStateModel state;
  final List<int> order;
  final bool isCompact;
  final String Function(int seat) nameOfSeat;

  @override
  Widget build(BuildContext context) {
    final Widget phaseChild;
    if (controller.canHumanSelectContract) {
      phaseChild = _ContractPickerPanel(
        key: const ValueKey<String>('phase_picker'),
        controller: controller,
        state: state,
        isCompact: isCompact,
      );
    } else if (state.isWaitingContract) {
      phaseChild = _StatusCard(
        key: const ValueKey<String>('phase_waiting'),
        icon: Icons.hourglass_bottom_rounded,
        title: 'Selecting Contract',
        subtitle:
            '${nameOfSeat(state.announcer)} is choosing from ${state.unplayedContracts.length} remaining contracts.',
      );
    } else if (controller.isReussite) {
      phaseChild = _ReussiteArena(
        key: const ValueKey<String>('phase_reussite'),
        controller: controller,
        state: state,
        isCompact: isCompact,
        nameOfSeat: nameOfSeat,
      );
    } else {
      phaseChild = _TrickArena(
        key: const ValueKey<String>('phase_trick'),
        controller: controller,
        state: state,
        order: order,
        isCompact: isCompact,
        nameOfSeat: nameOfSeat,
      );
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: phaseChild,
    );
  }
}

class _ContractPickerPanel extends StatelessWidget {
  const _ContractPickerPanel({
    super.key,
    required this.controller,
    required this.state,
    required this.isCompact,
  });

  final MatchController controller;
  final MatchStateModel state;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);
    final contracts = state.unplayedContractTypes;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Card(
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: palette.brassGold, width: 1.5),
        ),
        child: Padding(
          padding: EdgeInsets.all(isCompact ? 12 : 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.workspace_premium_rounded,
                    color: palette.brassBright,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Your Announce · Choose a Contract',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Inspect your hand below before selecting an unplayed contract.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final useTwoCols = !isCompact && constraints.maxWidth >= 360;
                  final itemWidth = useTwoCols
                      ? (constraints.maxWidth - 8) / 2
                      : constraints.maxWidth;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final contract in contracts)
                        SizedBox(
                          width: itemWidth,
                          child: _ContractChoiceButton(
                            contract: contract,
                            rule: _findRule(contract),
                            enabled: !controller.isBusy,
                            onTap: () =>
                                controller.selectContract(contract.slug),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  ContractRuleModel? _findRule(TafaronContract contract) {
    final rules = controller.rules?.contracts;
    if (rules == null) return null;
    for (final rule in rules) {
      if (rule.slug == contract.slug || rule.id == contract.id) {
        return rule;
      }
    }
    return null;
  }
}

class _ContractChoiceButton extends StatelessWidget {
  const _ContractChoiceButton({
    required this.contract,
    required this.rule,
    required this.enabled,
    required this.onTap,
  });

  final TafaronContract contract;
  final ContractRuleModel? rule;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);
    final points = contract.totalPoints;
    final ptsLabel = points > 0 ? '+$points' : '$points';
    final ptsColor = points >= 0
        ? palette.positiveScore
        : palette.negativeScore;

    return InkWell(
      key: Key('contract_option_${contract.slug}'),
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: palette.brassGold.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    contract.displayName,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: ptsColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    ptsLabel,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: ptsColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              rule?.description ?? _fallbackDescription(contract),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _fallbackDescription(TafaronContract c) {
    return switch (c) {
      TafaronContract.roiDeCoeur => 'Avoid the King of Hearts (-40). Cannot lead Hearts unless only Hearts.',
      TafaronContract.lesPlis => 'Avoid winning tricks (-5 pts per trick).',
      TafaronContract.lesDames => 'Avoid taking Queens (-10 pts per Queen).',
      TafaronContract.lesCoeurs =>
        'Avoid taking Hearts (-5 pts per Heart). Restricted Heart leads.',
      TafaronContract.reussite =>
        'Domino ladders 7–A. 1st +200, 2nd +120. Ace gives replay.',
      TafaronContract.salade =>
        'All negative contracts combined (-160 total penalty).',
    };
  }
}

class _ReussiteArena extends StatelessWidget {
  const _ReussiteArena({
    super.key,
    required this.controller,
    required this.state,
    required this.isCompact,
    required this.nameOfSeat,
  });

  final MatchController controller;
  final MatchStateModel state;
  final bool isCompact;
  final String Function(int seat) nameOfSeat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final board = state.reussiteBoard;
    final lanes = board == null
        ? const <ReussiteSuitLaneData>[]
        : [
            for (final seq in board.suits)
              ReussiteSuitLaneData(
                suit: seq.suit,
                isOpen: seq.isOpen,
                lowRank: seq.lowRank,
                highRank: seq.highRank,
              ),
          ];
    final finishers = board == null
        ? const <String>[]
        : [for (final pos in board.finishers) nameOfSeat(pos)];

    final playableShorts = state.isHumanTurn && !state.mustPass
        ? <String>{for (final card in state.legalPlays) card.effectiveShort}
        : const <String>{};

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ReussiteBoardView(
            isOpened: board?.isOpened ?? false,
            baseRank: board?.baseRank ?? 0,
            suits: lanes,
            finisherLabels: finishers,
            playableShortCards: playableShorts,
            isCompact: isCompact,
            onSlotTap:
                (state.isHumanTurn && !state.mustPass && !controller.isBusy)
                ? (suit, rank) {
                    for (final card in state.legalPlays) {
                      if (TafaronSuit.canonical(card.suit) ==
                              TafaronSuit.canonical(suit) &&
                          card.rank == rank) {
                        controller.playCard(card);
                        break;
                      }
                    }
                  }
                : null,
          ),
          const SizedBox(height: 10),
          if (state.isHumanTurn && state.mustPass)
            FilledButton.icon(
              key: const Key('reussite_pass_button'),
              onPressed: controller.isBusy ? null : controller.passReussite,
              icon: const Icon(Icons.skip_next_rounded),
              label: const Text('Pass Turn'),
            )
          else
            Text(
              state.isHumanTurn
                  ? 'Your turn — play a matching domino card'
                  : 'Waiting for ${nameOfSeat(state.currentTurn)}...',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

class _TrickArena extends StatelessWidget {
  const _TrickArena({
    super.key,
    required this.controller,
    required this.state,
    required this.order,
    required this.isCompact,
    required this.nameOfSeat,
  });

  final MatchController controller;
  final MatchStateModel state;
  final List<int> order;
  final bool isCompact;
  final String Function(int seat) nameOfSeat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);

    final showingLastTrick =
        state.currentTrick.isEmpty && controller.lastCompletedTrick.isNotEmpty;
    final trickCards = showingLastTrick
        ? controller.lastCompletedTrick
        : state.currentTrick;

    TrickCardModel? cardForSeat(int seat) {
      for (final entry in trickCards) {
        if (entry.position == seat) return entry;
      }
      return null;
    }

    final bottomSlot = _TrickCardSlot(
      seatName: nameOfSeat(order[0]),
      trickCard: cardForSeat(order[0]),
      isCompact: isCompact,
      isMuted: showingLastTrick,
      enterOffset: const Offset(0, 0.32),
    );
    final rightSlot = _TrickCardSlot(
      seatName: nameOfSeat(order[1]),
      trickCard: cardForSeat(order[1]),
      isCompact: isCompact,
      isMuted: showingLastTrick,
      enterOffset: const Offset(0.32, 0),
    );
    final topSlot = _TrickCardSlot(
      seatName: nameOfSeat(order[2]),
      trickCard: cardForSeat(order[2]),
      isCompact: isCompact,
      isMuted: showingLastTrick,
      enterOffset: const Offset(0, -0.32),
    );
    final leftSlot = _TrickCardSlot(
      seatName: nameOfSeat(order[3]),
      trickCard: cardForSeat(order[3]),
      isCompact: isCompact,
      isMuted: showingLastTrick,
      enterOffset: const Offset(-0.32, 0),
    );

    final lastWinner = controller.lastCompletedTrickWinner;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: showingLastTrick
              ? Container(
                  key: ValueKey<String>('last_trick_${lastWinner ?? -1}'),
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: palette.brassGold.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: palette.brassGold.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    lastWinner != null
                        ? 'Last Trick · Won by ${nameOfSeat(lastWinner)}'
                        : 'Last Completed Trick',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: palette.brassBright,
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        topSlot,
        SizedBox(height: isCompact ? 6 : 10),
        Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            leftSlot,
            SizedBox(width: isCompact ? 28 : 56),
            rightSlot,
          ],
        ),
        SizedBox(height: isCompact ? 6 : 10),
        bottomSlot,
        const SizedBox(height: 10),
        if (state.isPlayingDeal)
          Text(
            state.isHumanTurn
                ? 'Your turn — tap a highlighted card'
                : 'Turn: ${nameOfSeat(state.currentTurn)}',
            style: theme.textTheme.labelLarge?.copyWith(
              color: state.isHumanTurn
                  ? palette.brassBright
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

class _TrickCardSlot extends StatelessWidget {
  const _TrickCardSlot({
    required this.seatName,
    required this.trickCard,
    required this.isCompact,
    required this.isMuted,
    this.enterOffset = Offset.zero,
  });

  final String seatName;
  final TrickCardModel? trickCard;
  final bool isCompact;
  final bool isMuted;
  final Offset enterOffset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final w = isCompact ? 50.0 : 62.0;
    final h = isCompact ? 72.0 : 90.0;

    final Widget slotChild = trickCard != null
        ? AnimatedOpacity(
            key: ValueKey<String>(
              'trick_card_${trickCard!.position}_${trickCard!.card.effectiveShort}',
            ),
            duration: const Duration(milliseconds: 200),
            opacity: isMuted ? 0.78 : 1.0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PlayingCardWidget(
                  suit: trickCard!.card.suit,
                  rank: trickCard!.card.rank,
                  rankName: trickCard!.card.effectiveRankName,
                  shortLabel: trickCard!.card.effectiveShort,
                  isCompact: isCompact,
                  width: w,
                  height: h,
                ),
              ],
            ),
          )
        : Container(
            key: ValueKey<String>('trick_empty_$seatName'),
            width: w,
            height: h,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(isCompact ? 8 : 11),
              border: Border.all(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
            child: Text(
              seatName.isNotEmpty ? seatName[0].toUpperCase() : '·',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.45,
                ),
              ),
            ),
          );

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      reverseDuration: const Duration(milliseconds: 170),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.88, end: 1.0).animate(animation),
            child: SlideTransition(
              position: Tween<Offset>(
                begin: enterOffset,
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
        );
      },
      child: slotChild,
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 32, color: palette.brassGold),
            const SizedBox(height: 10),
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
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

class _HumanHandTray extends StatelessWidget {
  const _HumanHandTray({
    required this.controller,
    required this.state,
    required this.humanPos,
    required this.humanName,
  });

  final MatchController controller;
  final MatchStateModel state;
  final int humanPos;
  final String humanName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sortedHand = List<CardModel>.from(state.humanHand)
      ..sort((a, b) {
        final suitOrderA = TafaronSuit.orderedSuits.indexOf(
          TafaronSuit.canonical(a.suit),
        );
        final suitOrderB = TafaronSuit.orderedSuits.indexOf(
          TafaronSuit.canonical(b.suit),
        );
        if (suitOrderA != suitOrderB) {
          return suitOrderA.compareTo(suitOrderB);
        }
        return a.rank.compareTo(b.rank);
      });

    final isActivePlayTurn =
        state.isPlayingDeal && state.isHumanTurn && !state.mustPass;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest.withValues(alpha: 0.65),
        border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompactCards = constraints.maxWidth < 600;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SeatBadgeWidget(
                    key: Key('seat_badge_$humanPos'),
                    playerName: humanName,
                    seatLabel: TafaronSeat.nameOf(humanPos),
                    cardCount: state.humanHand.length,
                    isAnnouncer: state.announcer == humanPos,
                    isCurrentTurn:
                        (state.isPlayingDeal || state.isWaitingContract) &&
                        state.currentTurn == humanPos,
                    isHuman: true,
                    score: state.scoreForSeat(humanPos),
                    isCompact: true,
                    lastDelta: controller
                        .currentDealScoreDelta?[TafaronSeat.nameOf(humanPos)],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (sortedHand.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    'No cards in hand',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(top: 14, bottom: 2),
                  child: AnimatedSize(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < sortedHand.length; i++) ...[
                          _buildHandCard(
                            card: sortedHand[i],
                            isActivePlayTurn: isActivePlayTurn,
                            isCompactCards: isCompactCards,
                          ),
                          if (i < sortedHand.length - 1)
                            SizedBox(width: isCompactCards ? 5 : 8),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHandCard({
    required CardModel card,
    required bool isActivePlayTurn,
    required bool isCompactCards,
  }) {
    final isLegal = isActivePlayTurn && state.isCardLegal(card);
    final isDimmed = isActivePlayTurn && !isLegal;

    return PlayingCardWidget(
      key: Key('hand_card_${card.effectiveShort}'),
      suit: card.suit,
      rank: card.rank,
      rankName: card.effectiveRankName,
      shortLabel: card.effectiveShort,
      isPlayable: isLegal,
      isDimmed: isDimmed,
      isCompact: isCompactCards,
      onTap: (isLegal && !controller.isBusy)
          ? () => controller.playCard(card)
          : null,
    );
  }
}

class _DealFinishedOverlay extends StatelessWidget {
  const _DealFinishedOverlay({
    super.key,
    required this.controller,
    required this.state,
    required this.humanPos,
    required this.nameOfSeat,
  });

  final MatchController controller;
  final MatchStateModel state;
  final int humanPos;
  final String Function(int seat) nameOfSeat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);
    final deltas = controller.currentDealScoreDelta ?? const <String, int>{};
    final isLastDeal = state.currentDeal >= state.totalDeals;

    return ColoredBox(
      color: Colors.black.withValues(alpha: 0.65),
      child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Card(
                key: const Key('deal_finished_overlay'),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: palette.brassGold, width: 1.6),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Deal ${state.currentDeal} of ${state.totalDeals} Complete',
                        style: theme.textTheme.titleLarge,
                        textAlign: TextAlign.center,
                      ),
                      if (state.activeContract != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          state.activeContract!.name,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: palette.brassBright,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                      const SizedBox(height: 16),
                      const Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: Text(
                              'Player',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              'Deal',
                              textAlign: TextAlign.right,
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              'Total',
                              textAlign: TextAlign.right,
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 16),
                      for (var pos = 0; pos < 4; pos++)
                        _DealScoreRow(
                          label: pos == humanPos
                              ? '${nameOfSeat(pos)} (You)'
                              : nameOfSeat(pos),
                          dealDelta: deltas[TafaronSeat.nameOf(pos)] ?? 0,
                          cumulative: state.scoreForSeat(pos),
                          highlight: pos == humanPos,
                        ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        key: const Key('next_deal_button'),
                        onPressed: controller.isBusy
                            ? null
                            : controller.nextDeal,
                        icon: Icon(
                          isLastDeal
                              ? Icons.emoji_events_rounded
                              : Icons.arrow_forward_rounded,
                        ),
                        label: Text(isLastDeal ? 'Finish Match' : 'Next Deal'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
  }
}

class _DealScoreRow extends StatelessWidget {
  const _DealScoreRow({
    required this.label,
    required this.dealDelta,
    required this.cumulative,
    required this.highlight,
  });

  final String label;
  final int dealDelta;
  final int cumulative;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final palette = TafaronColors.of(context);
    final deltaStr = dealDelta > 0 ? '+$dealDelta' : '$dealDelta';
    final totalStr = cumulative > 0 ? '+$cumulative' : '$cumulative';
    final deltaColor = dealDelta > 0
        ? palette.positiveScore
        : dealDelta < 0
        ? palette.negativeScore
        : palette.neutralScore;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              label,
              style: TextStyle(
                fontWeight: highlight ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              deltaStr,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: deltaColor,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              totalStr,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MatchFinishedOverlay extends StatelessWidget {
  const _MatchFinishedOverlay({
    super.key,
    required this.controller,
    required this.state,
    required this.humanPos,
    required this.onPlayAgain,
    required this.onOpenStats,
  });

  final MatchController controller;
  final MatchStateModel state;
  final int humanPos;
  final Future<void> Function()? onPlayAgain;
  final VoidCallback onOpenStats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);
    final winner = state.winner;

    return ColoredBox(
      color: Colors.black.withValues(alpha: 0.72),
      child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Card(
                key: const Key('match_finished_overlay'),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: palette.brassGold, width: 1.8),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(
                        Icons.emoji_events_rounded,
                        size: 42,
                        color: palette.brassBright,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        winner != null
                            ? '${winner.playerName} Wins!'
                            : 'Match Complete',
                        style: theme.textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${state.mode} · Final Standings',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      for (final entry in state.rankings)
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: entry.isWinner
                                ? palette.brassGold.withValues(alpha: 0.14)
                                : theme.colorScheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: entry.isWinner
                                  ? palette.brassGold
                                  : theme.colorScheme.outlineVariant,
                            ),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 14,
                                backgroundColor: entry.isWinner
                                    ? palette.brassGold
                                    : theme.colorScheme.surfaceContainerHighest,
                                child: Text(
                                  '#${entry.rank}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: entry.isWinner
                                        ? TafaronPalette.suitObsidian
                                        : theme.colorScheme.onSurface,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${entry.playerName} · ${entry.seatName}'
                                  '${entry.position == humanPos ? ' (You)' : ''}',
                                  style: TextStyle(
                                    fontWeight:
                                        entry.position == humanPos ||
                                            entry.isWinner
                                        ? FontWeight.w800
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                              Text(
                                entry.score > 0
                                    ? '+${entry.score}'
                                    : '${entry.score}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                  color: entry.score >= 0
                                      ? palette.positiveScore
                                      : palette.negativeScore,
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 12),
                      if (onPlayAgain != null) ...[
                        FilledButton.icon(
                          key: const Key('play_again_button'),
                          onPressed: controller.isBusy ? null : onPlayAgain,
                          icon: const Icon(Icons.replay_rounded),
                          label: const Text('Play Again'),
                        ),
                        const SizedBox(height: 8),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              key: const Key('match_finished_stats_button'),
                              onPressed: onOpenStats,
                              icon: const Icon(Icons.bar_chart_rounded),
                              label: const Text('Stats & History'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              key: const Key('back_to_lobby_button'),
                              onPressed: controller.leaveMatch,
                              icon: const Icon(Icons.home_outlined),
                              label: const Text('Back to Lobby'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
  }
}
