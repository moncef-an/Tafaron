import 'package:material_ui/material_ui.dart';

import '../models/tafaron_models.dart';
import '../state/match_controller.dart';
import '../theme/tafaron_theme.dart';

/// Displays the authoritative Tafaron rules, contracts, and mathematical invariants.
class RulesScreen extends StatefulWidget {
  const RulesScreen({super.key, required this.controller});

  final MatchController controller;

  @override
  State<RulesScreen> createState() => _RulesScreenState();
}

class _RulesScreenState extends State<RulesScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.controller.rules == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.controller.loadRules();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tafaron Rules'),
        actions: [
          IconButton(
            onPressed: () => widget.controller.loadRules(),
            tooltip: 'Refresh rules',
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: widget.controller,
        builder: (context, _) {
          final rules = widget.controller.rules;
          final isBusy = widget.controller.isBusy;
          final error =
              widget.controller.rulesError ?? widget.controller.errorMessage;

          if (rules == null && isBusy) {
            return const Center(child: CircularProgressIndicator());
          }

          if (rules == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.menu_book_outlined,
                      size: 44,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      error ?? 'Unable to load rules from the server.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => widget.controller.loadRules(),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _OverviewCard(rules: rules),
              const SizedBox(height: 16),
              Text(
                'Deck & Suits',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: palette.brassBright,
                ),
              ),
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Ranks (Low → High)',
                        style: theme.textTheme.labelLarge,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final rank in rules.ranks)
                            Chip(label: Text(rank)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text('Suits', style: theme.textTheme.labelLarge),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final suit in rules.suits)
                            Chip(label: Text(suit)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'The 6 Contracts',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: palette.brassBright,
                ),
              ),
              const SizedBox(height: 8),
              for (final contract in rules.contracts) ...[
                _ContractRuleCard(contract: contract),
                const SizedBox(height: 10),
              ],
              if (rules.zeroSumInvariants.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Scoring Invariants',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: palette.brassBright,
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final inv in rules.zeroSumInvariants)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.check_circle_outline_rounded,
                                  size: 16,
                                  color: palette.positiveScore,
                                ),
                                const SizedBox(width: 8),
                                Expanded(child: Text(inv)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({required this.rules});

  final RulesModel rules;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(rules.gameTitle, style: theme.textTheme.titleLarge),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(label: Text('${rules.playersCount} Players')),
                Chip(label: Text('${rules.deckSize} Cards')),
                Chip(label: Text('${rules.cardsPerPlayer} Cards / Hand')),
                Chip(label: Text('Trumps: ${rules.trumps}')),
              ],
            ),
            const SizedBox(height: 12),
            _RuleLine(label: 'Turn Direction', value: rules.turnDirection),
            _RuleLine(
              label: 'Match Progression',
              value: rules.matchProgression,
            ),
            _RuleLine(
              label: 'Announcer Rotation',
              value: rules.announcerRotation,
            ),
            _RuleLine(
              label: 'Shuffler Setup',
              value: rules.shufflerDetermination,
            ),
          ],
        ),
      ),
    );
  }
}

class _RuleLine extends StatelessWidget {
  const _RuleLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: RichText(
        text: TextSpan(
          style: theme.textTheme.bodyMedium,
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            TextSpan(
              text: value,
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContractRuleCard extends StatelessWidget {
  const _ContractRuleCard({required this.contract});

  final ContractRuleModel contract;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);
    final points = contract.totalDealPoints;
    final pointsLabel = points > 0 ? '+$points' : '$points';
    final pointsColor = points >= 0
        ? palette.positiveScore
        : palette.negativeScore;
    final leadRestrictions = contract.leadRestrictions?.trim();
    final hasLeadInfo = leadRestrictions != null && leadRestrictions.isNotEmpty;
    final isUnrestrictedLead =
        hasLeadInfo && leadRestrictions.toLowerCase().startsWith('none');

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
                    contract.name,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: pointsColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: pointsColor.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    '$pointsLabel pts',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: pointsColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(contract.description),
            if (contract.dealPointsFormula.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Scoring: ${contract.dealPointsFormula}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (hasLeadInfo) ...[
              const SizedBox(height: 4),
              Text(
                'Lead: $leadRestrictions',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: isUnrestrictedLead
                      ? theme.colorScheme.onSurfaceVariant
                      : palette.brassBright,
                ),
              ),
            ],
            if (contract.forbiddenOpeningRanks.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Forbidden Openings: ${contract.forbiddenOpeningRanks.join(', ')}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.brassBright,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
