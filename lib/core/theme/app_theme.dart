import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 全局配色：只使用黑、白、蓝三色系（含中性灰阶）。
class AppColors {
  AppColors._();

  static const Color blue = Color(0xFF2563EB);
  static const Color blueDeep = Color(0xFF1B4FD8);
  static const Color blueSoft = Color(0xFFEEF3FF);
  static const Color blueLine = Color(0xFFD6E2FF);

  static const Color ink = Color(0xFF0A0F1A);
  static const Color inkSoft = Color(0xFF3B4554);
  static const Color muted = Color(0xFF6B7686);
  static const Color faint = Color(0xFF9AA4B2);

  static const Color white = Color(0xFFFFFFFF);
  static const Color bg = Color(0xFFF7F9FC);
  static const Color surface = Color(0xFFF2F5F9);
  static const Color border = Color(0xFFE5EAF1);
  static const Color borderStrong = Color(0xFFD4DBE5);

  static const Color danger = Color(0xFF0A0F1A);
}

class AppRadius {
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 18;
  static const double xl = 24;
}

TextStyle _ts({
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color color = AppColors.ink,
  double? height,
  double? letterSpacing,
}) =>
    TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );

class AppText {
  AppText._();

  static TextStyle display = _ts(size: 26, weight: FontWeight.w700, height: 1.2, letterSpacing: -0.3);
  static TextStyle h1 = _ts(size: 21, weight: FontWeight.w700, height: 1.25, letterSpacing: -0.2);
  static TextStyle h2 = _ts(size: 17, weight: FontWeight.w700, height: 1.3);
  static TextStyle h3 = _ts(size: 15, weight: FontWeight.w600, height: 1.35);
  static TextStyle body = _ts(size: 14, weight: FontWeight.w400, height: 1.5);
  static TextStyle bodyStrong = _ts(size: 14, weight: FontWeight.w600, height: 1.45);
  static TextStyle small = _ts(size: 12.5, weight: FontWeight.w400, color: AppColors.muted, height: 1.5);
  static TextStyle tiny = _ts(size: 11.5, weight: FontWeight.w500, color: AppColors.faint, height: 1.4);
  static TextStyle mono = _ts(size: 12, weight: FontWeight.w500, color: AppColors.inkSoft, height: 1.45);
  static TextStyle button = _ts(size: 15, weight: FontWeight.w600, letterSpacing: 0.1);
}

ThemeData buildAppTheme({required bool useAlkatip}) {
  final String? family = useAlkatip ? 'Alkatip' : null;
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: family,
    scaffoldBackgroundColor: AppColors.bg,
    colorScheme: const ColorScheme.light(
      primary: AppColors.blue,
      onPrimary: Colors.white,
      secondary: AppColors.blue,
      onSecondary: Colors.white,
      surface: AppColors.white,
      onSurface: AppColors.ink,
      error: AppColors.ink,
      onError: Colors.white,
      outline: AppColors.border,
    ),
    splashFactory: InkSparkle.splashFactory,
    visualDensity: VisualDensity.standard,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: _SoftPageTransitionsBuilder(),
      TargetPlatform.iOS: _SoftPageTransitionsBuilder(),
    }),
  );
  final textTheme = base.textTheme.apply(
    bodyColor: AppColors.ink,
    displayColor: AppColors.ink,
    fontFamily: family,
  );
  return base.copyWith(
    textTheme: textTheme,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      iconTheme: IconThemeData(color: AppColors.ink, size: 22),
      titleTextStyle: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
      ),
      systemOverlayStyle: SystemUiOverlayStyle.dark,
    ),
    dividerTheme: const DividerThemeData(color: AppColors.border, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.white,
      hintStyle: AppText.body.copyWith(color: AppColors.faint),
      labelStyle: AppText.body.copyWith(color: AppColors.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: const BorderSide(color: AppColors.blue, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: const BorderSide(color: AppColors.ink),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: const BorderSide(color: AppColors.ink, width: 1.5),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13.5, height: 1.4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
      elevation: 0,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      showDragHandle: true,
      dragHandleColor: AppColors.borderStrong,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
      titleTextStyle: AppText.h2,
      contentTextStyle: AppText.body.copyWith(color: AppColors.inkSoft),
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: AppColors.blue,
      selectionColor: AppColors.blueSoft,
      selectionHandleColor: AppColors.blue,
    ),
  );
}

/// 柔和、快速的页面转场（淡入 + 轻微上移），保持整体流畅感。
class _SoftPageTransitionsBuilder extends PageTransitionsBuilder {
  const _SoftPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0.03, 0.015), end: Offset.zero).animate(curved),
        child: child,
      ),
    );
  }
}
