import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

class AppTheme {
  static final ThemeData lightTheme = _build();

  static ThemeData _build() {
    final base = GoogleFonts.notoSansKrTextTheme();
    TextStyle font(double size, FontWeight weight, Color color) =>
        GoogleFonts.notoSansKr(
          fontSize: size,
          fontWeight: weight,
          color: color,
          letterSpacing: -0.2,
        );
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        surface: AppColors.surface,
        error: AppColors.error,
      ).copyWith(
        surfaceTint: Colors.transparent,
        // 선택된 버튼·시간 선택 창 등이 보라/분홍 기본색 대신 앱의 파란 톤을 쓰도록
        secondary: AppColors.primary,
        onSecondary: Colors.white,
        secondaryContainer: AppColors.primarySoft,
        onSecondaryContainer: AppColors.primaryDark,
        tertiary: AppColors.primary,
        onTertiary: Colors.white,
        tertiaryContainer: AppColors.primarySoft,
        onTertiaryContainer: AppColors.primaryDark,
        primaryContainer: AppColors.primarySoft,
        onPrimaryContainer: AppColors.primaryDark,
        surfaceContainerLowest: Colors.white,
        surfaceContainerLow: Colors.white,
        surfaceContainer: Colors.white,
        surfaceContainerHigh: Colors.white,
        surfaceContainerHighest: AppColors.divider,
        outline: AppColors.border,
        outlineVariant: AppColors.divider,
      ),
      dividerColor: AppColors.divider,
      textTheme: base.copyWith(
        headlineLarge: font(32, FontWeight.w800, AppColors.textPrimary),
        headlineMedium: font(26, FontWeight.w800, AppColors.textPrimary),
        titleLarge: font(20, FontWeight.w700, AppColors.textPrimary),
        titleMedium: font(16, FontWeight.w700, AppColors.textPrimary),
        bodyLarge: font(16, FontWeight.w400, AppColors.textPrimary),
        bodyMedium: font(14, FontWeight.w400, AppColors.textSecondary),
        bodySmall: font(13, FontWeight.w400, AppColors.textTertiary),
        labelLarge: font(14, FontWeight.w700, AppColors.textPrimary),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: font(18, FontWeight.w700, AppColors.textPrimary),
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.border,
          minimumSize: const Size(double.infinity, 54),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: font(16, FontWeight.w700, Colors.white),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textPrimary,
          side: const BorderSide(color: AppColors.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: font(14, FontWeight.w700, AppColors.textPrimary),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          textStyle: font(14, FontWeight.w600, AppColors.primary),
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.surface,
        selectedColor: AppColors.navy,
        side: const BorderSide(color: AppColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        // 고른 칩은 남색 배경이라 글자를 흰색으로 (Material 3 는 secondaryLabelStyle 을 쓰지 않는다)
        labelStyle: font(13, FontWeight.w600, AppColors.textPrimary).copyWith(
          color: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? Colors.white
                : AppColors.textPrimary,
          ),
        ),
        checkmarkColor: Colors.white,
        secondaryLabelStyle: font(13, FontWeight.w700, Colors.white),
        showCheckmark: false,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: AppColors.border,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.textPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.divider,
        thickness: 1,
        space: 1,
      ),
      listTileTheme: const ListTileThemeData(iconColor: AppColors.textSecondary),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? AppColors.primarySoft
                : AppColors.surface,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? AppColors.primary
                : AppColors.textSecondary,
          ),
          side: const WidgetStatePropertyAll(
            BorderSide(color: AppColors.border),
          ),
          textStyle: WidgetStatePropertyAll(
            font(14, FontWeight.w700, AppColors.textPrimary),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: AppColors.surface,
        dayPeriodColor: AppColors.primarySoft,
        dayPeriodTextColor: AppColors.textPrimary,
        dayPeriodBorderSide: const BorderSide(color: AppColors.border),
        hourMinuteColor: AppColors.divider,
        dialBackgroundColor: AppColors.divider,
        dialHandColor: AppColors.primary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: AppColors.primary,
        headerForegroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? font(11, FontWeight.w700, AppColors.navy)
              : font(11, FontWeight.w500, AppColors.textTertiary),
        ),
      ),
      // 최신 안드로이드 앱 방식: 새 화면이 살짝 밀려오며 부드럽게 나타난다.
      // (앱이 뒤로 갈 때도 새 화면을 띄우는 구조라 방향이 없는 효과를 골랐다)
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
        },
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: font(14, FontWeight.w500, AppColors.textPrimary),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: const WidgetStatePropertyAll(AppColors.surface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
      ),
    );
  }
}
