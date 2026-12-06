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
    this.highlightedShortCard,
    this.slotKeys,
    this.isCompact = false,
    this.onSlotTap,
  });

  final bool isOpened;
  final int baseRank;
  final List<ReussiteSuitLaneData> suits;
  final List<String> finisherLabels;
  final Set<String> playableShortCards;
  final String? highlightedShortCard;
  final Map<String, GlobalKey>? slotKeys;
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
      padding: EdgeInsets.all(isCompact ? 12 : 16),
      decoration: BoxDecoration(
        color: isDark
            ? palette.feltDeep.withValues(alpha: 0.94)
            : theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: palette.brassGold.withValues(alpha: isDark ? 0.42 : 0.5),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.24),
            blurRadius: 14,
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
                    size: isCompact ? 18 : 20,
                    color: palette.brassGold,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    'Réussite Board',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: palette.brassGold.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: palette.brassGold.withValues(alpha: 0.65),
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
                      fontSize: isCompact ? 11.5 : 12.5,
                      fontWeight: FontWeight.w800,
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
                    padding: const EdgeInsets.only(top: 10),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (int i = 0; i < finisherLabels.length; i++)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: palette.positiveScore.withValues(
                                alpha: 0.16,
                              ),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: palette.positiveScore.withValues(
                                  alpha: 0.5,
                                ),
                              ),
                            ),
                            child: Text(
                              '${i + 1}. ${finisherLabels[i]}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: palette.positiveScore,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
          SizedBox(height: isCompact ? 10 : 12),
          _RankHeaderRow(
            baseRank: isOpened ? baseRank : 0,
            isCompact: isCompact,
          ),
          const SizedBox(height: 8),
          for (int i = 0; i < lanes.length; i++) ...[
            _SuitLadderRow(
              lane: lanes[i],
              boardOpened: isOpened,
              baseRank: baseRank,
              playableShortCards: playableShortCards,
              highlightedShortCard: highlightedShortCard,
              slotKeys: slotKeys,
              isCompact: isCompact,
              onSlotTap: onSlotTap,
            ),
            if (i < lanes.length - 1) const SizedBox(height: 8),
          ],
          if (playableShortCards.isNotEmpty) ...[
            SizedBox(height: isCompact ? 8 : 10),
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: palette.brassBright,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Highlighted slots match playable cards in your hand',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: isCompact ? 10.5 : 11.5,
                      color: isDark
                          ? palette.brassBright.withValues(alpha: 0.9)
                          : theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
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
    final isDark = theme.brightness == Brightness.dark;
    final labelColWidth = isCompact ? 40.0 : 50.0;

    return Row(
      children: [
        SizedBox(width: labelColWidth),
        const SizedBox(width: 8),
        for (int rank = 1; rank <= 8; rank++)
          Expanded(
            child: Center(
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 4 : 8,
                  vertical: 2,
                ),
                decoration: rank == baseRank
                    ? BoxDecoration(
                        color: palette.brassGold.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: palette.brassBright.withValues(alpha: 0.75),
                        ),
                      )
                    : null,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    TafaronCardVisuals.shortRank(rank),
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: isCompact ? 11 : 12,
                      fontWeight: rank == baseRank
                          ? FontWeight.w700
                          : FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: rank == baseRank
                          ? (isDark
                                ? palette.brassBright
                                : theme.colorScheme.onSecondaryContainer)
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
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
    this.highlightedShortCard,
    this.slotKeys,
    this.onSlotTap,
  });

  final ReussiteSuitLaneData lane;
  final bool boardOpened;
  final int baseRank;
  final Set<String> playableShortCards;
  final String? highlightedShortCard;
  final Map<String, GlobalKey>? slotKeys;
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

    final labelColWidth = isCompact ? 40.0 : 50.0;
    final rowHeight = isCompact ? 40.0 : 48.0;

    return Row(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          width: labelColWidth,
          height: rowHeight,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: lane.isOpen
                ? palette.cardIvory
                : palette.cardIvory.withValues(alpha: 0.88),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: lane.isOpen ? palette.brassGold : palette.cardBorder,
              width: lane.isOpen ? 1.6 : 1.0,
            ),
            boxShadow: lane.isOpen
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.16),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            symbol,
            style: TextStyle(
              fontSize: isCompact ? 19 : 22,
              height: 1.0,
              color: suitColor,
            ),
          ),
        ),
        const SizedBox(width: 8),
        for (int rank = 1; rank <= 8; rank++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: isCompact ? 2.0 : 3.0),
              child: _buildSlot(
                context: context,
                canonicalSuit: canonicalSuit,
                symbol: symbol,
                suitColor: suitColor,
                rank: rank,
                slotHeight: rowHeight,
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
    required double slotHeight,
  }) {
    final palette = TafaronColors.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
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
    final bool isHighlighted = isPlaced && highlightedShortCard == shortKey;

    final Widget slotChild;
    if (isPlaced) {
      slotChild = AnimatedContainer(
        key: ValueKey<String>('placed_${canonicalSuit}_$rank'),
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        height: slotHeight,
        decoration: BoxDecoration(
          color: isHighlighted
              ? Color.lerp(palette.cardIvory, palette.brassBright, 0.14)
              : palette.cardIvory,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isHighlighted
                ? palette.brassBright
                : isBaseColumn
                ? palette.brassGold
                : palette.cardBorder,
            width: isHighlighted
                ? 2.2
                : isBaseColumn
                ? 2.0
                : 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
            if (isHighlighted)
              BoxShadow(
                color: palette.brassGold.withValues(alpha: 0.42),
                blurRadius: 8,
                spreadRadius: 0.8,
              ),
          ],
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  shortRank,
                  style: TextStyle(
                    fontSize: isCompact ? 12.5 : 14.5,
                    fontWeight: FontWeight.w900,
                    height: 1.0,
                    color: suitColor,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  symbol,
                  style: TextStyle(
                    fontSize: isCompact ? 9.5 : 11,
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
        decoration: BoxDecoration(
          color: isPlayableFromHand
              ? palette.brassGold.withValues(alpha: isDark ? 0.28 : 0.24)
              : isValidTarget
              ? palette.brassGold.withValues(alpha: isDark ? 0.12 : 0.14)
              : isBaseColumn
              ? palette.brassGold.withValues(alpha: 0.06)
              : isDark
              ? Colors.black.withValues(alpha: 0.24)
              : theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.72,
                ),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isPlayableFromHand
                ? palette.brassBright
                : isValidTarget
                ? palette.brassGold.withValues(alpha: 0.7)
                : isBaseColumn
                ? palette.brassGold.withValues(alpha: 0.32)
                : theme.colorScheme.outlineVariant.withValues(alpha: 0.55),
            width: isPlayableFromHand
                ? 2.0
                : isValidTarget
                ? 1.3
                : 1.0,
          ),
          boxShadow: isPlayableFromHand
              ? [
                  BoxShadow(
                    color: palette.brassGold.withValues(alpha: 0.3),
                    blurRadius: 6,
                    spreadRadius: 0.5,
                  ),
                ]
              : null,
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                2,
                isPlayableFromHand && isCompact ? 8 : 4,
                2,
                4,
              ),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    shortRank,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: isCompact ? 11.5 : 13,
                      fontWeight: isPlayableFromHand || isValidTarget
                          ? FontWeight.w700
                          : FontWeight.w500,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: isPlayableFromHand
                          ? (isDark
                                ? palette.brassBright
                                : theme.colorScheme.onSurface)
                          : isValidTarget
                          ? (isDark
                                ? palette.brassGold
                                : theme.colorScheme.onSecondaryContainer)
                          : theme.colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.45,
                            ),
                    ),
                  ),
                ),
              ),
            ),
            if (isPlayableFromHand)
              Positioned(
                top: 4,
                right: 4,
                child: Container(
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.brassBright,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      );

      slotChild = KeyedSubtree(
        key: ValueKey<String>('empty_${canonicalSuit}_$rank'),
        child: (onSlotTap != null && (isValidTarget || isPlayableFromHand))
            ? InkWell(
                onTap: () => onSlotTap!(canonicalSuit, rank),
                borderRadius: BorderRadius.circular(8),
                child: slotBox,
              )
            : slotBox,
      );
    }

    final switcher = AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
      reverseDuration: const Duration(milliseconds: 200),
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

    final slotKey = slotKeys?['${canonicalSuit}_$rank'];
    if (slotKey != null) {
      return KeyedSubtree(key: slotKey, child: switcher);
    }
    return switcher;
  }
}
