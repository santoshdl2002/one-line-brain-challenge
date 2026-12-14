import 'package:flutter/material.dart';

/// Design tokens from the specification (section 1).
class AppColors {
  static const bg = Color(0xFF080B18);
  static const bg2 = Color(0xFF11172A);
  static const card = Color(0xFF171E35);
  static const purple = Color(0xFF9257FF);
  static const neon = Color(0xFFC18AFF);
  static const success = Color(0xFF39D98A);
  static const error = Color(0xFFFF5277);
  static const text = Color(0xFFFFFFFF);
  static const text2 = Color(0xFFA8B0C5);
  static const cyan = Color(0xFF4FC3F7);
  static const pink = Color(0xFFE84FB0);
  static const gold = Color(0xFFFFC857);

  /// Path gradient: cyan -> purple -> pink along the stroke.
  static Color pathColor(double t) {
    t = t.clamp(0.0, 1.0);
    return t < 0.5 ? Color.lerp(cyan, purple, t * 2)! : Color.lerp(purple, pink, (t - 0.5) * 2)!;
  }
}

ThemeData buildTheme() {
  final base = ThemeData(useMaterial3: true, brightness: Brightness.dark);
  const r = BorderRadius.all(Radius.circular(16));
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.bg,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.purple,
      secondary: AppColors.neon,
      surface: AppColors.bg2,
      error: AppColors.error,
    ),
    cardTheme: const CardThemeData(color: AppColors.card, shape: RoundedRectangleBorder(borderRadius: r), margin: EdgeInsets.zero),
    appBarTheme: const AppBarTheme(backgroundColor: Colors.transparent, elevation: 0, centerTitle: true),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.purple,
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 52),
        shape: const RoundedRectangleBorder(borderRadius: r),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.bg2,
      indicatorColor: AppColors.purple.withValues(alpha: 0.35),
      labelTextStyle: WidgetStateProperty.all(const TextStyle(fontSize: 12, color: AppColors.text2)),
    ),
    dialogTheme: const DialogThemeData(backgroundColor: AppColors.card, shape: RoundedRectangleBorder(borderRadius: r)),
    textTheme: base.textTheme.apply(bodyColor: AppColors.text, displayColor: AppColors.text),
  );
}

class Background extends StatelessWidget {
  final Widget child;
  const Background({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.6),
            radius: 1.3,
            colors: [Color(0xFF1B1446), AppColors.bg],
          ),
        ),
        child: child,
      );
}

class StarRow extends StatelessWidget {
  final int stars;
  final double size;
  const StarRow(this.stars, {super.key, this.size = 14});
  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(
          3,
          (i) => Icon(i < stars ? Icons.star_rounded : Icons.star_outline_rounded,
              size: size, color: i < stars ? AppColors.gold : AppColors.text2.withValues(alpha: 0.5)),
        ),
      );
}
