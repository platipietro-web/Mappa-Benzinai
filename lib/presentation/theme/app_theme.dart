import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:mappa_prezzi_benzina/core/utils/price_level.dart';

// ═════════════════════════════════════════════════════════════════════════════
//  Design system "Prezzi Benzina"
//
//  Tutti i valori visivi dell'app vivono qui: colori, tipografia, forme,
//  spaziature, ombre e lo stile dei componenti Material. Le schermate NON
//  devono usare colori esadecimali o font scritti a mano: usano AppTheme,
//  AppText, AppSpace, AppRadius, AppShadows e i widget di widgets/ui/app_ui.dart.
// ═════════════════════════════════════════════════════════════════════════════

class AppTheme {
  AppTheme._();

  static const String fontFamily = 'PlusJakartaSans';

  // ─── Brand ─────────────────────────────────────────────────────────────────
  static const Color primaryColor = Color(0xFF2457F5); // blu "strada"
  static const Color primaryDark = Color(0xFF1739B8); // premuto / gradienti
  static const Color primarySoft = Color(0xFFEAF0FF); // sfondi tinti
  static const Color ink = Color(0xFF0B1530); // hero scuri, snackbar
  static const Color secondaryColor = Color(0xFF12A150); // verde (successo)
  static const Color accentColor = Color(0xFFF5A524); // ambra (evidenze)

  // ─── Superfici ─────────────────────────────────────────────────────────────
  static const Color backgroundColor = Color(0xFFF3F5F9);
  static const Color surfaceColor = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFF1F4F9); // campi, chip spenti
  static const Color borderColor = Color(0xFFE4E8F0);
  static const Color dividerColor = Color(0xFFEEF1F6);

  // ─── Testo ─────────────────────────────────────────────────────────────────
  static const Color textPrimaryColor = Color(0xFF0F172A);
  static const Color textSecondaryColor = Color(0xFF5A6478);
  static const Color textTertiaryColor = Color(0xFF8C95A8); // solo non essenziale

  // ─── Stati ─────────────────────────────────────────────────────────────────
  static const Color errorColor = Color(0xFFE5484D);
  static const Color errorSoft = Color(0xFFFDECEC);
  static const Color successColor = Color(0xFF12A150);
  static const Color successSoft = Color(0xFFE7F6EE);
  static const Color warningColor = Color(0xFFB7791F); // testo su warningSoft
  static const Color warningSoft = Color(0xFFFFF5E1);
  static const Color infoColor = primaryColor;
  static const Color infoSoft = primarySoft;

  // ─── Livello prezzo (pin e prezzi) ─────────────────────────────────────────
  static const Color priceCheap = Color(0xFF12A150);
  static const Color priceAverage = Color(0xFFE3A008);
  static const Color priceExpensive = Color(0xFFE5484D);

  /// Colore per un [PriceLevel]; null → colore neutro del brand.
  static Color priceLevelColor(PriceLevel? level) {
    switch (level) {
      case PriceLevel.cheap:
        return priceCheap;
      case PriceLevel.average:
        return priceAverage;
      case PriceLevel.expensive:
        return priceExpensive;
      case null:
        return primaryColor;
    }
  }

  /// Etichetta leggibile per un [PriceLevel].
  static String priceLevelLabel(PriceLevel level) {
    switch (level) {
      case PriceLevel.cheap:
        return 'Conveniente';
      case PriceLevel.average:
        return 'Nella media';
      case PriceLevel.expensive:
        return 'Sopra la media';
    }
  }

  // ─── Tipi di carburante ────────────────────────────────────────────────────
  // Usati solo come piccoli accenti (pallino/icona), mai per colorare il
  // prezzo: il colore del prezzo è riservato al livello (conveniente/caro).
  // Volutamente niente verde, giallo/ambra o rosso: sono i colori della
  // legenda prezzi e un pallino verde accanto a un prezzo verrebbe letto
  // come "conveniente".
  static Color fuelColor(String fuelType) {
    final n = fuelType.toLowerCase();
    if (n.contains('hvo')) return const Color(0xFF0E7490);
    if (n.contains('benzina')) return const Color(0xFF2457F5);
    if (n.contains('gasolio') || n.contains('diesel')) {
      return const Color(0xFF334155);
    }
    if (n.contains('gpl')) return const Color(0xFF8B5CF6);
    if (n.contains('metano') || n.contains('gnc') || n.contains('gnl')) {
      return const Color(0xFFC026D3);
    }
    if (n.contains('idrogeno')) return const Color(0xFF0891B2);
    return const Color(0xFF64748B);
  }

  // ─── Sezioni dell'app (colore identificativo) ──────────────────────────────
  static const Color carWashColor = Color(0xFF0891B2);
  static const Color carWashSoft = Color(0xFFE3F5F9);
  static const Color favoriteColor = Color(0xFFE5484D);

  // ─── Tema chiaro ───────────────────────────────────────────────────────────
  static ThemeData get lightTheme {
    final scheme = ColorScheme.fromSeed(
      seedColor: primaryColor,
      brightness: Brightness.light,
    ).copyWith(
      primary: primaryColor,
      onPrimary: Colors.white,
      primaryContainer: primarySoft,
      onPrimaryContainer: primaryDark,
      secondary: secondaryColor,
      onSecondary: Colors.white,
      secondaryContainer: successSoft,
      onSecondaryContainer: const Color(0xFF0B6B36),
      tertiary: accentColor,
      onTertiary: ink,
      error: errorColor,
      onError: Colors.white,
      errorContainer: errorSoft,
      surface: surfaceColor,
      onSurface: textPrimaryColor,
      onSurfaceVariant: textSecondaryColor,
      surfaceContainerLowest: surfaceColor,
      surfaceContainerLow: const Color(0xFFF8F9FC),
      surfaceContainer: surfaceMuted,
      surfaceContainerHigh: const Color(0xFFEBEFF5),
      surfaceContainerHighest: const Color(0xFFE5EAF1),
      outline: const Color(0xFFCBD2DE),
      outlineVariant: borderColor,
      inverseSurface: ink,
      onInverseSurface: Colors.white,
      shadow: const Color(0xFF0F172A),
      surfaceTint: Colors.transparent,
    );

    final textTheme = AppText.textTheme;

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      fontFamily: fontFamily,
      textTheme: textTheme,
      primaryColor: primaryColor,
      scaffoldBackgroundColor: backgroundColor,
      canvasColor: surfaceColor,
      dividerColor: dividerColor,
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,

      appBarTheme: AppBarTheme(
        backgroundColor: backgroundColor,
        foregroundColor: textPrimaryColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: AppSpace.lg,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        titleTextStyle: AppText.title.copyWith(fontSize: 20),
        iconTheme: const IconThemeData(color: textPrimaryColor, size: 24),
      ),

      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: 0,
        backgroundColor: surfaceColor,
        surfaceTintColor: Colors.transparent,
        indicatorColor: primarySoft,
        indicatorShape: const StadiumBorder(),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
              size: 24,
              color: states.contains(WidgetState.selected)
                  ? primaryColor
                  : textSecondaryColor,
            )),
        labelTextStyle: WidgetStateProperty.resolveWith((states) =>
            AppText.labelSmall.copyWith(
              fontSize: 12,
              color: states.contains(WidgetState.selected)
                  ? primaryColor
                  : textSecondaryColor,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w700
                  : FontWeight.w600,
            )),
      ),

      cardTheme: CardThemeData(
        color: surfaceColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: const BorderSide(color: borderColor),
        ),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceColor,
        isDense: false,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        prefixIconColor: textSecondaryColor,
        suffixIconColor: textSecondaryColor,
        hintStyle: AppText.body.copyWith(color: textTertiaryColor),
        labelStyle: AppText.body.copyWith(color: textSecondaryColor),
        floatingLabelStyle: AppText.label.copyWith(color: primaryColor),
        helperStyle: AppText.caption,
        errorStyle: AppText.caption.copyWith(color: errorColor),
        border: _inputBorder(borderColor),
        enabledBorder: _inputBorder(borderColor),
        focusedBorder: _inputBorder(primaryColor, width: 1.6),
        errorBorder: _inputBorder(errorColor),
        focusedErrorBorder: _inputBorder(errorColor, width: 1.6),
        disabledBorder: _inputBorder(dividerColor),
      ),

      filledButtonTheme: FilledButtonThemeData(style: _primaryButtonStyle),
      elevatedButtonTheme: ElevatedButtonThemeData(style: _primaryButtonStyle),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primaryColor,
          backgroundColor: surfaceColor,
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          side: const BorderSide(color: Color(0xFFCFD8EA), width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          textStyle: AppText.button,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primaryColor,
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          textStyle: AppText.label.copyWith(fontSize: 14),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: textPrimaryColor,
          minimumSize: const Size(44, 44),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 2,
        highlightElevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadius.lg)),
        ),
      ),

      chipTheme: ChipThemeData(
        backgroundColor: surfaceColor,
        selectedColor: primarySoft,
        disabledColor: surfaceMuted,
        checkmarkColor: primaryColor,
        side: WidgetStateBorderSide.resolveWith((states) => BorderSide(
              color: states.contains(WidgetState.selected)
                  ? primaryColor.withValues(alpha: 0.45)
                  : borderColor,
            )),
        shape: const StadiumBorder(),
        labelStyle: AppText.label.copyWith(color: textPrimaryColor),
        secondaryLabelStyle: AppText.label.copyWith(color: primaryDark),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        iconTheme: const IconThemeData(size: 18, color: textSecondaryColor),
        showCheckmark: true,
      ),

      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 44)),
          textStyle: WidgetStatePropertyAll(AppText.label),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          )),
          side: const WidgetStatePropertyAll(BorderSide(color: borderColor)),
          backgroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? primarySoft
                  : surfaceColor),
          foregroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? primaryDark
                  : textSecondaryColor),
        ),
      ),

      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surfaceColor,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: surfaceColor,
        elevation: 0,
        modalElevation: 0,
        showDragHandle: true,
        dragHandleColor: Color(0xFFD3D9E4),
        dragHandleSize: Size(40, 5),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        ),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: surfaceColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
        ),
        titleTextStyle: AppText.title,
        contentTextStyle: AppText.body.copyWith(color: textSecondaryColor),
      ),

      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        elevation: 0,
        contentTextStyle: AppText.body.copyWith(color: Colors.white),
        actionTextColor: const Color(0xFF9DB7FF),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),

      listTileTheme: ListTileThemeData(
        iconColor: textSecondaryColor,
        textColor: textPrimaryColor,
        titleTextStyle: AppText.bodyStrong,
        subtitleTextStyle: AppText.caption,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        minVerticalPadding: 12,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),

      dividerTheme: const DividerThemeData(
        color: dividerColor,
        thickness: 1,
        space: 1,
      ),

      tabBarTheme: TabBarThemeData(
        labelColor: primaryColor,
        unselectedLabelColor: textSecondaryColor,
        labelStyle: AppText.label,
        unselectedLabelStyle: AppText.label,
        indicatorColor: primaryColor,
        dividerColor: dividerColor,
      ),

      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? Colors.white : null),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? primaryColor : null),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? primaryColor : null),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? primaryColor
                : textTertiaryColor),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: primaryColor,
        linearTrackColor: primarySoft,
        circularTrackColor: Colors.transparent,
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: primaryColor,
        inactiveTrackColor: primarySoft,
        thumbColor: primaryColor,
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 600),
        decoration: BoxDecoration(
          color: ink.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(AppRadius.xs),
        ),
        textStyle: AppText.caption.copyWith(color: Colors.white),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surfaceColor,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shadowColor: const Color(0x330F172A),
        textStyle: AppText.body,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: primaryColor,
        selectionColor: primaryColor.withValues(alpha: 0.2),
        selectionHandleColor: primaryColor,
      ),
    );
  }

  /// L'app usa sempre il tema chiaro (themeMode: light); il tema scuro resta
  /// definito per compatibilità e parte dalla stessa tipografia.
  static ThemeData get darkTheme {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: fontFamily,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primaryColor,
        brightness: Brightness.dark,
      ),
    );
    return base.copyWith(
      scaffoldBackgroundColor: const Color(0xFF0B1220),
      primaryColor: primaryColor,
    );
  }

  static OutlineInputBorder _inputBorder(Color color, {double width = 1.2}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: BorderSide(color: color, width: width),
      );

  static final ButtonStyle _primaryButtonStyle = ButtonStyle(
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) {
        return const Color(0xFFC9D3EA);
      }
      if (states.contains(WidgetState.pressed)) return primaryDark;
      return primaryColor;
    }),
    foregroundColor: const WidgetStatePropertyAll(Colors.white),
    overlayColor: WidgetStatePropertyAll(Colors.white.withValues(alpha: 0.08)),
    elevation: const WidgetStatePropertyAll(0),
    minimumSize: const WidgetStatePropertyAll(Size(64, 52)),
    padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 22, vertical: 14)),
    shape: WidgetStatePropertyAll(RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
    )),
    textStyle: WidgetStatePropertyAll(AppText.button),
  );
}

// ═════════════════════════════════════════════════════════════════════════════
//  Tipografia — Plus Jakarta Sans (inclusa in assets/fonts)
// ═════════════════════════════════════════════════════════════════════════════

class AppText {
  AppText._();

  static const _f = AppTheme.fontFamily;
  static const List<FontFeature> _tabular = [FontFeature.tabularFigures()];

  /// Titolone (onboarding, hero). 30/800
  static const TextStyle display = TextStyle(
    fontFamily: _f,
    fontSize: 30,
    height: 1.15,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.6,
    color: AppTheme.textPrimaryColor,
  );

  /// Titolo di pagina. 24/800
  static const TextStyle headline = TextStyle(
    fontFamily: _f,
    fontSize: 24,
    height: 1.2,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.4,
    color: AppTheme.textPrimaryColor,
  );

  /// Titolo di sezione / card importante. 18/700
  static const TextStyle title = TextStyle(
    fontFamily: _f,
    fontSize: 18,
    height: 1.25,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
    color: AppTheme.textPrimaryColor,
  );

  /// Titolo di card / elemento di lista. 16/700
  static const TextStyle titleSmall = TextStyle(
    fontFamily: _f,
    fontSize: 16,
    height: 1.3,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.1,
    color: AppTheme.textPrimaryColor,
  );

  /// Testo normale. 15/500
  static const TextStyle body = TextStyle(
    fontFamily: _f,
    fontSize: 15,
    height: 1.45,
    fontWeight: FontWeight.w500,
    color: AppTheme.textPrimaryColor,
  );

  /// Testo normale in evidenza. 15/600
  static const TextStyle bodyStrong = TextStyle(
    fontFamily: _f,
    fontSize: 15,
    height: 1.4,
    fontWeight: FontWeight.w600,
    color: AppTheme.textPrimaryColor,
  );

  /// Testo secondario (descrizioni, sottotitoli). 13.5/500 grigio
  static const TextStyle caption = TextStyle(
    fontFamily: _f,
    fontSize: 13.5,
    height: 1.4,
    fontWeight: FontWeight.w500,
    color: AppTheme.textSecondaryColor,
  );

  /// Etichette, chip, pulsanti piccoli. 13/600
  static const TextStyle label = TextStyle(
    fontFamily: _f,
    fontSize: 13,
    height: 1.2,
    fontWeight: FontWeight.w600,
    color: AppTheme.textPrimaryColor,
  );

  /// Micro-etichette (badge, "overline"). 11.5/700
  static const TextStyle labelSmall = TextStyle(
    fontFamily: _f,
    fontSize: 11.5,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.2,
    color: AppTheme.textSecondaryColor,
  );

  /// Testo dei pulsanti. 15/700
  static const TextStyle button = TextStyle(
    fontFamily: _f,
    fontSize: 15,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.1,
  );

  /// Prezzo grande (dettaglio, card in evidenza). Cifre tabellari.
  static const TextStyle priceLarge = TextStyle(
    fontFamily: _f,
    fontSize: 24,
    height: 1.1,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.4,
    fontFeatures: _tabular,
    color: AppTheme.textPrimaryColor,
  );

  /// Prezzo standard (card, liste). Cifre tabellari.
  static const TextStyle price = TextStyle(
    fontFamily: _f,
    fontSize: 17,
    height: 1.15,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.2,
    fontFeatures: _tabular,
    color: AppTheme.textPrimaryColor,
  );

  /// Numeri piccoli allineati (distanze, statistiche compatte).
  static const TextStyle numeric = TextStyle(
    fontFamily: _f,
    fontSize: 13,
    height: 1.2,
    fontWeight: FontWeight.w700,
    fontFeatures: _tabular,
    color: AppTheme.textPrimaryColor,
  );

  static const TextTheme textTheme = TextTheme(
    displayLarge: display,
    displayMedium: display,
    displaySmall: headline,
    headlineLarge: headline,
    headlineMedium: headline,
    headlineSmall: title,
    titleLarge: title,
    titleMedium: titleSmall,
    titleSmall: bodyStrong,
    bodyLarge: body,
    bodyMedium: body,
    bodySmall: caption,
    labelLarge: button,
    labelMedium: label,
    labelSmall: labelSmall,
  );
}

// ═════════════════════════════════════════════════════════════════════════════
//  Spaziature, raggi, ombre, durate
// ═════════════════════════════════════════════════════════════════════════════

class AppSpace {
  AppSpace._();
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;

  /// Margine laterale standard delle pagine.
  static const double page = 20;
}

class AppRadius {
  AppRadius._();
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 14;
  static const double lg = 18;
  static const double xl = 26;
  static const double pill = 999;
}

class AppShadows {
  AppShadows._();

  /// Card appoggiate sullo sfondo.
  static const List<BoxShadow> card = [
    BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x0D0F172A), blurRadius: 16, offset: Offset(0, 6)),
  ];

  /// Elementi che galleggiano sulla mappa (pulsanti, barre, chip).
  static const List<BoxShadow> floating = [
    BoxShadow(color: Color(0x140F172A), blurRadius: 4, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x1F0F172A), blurRadius: 24, offset: Offset(0, 10)),
  ];

  /// Pannelli e bottom sheet sopra la mappa.
  static const List<BoxShadow> sheet = [
    BoxShadow(color: Color(0x1A0F172A), blurRadius: 30, offset: Offset(0, -6)),
  ];
}

class AppDurations {
  AppDurations._();
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 400);
}
