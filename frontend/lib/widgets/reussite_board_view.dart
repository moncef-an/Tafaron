import 'package:material_ui/material_ui.dart';

import '../theme/tafaron_theme.dart';

/// Primitive suit sequence state for one row of [ReussiteBoardView].
@immutable
class ReussiteSuitLaneData {
  const ReussiteSuitLaneData({
    required this.suit,
    required this.isOpen,
    required this.lowRank,
    required this.highRank,
  });

  final String suit;
  final bool isOpen;
  final int lowRank;
  final int highRank;
}

/// Displays the 4-suit 7..A domino ladder for the Réussite contract.
class ReussiteBoardView extends StatelessWidget {
  const ReussiteBoardView({
    super.key,
    required this.isOpened,
    required this.baseRank,
    required this.suits,
    this.finisherLabels = const [],
    this.playableShortCards = const {},
    this.isCompact = false,
    this.onSlotTap,
  });

  final bool isOpened;
  final int baseRank;
  final List<ReussiteSuitLaneData> suits;
  final List<String> finisherLabels;
  final Set<String> playableShortCards;
  final bool isCompact;
  final void Function(String suit, int rank)? onSlotTap;

  @override
  Widget build(BuildContext context) {
    final palette = TafaronColors.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final lanes = _orderedLanes();

    final baseSummary = isOpened && baseRank >= 1 && baseRank <= 8
        ? 'Base: ${TafaronCardVisuals.frenchRankName(baseRank)} (${TafaronCardVisuals.shortRank(baseRank)})'
        : 'Open with 8–R';

    return Container(
      padding: EdgeInsets.all(isCompact ? 10 : 14),
      decoration: BoxDecoration(
        color: isDark
            ? palette.feltDeep.withValues(alpha: 0.92)
            : theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: palette.brassGold.withValues(alpha: isDark ? 0.35 : 0.45),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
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
                    Icons.view_week_rounded,
                    size: isCompact ? 16 : 18,
                    color: palette.brassGold,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Réussite Board',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: palette.brassGold.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: palette.brassGold.withValues(alpha: 0.55),
                  ),
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: Text(
                    baseSummary,
                    key: ValueKey<String>(baseSummary),
                    style: TextStyle(
                      fontSize: isCompact ? 11 : 12,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? palette.brassBright
                          : theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topLeft,
            child: finisherLabels.isEmpty
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (int i = 0; i < finisherLabels.length; i++)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: palette.positiveScore.withValues(
                                alpha: 0.15,
                              ),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: palette.positiveScore.withValues(
                                  alpha: 0.45,
                                ),
                              ),
                            ),
                            child: Text(
                              '${i + 1}. ${finisherLabels[i]}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: palette.positiveScore,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
          SizedBox(height: isCompact ? 8 : 10),
          _RankHeaderRow(
            baseRank: isOpened ? baseRank : 0,
            isCompact: isCompact,
          ),
          const SizedBox(height: 6),
          for (int i = 0; i < lanes.length; i++) ...[
            _SuitLadderRow(
              lane: lanes[i],
              boardOpened: isOpened,
              baseRank: baseRank,
              playableShortCards: playableShortCards,
              isCompact: isCompact,
              onSlotTap: onSlotTap,
            ),
            if (i < lanes.length - 1) SizedBox(height: isCompact ? 5 : 7),
          ],
        ],
      ),
    );
  }

  List<ReussiteSuitLaneData> _orderedLanes() {
    if (suits.isEmpty) {
      return [
        for (final suit in TafaronCardVisuals.orderedSuits)
          ReussiteSuitLaneData(
            suit: suit,
            isOpen: false,
            lowRank: 0,
            highRank: 0,
          ),
      ];
    }

    final bySuit = <String, ReussiteSuitLaneData>{};
    for (final lane in suits) {
      bySuit[TafaronCardVisuals.normalizeSuit(lane.suit)] = lane;
    }

    final ordered = <ReussiteSuitLaneData>[];
    for (final suit in TafaronCardVisuals.orderedSuits) {
      ordered.add(
        bySuit.remove(suit) ??
            ReussiteSuitLaneData(
              suit: suit,
              isOpen: false,
              lowRank: 0,
              highRank: 0,
            ),
      );
    }
    ordered.addAll(bySuit.values);
    return ordered;
  }
}

class _RankHeaderRow extends StatelessWidget {
  const _RankHeaderRow({required this.baseRank, required this.isCompact});

  final int baseRank;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final palette = TafaronColors.of(context);
    final theme = Theme.of(context);
    final labelColWidth = isCompact ? 34.0 : 44.0;

    return Row(
      children: [
        SizedBox(width: labelColWidth),
        const SizedBox(width: 6),
        for (int rank = 1; rank <= 8; rank++)
          Expanded(
            child: Center(
              child: Text(
                TafaronCardVisuals.shortRank(rank),
                style: TextStyle(
                  fontSize: isCompact ? 10 : 11,
                  fontWeight: rank == baseRank
                      ? FontWeight.w800
                      : FontWeight.w600,
                  color: rank == baseRank
                      ? palette.brassBright
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SuitLadderRow extends StatelessWidget {
  const _SuitLadderRow({
    required this.lane,
    required this.boardOpened,
    required this.baseRank,
    required this.playableShortCards,
    required this.isCompact,
    this.onSlotTap,
  });

  final ReussiteSuitLaneData lane;
  final bool boardOpened;
  final int baseRank;
  final Set<String> playableShortCards;
  final bool isCompact;
  final void Function(String suit, int rank)? onSlotTap;

  @override
  Widget build(BuildContext context) {
    final palette = TafaronColors.of(context);
    final canonicalSuit = TafaronCardVisuals.normalizeSuit(lane.suit);
    final symbol = TafaronCardVisuals.suitSymbol(canonicalSuit);
    final suitColor = TafaronCardVisuals.isRedSuit(canonicalSuit)
        ? palette.suitCrimson
        : palette.suitObsidian;

    final labelColWidth = isCompact ? 34.0 : 44.0;

    return Row(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          width: labelColWidth,
          height: isCompact ? 32 : 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: palette.cardIvory,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: lane.isOpen
                  ? palette.brassGold.withValues(alpha: 0.75)
                  : palette.cardBorder,
            ),
          ),
          child: Text(
            symbol,
            style: TextStyle(
              fontSize: isCompact ? 16 : 19,
              height: 1.0,
              color: suitColor,
            ),
          ),
        ),
        const SizedBox(width: 6),
        for (int rank = 1; rank <= 8; rank++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: isCompact ? 1.5 : 2.5),
              child: _buildSlot(
                context: context,
                canonicalSuit: canonicalSuit,
                symbol: symbol,
                suitColor: suitColor,
                rank: rank,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSlot({
    required BuildContext context,
    required String canonicalSuit,
    required String symbol,
    required Color suitColor,
    required int rank,
  }) {
    final palette = TafaronColors.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final slotHeight = isCompact ? 32.0 : 38.0;
    final shortRank = TafaronCardVisuals.shortRank(rank);
    final shortKey = '$shortRank$symbol';

    final bool isPlaced =
        lane.isOpen && rank >= lane.lowRank && rank <= lane.highRank;
    final bool isNextExtension =
        lane.isOpen && (rank == lane.lowRank - 1 || rank == lane.highRank + 1);
    final bool isSuitOpener = !lane.isOpen && boardOpened && rank == baseRank;
    final bool isValidTarget = isNextExtension || isSuitOpener;
    final bool isPlayableFromHand =
        playableShortCards.contains(shortKey) && !isPlaced;
    final bool isBaseColumn = boardOpened && rank == baseRank;

    final Widget slotChild;
    if (isPlaced) {
      slotChild = AnimatedContainer(
        key: ValueKey<String>('placed_${canonicalSuit}_$rank'),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        height: slotHeight,
        decoration: BoxDecoration(
          color: palette.cardIvory,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isBaseColumn ? palette.brassGold : palette.cardBorder,
            width: isBaseColumn ? 1.6 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.16),
              blurRadius: 3,
              offset: const Offset(0, 1.5),
            ),
          ],
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  shortRank,
                  style: TextStyle(
                    fontSize: isCompact ? 10.5 : 12,
                    fontWeight: FontWeight.w800,
                    height: 1.0,
                    color: suitColor,
                  ),
                ),
                Text(
                  symbol,
                  style: TextStyle(
                    fontSize: isCompact ? 8.5 : 9.5,
                    height: 1.0,
                    color: suitColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } else {
      final slotBox = AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        height: slotHeight,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isPlayableFromHand
              ? palette.brassGold.withValues(alpha: 0.24)
              : isValidTarget
              ? palette.brassGold.withValues(alpha: 0.1)
              : isDark
              ? Colors.black.withValues(alpha: 0.22)
              : theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.65,
                ),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isPlayableFromHand
                ? palette.brassBright
                : isValidTarget
                ? palette.brassGold.withValues(alpha: 0.62)
                : isBaseColumn
                ? palette.brassGold.withValues(alpha: 0.28)
                : theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
            width: isPlayableFromHand ? 1.6 : 1.0,
          ),
        ),
        child: Text(
          shortRank,
          style: TextStyle(
            fontSize: isCompact ? 10 : 11,
            fontWeight: isValidTarget || isPlayableFromHand
                ? FontWeight.w700
                : FontWeight.w500,
            color: isPlayableFromHand
                ? (isDark ? palette.brassBright : theme.colorScheme.onSurface)
                : isValidTarget
                ? palette.brassGold
                : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.42),
          ),
        ),
      );

      slotChild = KeyedSubtree(
        key: ValueKey<String>('empty_${canonicalSuit}_$rank'),
        child: (onSlotTap != null && (isValidTarget || isPlayableFromHand))
            ? InkWell(
                onTap: () => onSlotTap!(canonicalSuit, rank),
                borderRadius: BorderRadius.circular(6),
                child: slotBox,
              )
            : slotBox,
      );
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      reverseDuration: const Duration(milliseconds: 160),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.82, end: 1.0).animate(animation),
            child: child,
          ),
        );
      },
      child: slotChild,
    );
  }
}
