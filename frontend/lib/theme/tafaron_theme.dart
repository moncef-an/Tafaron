import 'package:material_ui/material_ui.dart';

/// Core color constants for the Tafaron emerald-felt and warm-brass card table.
abstract final class TafaronPalette {
  static const Color feltPrimary = Color(0xFF0F3D2E);
  static const Color feltDeep = Color(0xFF0A2B20);
  static const Color feltMid = Color(0xFF134836);
  static const Color feltElevated = Color(0xFF175540);
  static const Color feltBorder = Color(0xFF23664E);

  static const Color brassGold = Color(0xFFD4AF37);
  static const Color brassBright = Color(0xFFF0CF6E);
  static const Color brassMuted = Color(0xFF8C7222);

  static const Color cardIvory = Color(0xFFFAF8F2);
  static const Color cardIvoryWarm = Color(0xFFF3EFE3);
  static const Color cardEdge = Color(0xFFD6CFC0);
  static const Color cardBackField = Color(0xFF102D24);

  static const Color suitCrimson = Color(0xFFC62828);
  static const Color suitObsidian = Color(0xFF1A1D24);

  static const Color parchmentLight = Color(0xFFF4F1E8);
  static const Color inkOnLight = Color(0xFF1A1D24);
  static const Color mutedOnFelt = Color(0xFFBBD3C8);
  static const Color mutedOnLight = Color(0xFF47544E);

  static const Color positiveDark = Color(0xFF4ADE80);
  static const Color negativeDark = Color(0xFFF87171);
  static const Color positiveLight = Color(0xFF15803D);
  static const Color negativeLight = Color(0xFFC62828);
}

/// Shared card visual helpers so card widgets and boards never duplicate suit/rank mappings.
abstract final class TafaronCardVisuals {
  static const List<String> orderedSuits = [
    'Trèfle',
    'Cœur',
    'Carreau',
    'Pique',
  ];

  static String normalizeSuit(String raw) {
    final normalized = raw.trim().toLowerCase();
    switch (normalized) {
      case 'trèfle':
      case 'trefle':
      case 'clubs':
      case 'club':
      case '♣':
      case '0':
        return 'Trèfle';
      case 'cœur':
      case 'coeur':
      case 'hearts':
      case 'heart':
      case '♥':
      case '1':
        return 'Cœur';
      case 'carreau':
      case 'diamonds':
      case 'diamond':
      case '♦':
      case '2':
        return 'Carreau';
      case 'pique':
      case 'spades':
      case 'spade':
      case '♠':
      case '3':
        return 'Pique';
      default:
        return raw.trim().isEmpty ? 'Trèfle' : raw.trim();
    }
  }

  static String suitSymbol(String suit) {
    switch (normalizeSuit(suit)) {
      case 'Trèfle':
        return '♣';
      case 'Cœur':
        return '♥';
      case 'Carreau':
        return '♦';
      case 'Pique':
        return '♠';
      default:
        return '?';
    }
  }

  static bool isRedSuit(String suit) {
    final canonical = normalizeSuit(suit);
    return canonical == 'Cœur' || canonical == 'Carreau';
  }

  static Color suitColor(String suit) {
    return isRedSuit(suit)
        ? TafaronPalette.suitCrimson
        : TafaronPalette.suitObsidian;
  }

  static String shortRank(int rank) {
    return switch (rank) {
      1 => '7',
      2 => '8',
      3 => '9',
      4 => '10',
      5 => 'V',
      6 => 'D',
      7 => 'R',
      8 => 'A',
      _ => '$rank',
    };
  }

  static String frenchRankName(int rank) {
    return switch (rank) {
      1 => 'Sept',
      2 => 'Huit',
      3 => 'Neuf',
      4 => 'Dix',
      5 => 'Valet',
      6 => 'Dame',
      7 => 'Roi',
      8 => 'As',
      _ => '$rank',
    };
  }

  static String shortCardLabel(String suit, int rank) {
    return '${shortRank(rank)}${suitSymbol(suit)}';
  }

  static String seatShortCode(String seatLabel) {
    final trimmed = seatLabel.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed[0].toUpperCase();
  }
}

/// Custom semantic theme tokens exposed on [ThemeData.extensions].
@immutable
class TafaronColors extends ThemeExtension<TafaronColors> {
  const TafaronColors({
    required this.feltPrimary,
    required this.feltDeep,
    required this.feltSurface,
    required this.feltBorder,
    required this.brassGold,
    required this.brassBright,
    required this.cardIvory,
    required this.cardBorder,
    required this.cardBackField,
    required this.suitCrimson,
    required this.suitObsidian,
    required this.positiveScore,
    required this.negativeScore,
    required this.neutralScore,
  });

  final Color feltPrimary;
  final Color feltDeep;
  final Color feltSurface;
  final Color feltBorder;
  final Color brassGold;
  final Color brassBright;
  final Color cardIvory;
  final Color cardBorder;
  final Color cardBackField;
  final Color suitCrimson;
  final Color suitObsidian;
  final Color positiveScore;
  final Color negativeScore;
  final Color neutralScore;

  static const TafaronColors dark = TafaronColors(
    feltPrimary: TafaronPalette.feltPrimary,
    feltDeep: TafaronPalette.feltDeep,
    feltSurface: TafaronPalette.feltElevated,
    feltBorder: TafaronPalette.feltBorder,
    brassGold: TafaronPalette.brassGold,
    brassBright: TafaronPalette.brassBright,
    cardIvory: TafaronPalette.cardIvory,
    cardBorder: TafaronPalette.cardEdge,
    cardBackField: TafaronPalette.cardBackField,
    suitCrimson: TafaronPalette.suitCrimson,
    suitObsidian: TafaronPalette.suitObsidian,
    positiveScore: TafaronPalette.positiveDark,
    negativeScore: TafaronPalette.negativeDark,
    neutralScore: TafaronPalette.cardIvory,
  );

  static const TafaronColors light = TafaronColors(
    feltPrimary: TafaronPalette.feltPrimary,
    feltDeep: TafaronPalette.feltDeep,
    feltSurface: TafaronPalette.feltMid,
    feltBorder: TafaronPalette.feltBorder,
    brassGold: TafaronPalette.brassGold,
    brassBright: TafaronPalette.brassBright,
    cardIvory: TafaronPalette.cardIvory,
    cardBorder: TafaronPalette.cardEdge,
    cardBackField: TafaronPalette.cardBackField,
    suitCrimson: TafaronPalette.suitCrimson,
    suitObsidian: TafaronPalette.suitObsidian,
    positiveScore: TafaronPalette.positiveLight,
    negativeScore: TafaronPalette.negativeLight,
    neutralScore: TafaronPalette.inkOnLight,
  );

  static TafaronColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<TafaronColors>() ??
        (theme.brightness == Brightness.light ? light : dark);
  }

  @override
  TafaronColors copyWith({
    Color? feltPrimary,
    Color? feltDeep,
    Color? feltSurface,
    Color? feltBorder,
    Color? brassGold,
    Color? brassBright,
    Color? cardIvory,
    Color? cardBorder,
    Color? cardBackField,
    Color? suitCrimson,
    Color? suitObsidian,
    Color? positiveScore,
    Color? negativeScore,
    Color? neutralScore,
  }) {
    return TafaronColors(
      feltPrimary: feltPrimary ?? this.feltPrimary,
      feltDeep: feltDeep ?? this.feltDeep,
      feltSurface: feltSurface ?? this.feltSurface,
      feltBorder: feltBorder ?? this.feltBorder,
      brassGold: brassGold ?? this.brassGold,
      brassBright: brassBright ?? this.brassBright,
      cardIvory: cardIvory ?? this.cardIvory,
      cardBorder: cardBorder ?? this.cardBorder,
      cardBackField: cardBackField ?? this.cardBackField,
      suitCrimson: suitCrimson ?? this.suitCrimson,
      suitObsidian: suitObsidian ?? this.suitObsidian,
      positiveScore: positiveScore ?? this.positiveScore,
      negativeScore: negativeScore ?? this.negativeScore,
      neutralScore: neutralScore ?? this.neutralScore,
    );
  }

  @override
  TafaronColors lerp(covariant TafaronColors? other, double t) {
    if (other is! TafaronColors) return this;
    return TafaronColors(
      feltPrimary: Color.lerp(feltPrimary, other.feltPrimary, t)!,
      feltDeep: Color.lerp(feltDeep, other.feltDeep, t)!,
      feltSurface: Color.lerp(feltSurface, other.feltSurface, t)!,
      feltBorder: Color.lerp(feltBorder, other.feltBorder, t)!,
      brassGold: Color.lerp(brassGold, other.brassGold, t)!,
      brassBright: Color.lerp(brassBright, other.brassBright, t)!,
      cardIvory: Color.lerp(cardIvory, other.cardIvory, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      cardBackField: Color.lerp(cardBackField, other.cardBackField, t)!,
      suitCrimson: Color.lerp(suitCrimson, other.suitCrimson, t)!,
      suitObsidian: Color.lerp(suitObsidian, other.suitObsidian, t)!,
      positiveScore: Color.lerp(positiveScore, other.positiveScore, t)!,
      negativeScore: Color.lerp(negativeScore, other.negativeScore, t)!,
      neutralScore: Color.lerp(neutralScore, other.neutralScore, t)!,
    );
  }
}

/// Material 3 theme builder for Tafaron (dark felt table + high-contrast light mode).
abstract final class TafaronTheme {
  static ThemeData get darkTheme => _buildTheme(
        colorScheme: const ColorScheme(
          brightness: Brightness.dark,
          primary: TafaronPalette.brassGold,
          onPrimary: Color(0xFF141815),
          primaryContainer: Color(0xFF423610),
          onPrimaryContainer: Color(0xFFFBE9A6),
          secondary: Color(0xFF3DA682),
          onSecondary: Color(0xFF061E16),
          secondaryContainer: Color(0xFF164F3B),
          onSecondaryContainer: TafaronPalette.cardIvory,
          tertiary: Color(0xFFE05A5A),
          onTertiary: TafaronPalette.cardIvory,
          tertiaryContainer: Color(0xFF5A1717),
          onTertiaryContainer: Color(0xFFFFDAD6),
          error: Color(0xFFEF6A6A),
          onError: Color(0xFF2B0707),
          errorContainer: Color(0xFF691818),
          onErrorContainer: Color(0xFFFFDAD6),
          surface: TafaronPalette.feltDeep,
          onSurface: TafaronPalette.cardIvory,
          surfaceContainerLowest: Color(0xFF071F17),
          surfaceContainerLow: Color(0xFF0D3326),
          surfaceContainer: TafaronPalette.feltPrimary,
          surfaceContainerHigh: TafaronPalette.feltMid,
          surfaceContainerHighest: TafaronPalette.feltElevated,
          onSurfaceVariant: TafaronPalette.mutedOnFelt,
          outline: TafaronPalette.feltBorder,
          outlineVariant: Color(0xFF1B503E),
          shadow: Color(0xFF000000),
          scrim: Color(0xFF000000),
          inverseSurface: TafaronPalette.cardIvory,
          onInverseSurface: TafaronPalette.suitObsidian,
          inversePrimary: TafaronPalette.feltPrimary,
        ),
        extensions: const [TafaronColors.dark],
      );

  static ThemeData get lightTheme => _buildTheme(
        colorScheme: const ColorScheme(
          brightness: Brightness.light,
          primary: TafaronPalette.feltPrimary,
          onPrimary: TafaronPalette.cardIvory,
          primaryContainer: Color(0xFFCDE7DA),
          onPrimaryContainer: TafaronPalette.feltDeep,
          secondary: Color(0xFF9E7B16),
          onSecondary: TafaronPalette.cardIvory,
          secondaryContainer: Color(0xFFF6E7B9),
          onSecondaryContainer: Color(0xFF2D2100),
          tertiary: TafaronPalette.suitCrimson,
          onTertiary: TafaronPalette.cardIvory,
          tertiaryContainer: Color(0xFFFFDAD6),
          onTertiaryContainer: Color(0xFF410002),
          error: TafaronPalette.suitCrimson,
          onError: TafaronPalette.cardIvory,
          errorContainer: Color(0xFFFFDAD6),
          onErrorContainer: Color(0xFF410002),
          surface: TafaronPalette.parchmentLight,
          onSurface: TafaronPalette.inkOnLight,
          surfaceContainerLowest: Color(0xFFFFFFFF),
          surfaceContainerLow: TafaronPalette.cardIvory,
          surfaceContainer: Color(0xFFEDE8DA),
          surfaceContainerHigh: Color(0xFFE5DFCE),
          surfaceContainerHighest: Color(0xFFDDD5C1),
          onSurfaceVariant: TafaronPalette.mutedOnLight,
          outline: Color(0xFF94A89D),
          outlineVariant: Color(0xFFD5CEBE),
          shadow: Color(0xFF000000),
          scrim: Color(0xFF000000),
          inverseSurface: TafaronPalette.feltDeep,
          onInverseSurface: TafaronPalette.cardIvory,
          inversePrimary: TafaronPalette.brassGold,
        ),
        extensions: const [TafaronColors.light],
      );

  static BoxDecoration tableFeltDecoration({bool isDark = true}) {
    if (!isDark) {
      return const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.15),
          radius: 1.15,
          colors: [
            TafaronPalette.cardIvory,
            TafaronPalette.parchmentLight,
          ],
        ),
      );
    }
    return const BoxDecoration(
      gradient: RadialGradient(
        center: Alignment(0, -0.15),
        radius: 1.15,
        colors: [
          TafaronPalette.feltMid,
          TafaronPalette.feltPrimary,
          TafaronPalette.feltDeep,
        ],
        stops: [0.0, 0.55, 1.0],
      ),
    );
  }

  static ThemeData _buildTheme({
    required ColorScheme colorScheme,
    required List<ThemeExtension<dynamic>> extensions,
  }) {
    final isDark = colorScheme.brightness == Brightness.dark;
    final baseTypography = Typography.material2021();
    final baseTextTheme = isDark ? baseTypography.white : baseTypography.black;
    final textTheme = baseTextTheme
        .copyWith(
          headlineSmall: baseTextTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
          titleLarge: baseTextTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          titleMedium: baseTextTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          labelLarge: baseTextTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        )
        .apply(
          bodyColor: colorScheme.onSurface,
          displayColor: colorScheme.onSurface,
        );

    final cardShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: colorScheme.outlineVariant),
    );
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: colorScheme.brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colorScheme.surface,
      textTheme: textTheme,
      extensions: extensions,
      appBarTheme: AppBarThemeData(
        backgroundColor:
            isDark ? TafaronPalette.feltDeep : colorScheme.surfaceContainerLow,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: colorScheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        color: colorScheme.surfaceContainer,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: cardShape,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colorScheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: isDark
                ? TafaronPalette.brassGold.withValues(alpha: 0.35)
                : colorScheme.outlineVariant,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colorScheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: buttonShape,
          minimumSize: const Size(48, 46),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: colorScheme.surfaceContainerHigh,
          foregroundColor: colorScheme.onSurface,
          shape: buttonShape,
          minimumSize: const Size(48, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor:
              isDark ? TafaronPalette.brassBright : colorScheme.primary,
          side: BorderSide(
            color: isDark
                ? TafaronPalette.brassGold.withValues(alpha: 0.6)
                : colorScheme.outline,
          ),
          shape: buttonShape,
          minimumSize: const Size(48, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor:
              isDark ? TafaronPalette.brassBright : colorScheme.primary,
          shape: buttonShape,
          minimumSize: const Size(44, 44),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colorScheme.surfaceContainerHigh,
        selectedColor: colorScheme.primaryContainer,
        side: BorderSide(color: colorScheme.outlineVariant),
        labelStyle: textTheme.labelMedium?.copyWith(color: colorScheme.onSurface),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      dividerTheme: DividerThemeData(
        color: colorScheme.outlineVariant,
        thickness: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colorScheme.inverseSurface,
        contentTextStyle: TextStyle(color: colorScheme.onInverseSurface),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: colorScheme.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.8),
        ),
      ),
    );
  }
}
