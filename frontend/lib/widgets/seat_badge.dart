import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/tafaron_theme.dart';

/// Displays a player's seat badge around the Tafaron card table.
class SeatBadgeWidget extends StatelessWidget {
  const SeatBadgeWidget({
    super.key,
    required this.playerName,
    required this.seatLabel,
    required this.cardCount,
    this.isAnnouncer = false,
    this.isCurrentTurn = false,
    this.isHuman = false,
    this.score = 0,
    this.isCompact = false,
    this.statusText,
    this.lastDelta,
    this.capturedBadges = const <String>[],
  });

  final String playerName;
  final String seatLabel;
  final int cardCount;
  final bool isAnnouncer;
  final bool isCurrentTurn;
  final bool isHuman;
  final int score;
  final bool isCompact;
  final String? statusText;
  final int? lastDelta;
  final List<String> capturedBadges;

  @override
  Widget build(BuildContext context) {
    final palette = TafaronColors.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final Color surfaceColor = isCurrentTurn
        ? (isDark ? palette.feltSurface : theme.colorScheme.primaryContainer)
        : (isDark
              ? palette.feltDeep.withValues(alpha: 0.88)
              : theme.colorScheme.surfaceContainerLow);

    final Color borderColor = isCurrentTurn
        ? palette.brassGold
        : isHuman
        ? palette.brassGold.withValues(alpha: 0.48)
        : palette.feltBorder.withValues(alpha: isDark ? 0.9 : 0.45);

    final Color textColor = theme.colorScheme.onSurface;
    final Color mutedText = theme.colorScheme.onSurfaceVariant;

    final Color scoreColor = score > 0
        ? palette.positiveScore
        : score < 0
        ? palette.negativeScore
        : palette.neutralScore;

    final String signedScore = score > 0 ? '+$score' : '$score';
    final String seatCode = TafaronCardVisuals.seatShortCode(seatLabel);

    return Semantics(
      label:
          '$playerName ($seatLabel), $cardCount cards, score $signedScore'
          '${isAnnouncer ? ', announcer' : ''}'
          '${isCurrentTurn ? ', active turn' : ''}'
          '${capturedBadges.isNotEmpty ? ', captured ${capturedBadges.join(' ')}' : ''}',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final BoxConstraints? boxConstraints = isCompact
              ? (constraints.hasBoundedWidth
                    ? null
                    : const BoxConstraints(minWidth: 118, maxWidth: 168))
              : const BoxConstraints(minWidth: 148, maxWidth: 228);
          return AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            constraints: boxConstraints,
            padding: isCompact
                ? const EdgeInsets.all(8)
                : const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: borderColor,
                width: isCurrentTurn ? 2.0 : 1.1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.20),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _SeatCodePill(
                      code: seatCode,
                      isActive: isCurrentTurn,
                      isHuman: isHuman,
                      isCompact: isCompact,
                    ),
                    SizedBox(width: isCompact ? 4 : 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            playerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            softWrap: false,
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontSize: isCompact ? 12 : 13.5,
                              fontWeight: FontWeight.w600,
                              color: textColor,
                            ),
                          ),
                          Text(
                            isHuman ? '$seatLabel · You' : seatLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            softWrap: false,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: isCompact ? 10 : 11,
                              color: mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isAnnouncer)
                      if (isCompact)
                        Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Tooltip(
                            message: 'Announcer',
                            child: Icon(
                              Icons.workspace_premium_rounded,
                              size: 14,
                              color: palette.brassBright,
                            ),
                          ),
                        )
                      else ...[
                        const SizedBox(width: 4),
                        Tooltip(
                          message: 'Series Announcer',
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: palette.brassGold.withValues(alpha: 0.2),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: palette.brassGold.withValues(alpha: 0.7),
                              ),
                            ),
                            child: Icon(
                              Icons.workspace_premium_rounded,
                              size: 15,
                              color: palette.brassBright,
                            ),
                          ),
                        ),
                      ],
                  ],
                ),
                SizedBox(height: isCompact ? 4 : 8),
                Row(
                  children: [
                    _MiniCardStack(cardCount: cardCount, isCompact: isCompact),
                    SizedBox(width: isCompact ? 4 : 8),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (lastDelta != null && lastDelta != 0)
                                Padding(
                                  padding: const EdgeInsets.only(right: 4),
                                  child: Text(
                                    lastDelta! > 0
                                        ? '+$lastDelta'
                                        : '$lastDelta',
                                    style: TextStyle(
                                      fontSize: isCompact ? 10.5 : 11.5,
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                      color: lastDelta! > 0
                                          ? palette.positiveScore
                                          : palette.negativeScore,
                                    ),
                                  ),
                                ),
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: isCompact ? 4 : 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.black.withValues(alpha: 0.28)
                                      : theme
                                            .colorScheme
                                            .surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  signedScore,
                                  style: TextStyle(
                                    fontSize: isCompact ? 11.5 : 13,
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                    color: scoreColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (statusText != null && statusText!.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: palette.brassGold.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: palette.brassGold.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      statusText!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? palette.brassBright
                            : theme.colorScheme.onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
                if (capturedBadges.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final badge in capturedBadges)
                        _CapturedCardChip(label: badge, isCompact: isCompact),
                    ],
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CapturedCardChip extends StatelessWidget {
  const _CapturedCardChip({required this.label, required this.isCompact});

  final String label;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final palette = TafaronColors.of(context);
    final isRed = label.contains('♥') || label.contains('♦');
    final isKingOfHearts = label == 'R♥';
    final suitColor = isRed ? palette.suitCrimson : palette.suitObsidian;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: isCompact ? 4 : 6, vertical: 2),
      decoration: BoxDecoration(
        color: palette.cardIvory,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: isKingOfHearts ? palette.suitCrimson : palette.brassGold,
          width: isKingOfHearts ? 1.5 : 1.1,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: isCompact ? 10 : 11,
          fontWeight: FontWeight.w900,
          color: suitColor,
        ),
      ),
    );
  }
}

class _SeatCodePill extends StatelessWidget {
  const _SeatCodePill({
    required this.code,
    required this.isActive,
    required this.isHuman,
    required this.isCompact,
  });

  final String code;
  final bool isActive;
  final bool isHuman;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final palette = TafaronColors.of(context);
    final double size = isCompact ? 20 : 24;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isActive
            ? palette.brassGold
            : isHuman
            ? palette.feltSurface
            : palette.feltPrimary,
        border: Border.all(
          color: isActive
              ? palette.brassBright
              : palette.brassGold.withValues(alpha: isHuman ? 0.7 : 0.35),
        ),
      ),
      child: Text(
        code,
        style: TextStyle(
          fontSize: isCompact ? 10 : 11.5,
          fontWeight: FontWeight.w600,
          color: isActive ? TafaronPalette.suitObsidian : palette.cardIvory,
        ),
      ),
    );
  }
}

class _MiniCardStack extends StatelessWidget {
  const _MiniCardStack({required this.cardCount, required this.isCompact});

  final int cardCount;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final palette = TafaronColors.of(context);
    final theme = Theme.of(context);
    if (cardCount <= 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        decoration: BoxDecoration(
          color: palette.positiveScore.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: palette.positiveScore.withValues(alpha: 0.45),
          ),
        ),
        child: Text(
          'Out',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: palette.positiveScore,
          ),
        ),
      );
    }

    final visibleBacks = math.min(cardCount, isCompact ? 2 : 4);
    final miniW = isCompact ? 9.0 : 12.0;
    final miniH = isCompact ? 13.0 : 17.0;
    final step = isCompact ? 4.0 : 6.0;
    final stackWidth = miniW + (visibleBacks - 1) * step;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: stackWidth,
          height: miniH,
          child: Stack(
            children: [
              for (int i = 0; i < visibleBacks; i++)
                Positioned(
                  left: i * step,
                  child: Container(
                    width: miniW,
                    height: miniH,
                    decoration: BoxDecoration(
                      color: palette.cardBackField,
                      borderRadius: BorderRadius.circular(2.5),
                      border: Border.all(
                        color: palette.brassGold.withValues(alpha: 0.75),
                        width: 0.9,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(width: isCompact ? 4 : 5),
        Text(
          '$cardCount',
          style: TextStyle(
            fontSize: isCompact ? 11 : 12.5,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: theme.colorScheme.onSurface,
          ),
        ),
      ],
    );
  }
}
