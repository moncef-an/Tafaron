import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/tafaron_theme.dart';

/// Displays a classic French playing card using primitive card attributes.
class PlayingCardWidget extends StatelessWidget {
  const PlayingCardWidget({
    super.key,
    required this.suit,
    required this.rank,
    this.rankName,
    this.shortLabel,
    this.isPlayable = false,
    this.isSelected = false,
    this.isDimmed = false,
    this.isCompact = false,
    this.onTap,
    this.width,
    this.height,
  });

  final String suit;
  final int rank;
  final String? rankName;
  final String? shortLabel;
  final bool isPlayable;
  final bool isSelected;
  final bool isDimmed;
  final bool isCompact;
  final VoidCallback? onTap;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final palette = TafaronColors.of(context);
    final canonicalSuit = TafaronCardVisuals.normalizeSuit(suit);
    final symbol = TafaronCardVisuals.suitSymbol(canonicalSuit);
    final rankGlyph = TafaronCardVisuals.shortRank(rank);
    final fullRank = rankName?.trim().isNotEmpty == true
        ? rankName!.trim()
        : TafaronCardVisuals.frenchRankName(rank);
    final effectiveShort = shortLabel?.trim().isNotEmpty == true
        ? shortLabel!.trim()
        : '$rankGlyph$symbol';

    final suitColor = TafaronCardVisuals.isRedSuit(canonicalSuit)
        ? palette.suitCrimson
        : palette.suitObsidian;
    final effectiveDimmed = isDimmed && !isPlayable;
    final interactive = onTap != null && !effectiveDimmed;

    final cardWidth = width ?? (isCompact ? 50.0 : 68.0);
    final cardHeight = height ?? (isCompact ? 72.0 : 98.0);
    final radius = isCompact ? 8.0 : 11.0;

    final double liftY = isSelected
        ? -12.0
        : isPlayable
        ? -6.0
        : effectiveDimmed
        ? 2.0
        : 0.0;

    final Color borderColor = isSelected
        ? palette.brassBright
        : isPlayable
        ? palette.brassGold
        : effectiveDimmed
        ? palette.cardBorder.withValues(alpha: 0.5)
        : palette.cardBorder;

    final double borderWidth = isSelected
        ? 2.4
        : isPlayable
        ? 2.0
        : 1.1;

    final List<BoxShadow> shadows = effectiveDimmed
        ? const []
        : [
            BoxShadow(
              color: Colors.black.withValues(alpha: isPlayable ? 0.36 : 0.24),
              blurRadius: isSelected ? 14 : (isPlayable ? 10 : 6),
              offset: Offset(0, isPlayable ? 5 : 3),
            ),
            if (isPlayable || isSelected)
              BoxShadow(
                color: palette.brassGold.withValues(
                  alpha: isSelected ? 0.42 : 0.28,
                ),
                blurRadius: isSelected ? 14 : 9,
                spreadRadius: isSelected ? 1 : 0.5,
              ),
          ];

    final double scale = isSelected
        ? 1.04
        : isPlayable
        ? 1.015
        : 1.0;

    final cardBody = AnimatedScale(
      scale: scale,
      duration: const Duration(milliseconds: 170),
      curve: Curves.easeOutCubic,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 170),
        curve: Curves.easeOutCubic,
        width: cardWidth,
        height: cardHeight,
        transform: Matrix4.translationValues(0, liftY, 0),
        decoration: BoxDecoration(
          color: isSelected
              ? Color.lerp(palette.cardIvory, palette.brassBright, 0.1)
              : palette.cardIvory,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: borderColor, width: borderWidth),
          boxShadow: shadows,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius - 1),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: interactive ? onTap : null,
              splashColor: palette.brassGold.withValues(alpha: 0.24),
              highlightColor: palette.brassGold.withValues(alpha: 0.12),
              child: Padding(
                padding: EdgeInsets.all(isCompact ? 3.5 : 5.0),
                child: Stack(
                  children: [
                    if (rank >= 5 && !isCompact)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: Container(
                            margin: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(
                                color: suitColor.withValues(alpha: 0.14),
                                width: 0.8,
                              ),
                            ),
                          ),
                        ),
                      ),
                    Align(
                      alignment: Alignment.topLeft,
                      child: _CornerPip(
                        rankGlyph: rankGlyph,
                        suitSymbol: symbol,
                        color: suitColor,
                        isCompact: isCompact,
                      ),
                    ),
                    Center(
                      child: Text(
                        symbol,
                        style: TextStyle(
                          fontSize: isCompact ? 20 : 28,
                          height: 1.0,
                          color: suitColor,
                        ),
                      ),
                    ),
                    if (!isCompact)
                      Align(
                        alignment: Alignment.bottomRight,
                        child: Transform.rotate(
                          angle: math.pi,
                          child: _CornerPip(
                            rankGlyph: rankGlyph,
                            suitSymbol: symbol,
                            color: suitColor,
                            isCompact: true,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final semanticLabel =
        '$fullRank de $canonicalSuit ($effectiveShort)'
        '${isPlayable ? ', playable' : ''}';

    return Semantics(
      button: interactive,
      enabled: interactive || !effectiveDimmed,
      selected: isSelected,
      label: semanticLabel,
      child: Tooltip(
        message: '$fullRank de $canonicalSuit',
        waitDuration: const Duration(milliseconds: 500),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 160),
          opacity: effectiveDimmed ? 0.46 : 1.0,
          child: cardBody,
        ),
      ),
    );
  }
}

class _CornerPip extends StatelessWidget {
  const _CornerPip({
    required this.rankGlyph,
    required this.suitSymbol,
    required this.color,
    required this.isCompact,
  });

  final String rankGlyph;
  final String suitSymbol;
  final Color color;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          rankGlyph,
          style: TextStyle(
            fontSize: isCompact ? 11.5 : 14.5,
            fontWeight: FontWeight.w800,
            height: 0.95,
            letterSpacing: -0.4,
            color: color,
          ),
        ),
        Text(
          suitSymbol,
          style: TextStyle(
            fontSize: isCompact ? 9.5 : 11.5,
            height: 0.95,
            color: color,
          ),
        ),
      ],
    );
  }
}

/// Ornamental face-down playing card back matching [PlayingCardWidget] dimensions.
class CardBackWidget extends StatelessWidget {
  const CardBackWidget({
    super.key,
    this.isCompact = false,
    this.width,
    this.height,
    this.badgeLabel,
  });

  final bool isCompact;
  final double? width;
  final double? height;
  final String? badgeLabel;

  @override
  Widget build(BuildContext context) {
    final palette = TafaronColors.of(context);
    final cardWidth = width ?? (isCompact ? 50.0 : 68.0);
    final cardHeight = height ?? (isCompact ? 72.0 : 98.0);
    final radius = isCompact ? 8.0 : 11.0;

    return Container(
      width: cardWidth,
      height: cardHeight,
      padding: EdgeInsets.all(isCompact ? 2.5 : 4.0),
      decoration: BoxDecoration(
        color: palette.cardIvory,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: palette.cardBorder, width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius - 3),
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: palette.cardBackField,
                border: Border.all(
                  color: palette.brassGold.withValues(alpha: 0.72),
                  width: 1.1,
                ),
                borderRadius: BorderRadius.circular(radius - 3),
              ),
              child: CustomPaint(
                painter: _CardBackFiligreePainter(
                  accentColor: palette.brassGold,
                ),
              ),
            ),
            if (badgeLabel != null && badgeLabel!.isNotEmpty)
              Center(
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: isCompact ? 5 : 7,
                    vertical: isCompact ? 2 : 3,
                  ),
                  decoration: BoxDecoration(
                    color: palette.feltDeep.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: palette.brassGold.withValues(alpha: 0.8),
                    ),
                  ),
                  child: Text(
                    badgeLabel!,
                    style: TextStyle(
                      fontSize: isCompact ? 10 : 12,
                      fontWeight: FontWeight.w700,
                      color: palette.brassBright,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CardBackFiligreePainter extends CustomPainter {
  const _CardBackFiligreePainter({required this.accentColor});

  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final inset = math.min(size.width, size.height) * 0.1;
    final innerRect = Rect.fromLTWH(
      inset,
      inset,
      size.width - inset * 2,
      size.height - inset * 2,
    );

    final framePaint = Paint()
      ..color = accentColor.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;
    canvas.drawRRect(
      RRect.fromRectAndRadius(innerRect, const Radius.circular(4)),
      framePaint,
    );

    final latticePaint = Paint()
      ..color = accentColor.withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;

    const step = 10.0;
    canvas.save();
    canvas.clipRect(innerRect);
    for (double x = -size.height; x < size.width + size.height; x += step) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x + size.height, size.height),
        latticePaint,
      );
      canvas.drawLine(
        Offset(x + size.height, 0),
        Offset(x, size.height),
        latticePaint,
      );
    }
    canvas.restore();

    final center = Offset(size.width / 2, size.height / 2);
    final diamondR = math.min(size.width, size.height) * 0.16;
    final diamond = Path()
      ..moveTo(center.dx, center.dy - diamondR)
      ..lineTo(center.dx + diamondR, center.dy)
      ..lineTo(center.dx, center.dy + diamondR)
      ..lineTo(center.dx - diamondR, center.dy)
      ..close();

    canvas.drawPath(
      diamond,
      Paint()
        ..color = accentColor.withValues(alpha: 0.25)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      diamond,
      Paint()
        ..color = accentColor.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  @override
  bool shouldRepaint(covariant _CardBackFiligreePainter oldDelegate) {
    return oldDelegate.accentColor != accentColor;
  }
}
