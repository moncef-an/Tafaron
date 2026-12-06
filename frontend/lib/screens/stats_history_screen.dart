import 'package:material_ui/material_ui.dart';

import '../models/tafaron_models.dart';
import '../state/match_controller.dart';
import '../theme/tafaron_theme.dart';

/// Displays aggregated player stats, past matches, and deal-by-deal match breakdowns.
class StatsHistoryScreen extends StatefulWidget {
  const StatsHistoryScreen({super.key, required this.controller});

  final MatchController controller;

  @override
  State<StatsHistoryScreen> createState() => _StatsHistoryScreenState();
}

class _StatsHistoryScreenState extends State<StatsHistoryScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _refreshAll();
      }
    });
  }

  Future<void> _refreshAll() async {
    await Future.wait<void>([
      widget.controller.loadStats(),
      widget.controller.loadHistory(),
    ]);
  }

  Future<void> _openMatchDetail(MatchSummaryModel match) async {
    final detail = await widget.controller.loadMatchDetail(match.id);
    if (!mounted || detail == null) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _MatchDetailSheet(detail: detail),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Stats & Match History'),
          actions: [
            IconButton(
              key: const Key('refresh_stats_history_button'),
              onPressed: _refreshAll,
              tooltip: 'Refresh',
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Player Stats'),
              Tab(text: 'Match History'),
            ],
          ),
        ),
        body: AnimatedBuilder(
          animation: widget.controller,
          builder: (context, _) {
            final stats = widget.controller.playerStats;
            final history = widget.controller.matchHistory;
            final isBusy = widget.controller.isBusy;
            final statsError =
                widget.controller.statsError ?? widget.controller.errorMessage;
            final historyError =
                widget.controller.matchDetailError ??
                widget.controller.historyError ??
                widget.controller.errorMessage;

            return TabBarView(
              children: [
                _StatsTab(
                  stats: stats,
                  isBusy: isBusy,
                  error: statsError,
                  onDismissError: () {
                    widget.controller.clearStatsError();
                    if (widget.controller.errorMessage != null) {
                      widget.controller.clearError();
                    }
                  },
                ),
                _HistoryTab(
                  history: history,
                  isBusy: isBusy,
                  error: historyError,
                  onDismissError: () {
                    widget.controller.clearHistoryError();
                    if (widget.controller.matchDetailError != null) {
                      widget.controller.clearFeatureErrors();
                    }
                    if (widget.controller.errorMessage != null) {
                      widget.controller.clearError();
                    }
                  },
                  onSelectMatch: _openMatchDetail,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TabErrorBanner extends StatelessWidget {
  const _TabErrorBanner({required this.error, required this.onDismiss});

  final String error;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              error,
              style: TextStyle(color: theme.colorScheme.onErrorContainer),
            ),
          ),
          IconButton(
            onPressed: onDismiss,
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        ],
      ),
    );
  }
}

class _StatsTab extends StatelessWidget {
  const _StatsTab({
    required this.stats,
    required this.isBusy,
    required this.error,
    required this.onDismissError,
  });

  final List<PlayerStatsModel> stats;
  final bool isBusy;
  final String? error;
  final VoidCallback onDismissError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);

    final Widget content;
    if (isBusy && stats.isEmpty) {
      content = const Center(child: CircularProgressIndicator());
    } else if (stats.isEmpty) {
      content = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'No player statistics recorded yet.\nFinish a match to view category metrics.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    } else {
      content = ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: stats.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final item = stats[index];
          final winPct = item.winRate.clamp(0.0, 100.0).toStringAsFixed(0);
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.categoryLabel.isNotEmpty
                              ? item.categoryLabel
                              : item.category,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      Chip(label: Text('$winPct% Win Rate')),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      _MetricChip(
                        label: 'Matches',
                        value: '${item.matchesWon}/${item.matchesPlayed} won',
                      ),
                      _MetricChip(label: 'Deals', value: '${item.dealsPlayed}'),
                      _MetricChip(
                        label: 'Best Score',
                        value: item.bestScore > 0
                            ? '+${item.bestScore}'
                            : '${item.bestScore}',
                        valueColor: item.bestScore >= 0
                            ? palette.positiveScore
                            : palette.negativeScore,
                      ),
                      _MetricChip(
                        label: 'Total Points',
                        value: '${item.totalPoints}',
                      ),
                      _MetricChip(
                        label: 'Avg / Deal',
                        value: item.avgPointsPerDeal.toStringAsFixed(1),
                      ),
                      _MetricChip(
                        label: 'Avg / Match',
                        value: item.avgPointsPerMatch.toStringAsFixed(1),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    return Column(
      children: [
        if (error != null)
          _TabErrorBanner(error: error!, onDismiss: onDismissError),
        Expanded(child: content),
      ],
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: valueColor ?? theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryTab extends StatelessWidget {
  const _HistoryTab({
    required this.history,
    required this.isBusy,
    required this.error,
    required this.onDismissError,
    required this.onSelectMatch,
  });

  final List<MatchSummaryModel> history;
  final bool isBusy;
  final String? error;
  final VoidCallback onDismissError;
  final ValueChanged<MatchSummaryModel> onSelectMatch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);

    final Widget content;
    if (isBusy && history.isEmpty) {
      content = const Center(child: CircularProgressIndicator());
    } else if (history.isEmpty) {
      content = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'No completed matches in history yet.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    } else {
      content = ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: history.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final match = history[index];
          final winner = match.participants
              .where((p) => p.isWinner)
              .firstOrNull;
          final subtitleParts = <String>[
            '${match.totalDeals} deals',
            if (match.category.isNotEmpty) match.category,
            if (winner != null)
              'Winner: ${winner.playerName} (${winner.finalScore})',
          ];

          return Card(
            child: ListTile(
              key: Key('history_match_${match.id}'),
              leading: CircleAvatar(
                backgroundColor: palette.brassGold.withValues(alpha: 0.2),
                child: Icon(
                  Icons.emoji_events_outlined,
                  color: palette.brassGold,
                ),
              ),
              title: Text(match.mode.isNotEmpty ? match.mode : match.id),
              subtitle: Text(subtitleParts.join(' · ')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => onSelectMatch(match),
            ),
          );
        },
      );
    }

    return Column(
      children: [
        if (error != null)
          _TabErrorBanner(error: error!, onDismiss: onDismissError),
        Expanded(child: content),
      ],
    );
  }
}

class _MatchDetailSheet extends StatelessWidget {
  const _MatchDetailSheet({required this.detail});

  final MatchDetailModel detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, scrollController) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: ListView(
            controller: scrollController,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outline,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              Text(
                '${detail.mode} · ${detail.totalDeals} Deals',
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'Match ID: ${detail.id}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (detail.participants.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text('Final Standings', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                for (final p in detail.participants)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      radius: 14,
                      backgroundColor: p.isWinner
                          ? palette.brassGold
                          : theme.colorScheme.surfaceContainerHighest,
                      child: Text(
                        '${p.rank}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: p.isWinner
                              ? TafaronPalette.suitObsidian
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    title: Text('${p.playerName} (${p.seatName})'),
                    trailing: Text(
                      p.finalScore > 0 ? '+${p.finalScore}' : '${p.finalScore}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: p.finalScore >= 0
                            ? palette.positiveScore
                            : palette.negativeScore,
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 16),
              Text(
                'Deal-by-Deal Breakdown',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              if (detail.deals.isEmpty)
                const Text('No deal records available.')
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columnSpacing: 16,
                    columns: const [
                      DataColumn(label: Text('#')),
                      DataColumn(label: Text('Contract')),
                      DataColumn(label: Text('N')),
                      DataColumn(label: Text('E')),
                      DataColumn(label: Text('S')),
                      DataColumn(label: Text('W')),
                    ],
                    rows: [
                      for (final deal in detail.deals)
                        DataRow(
                          cells: [
                            DataCell(Text('${deal.dealNumber}')),
                            DataCell(Text(deal.contract)),
                            for (var pos = 0; pos < 4; pos++)
                              DataCell(
                                Text(
                                  '${deal.scoreForSeat(pos)}',
                                  style: const TextStyle(
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
