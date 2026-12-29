import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class RedeVitaColors {
  static const Color primary = Color(0xFF3498DB);
  static const Color primaryDark = Color(0xFF2980B9);
  static const Color primaryBlue = Color(0xFF0284C7);
  static const Color success = Color(0xFF2ECC71);
  static const Color warning = Color(0xFFF39C12);
  static const Color danger = Color(0xFFE74C3C);
  static const Color bgDark = Color(0xFF0B0F17);
  static const Color bgCard = Color(0xFF151C2A);
  static const Color bgInput = Color(0xFF1E2430);
  static const Color bgHover = Color(0xFF1B2638);
  static const Color textMain = Color(0xFFF8FAFC);
  static const Color textMuted = Color(0xFF94A3B8);
  static const Color border = Color(0xFF2D3748);
  static const Color borderInput = Color(0xFF334155);
}

class RedeVitaTheme {
  static ThemeData dark() {
    final base = ThemeData.dark(useMaterial3: true);
    final textTheme = GoogleFonts.interTextTheme(base.textTheme).apply(
      bodyColor: RedeVitaColors.textMain,
      displayColor: RedeVitaColors.textMain,
    );
    return base.copyWith(
      scaffoldBackgroundColor: RedeVitaColors.bgDark,
      colorScheme: const ColorScheme.dark(
        primary: RedeVitaColors.primary,
        onPrimary: Colors.white,
        secondary: RedeVitaColors.primaryBlue,
        surface: RedeVitaColors.bgCard,
        error: RedeVitaColors.danger,
      ),
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: RedeVitaColors.bgDark,
        foregroundColor: RedeVitaColors.textMain,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: RedeVitaColors.bgCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: RedeVitaColors.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: RedeVitaColors.bgInput,
        hintStyle: const TextStyle(color: RedeVitaColors.textMuted),
        labelStyle: const TextStyle(color: RedeVitaColors.textMuted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: RedeVitaColors.borderInput),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: RedeVitaColors.borderInput),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: RedeVitaColors.primary, width: 1.5),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: RedeVitaColors.primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      dividerTheme: const DividerThemeData(color: RedeVitaColors.border, thickness: 1),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: RedeVitaColors.bgCard,
        contentTextStyle: TextStyle(color: RedeVitaColors.textMain),
        behavior: SnackBarBehavior.floating,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: RedeVitaColors.bgCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: RedeVitaColors.bgCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: RedeVitaColors.bgCard,
        indicatorColor: RedeVitaColors.primary.withOpacity(0.2),
        labelTextStyle: const WidgetStatePropertyAll(
          TextStyle(color: RedeVitaColors.textMuted, fontSize: 11),
        ),
      ),
      drawerTheme: const DrawerThemeData(backgroundColor: RedeVitaColors.bgCard),
      listTileTheme: const ListTileThemeData(
        iconColor: RedeVitaColors.textMuted,
        textColor: RedeVitaColors.textMain,
      ),
    );
  }
}
