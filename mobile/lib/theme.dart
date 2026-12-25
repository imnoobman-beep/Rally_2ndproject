import 'package:material_ui/material_ui.dart';

/// 앱 전체에서 함께 쓰는 색입니다. 화면마다 색을 새로 만들지 말고 여기서 가져옵니다.
abstract final class RallyColors {
  static const ground = Color(0xfff3f3f1);
  static const surface = Color(0xffffffff);
  static const ink = Color(0xff1c1d1f);
  static const muted = Color(0xff62646a);
  static const line = Color(0xffe4e4e0);

  /// 가장 중요한 동작 하나와 남은 자리처럼 눈에 띄어야 하는 정보에만 씁니다.
  static const accent = Color(0xff2457f5);
  static const accentSoft = Color(0xffe3eaff);
}

/// 영상이 주인공인 영상분석 화면에서만 쓰는 어두운 색입니다.
abstract final class RallyNight {
  static const ground = Color(0xff101512);
  static const surface = Color(0xff1b221e);
  static const raised = Color(0xff2b342f);
  static const ink = Color(0xfff5f3ec);
  static const muted = Color(0xffa3ada7);
  static const accent = Color(0xff2fb487);
}

final ThemeData rallyTheme = _theme(
  const ColorScheme.light(
    primary: RallyColors.accent,
    onPrimary: Colors.white,
    primaryContainer: RallyColors.accentSoft,
    onPrimaryContainer: Color(0xff143aa8),
    secondary: RallyColors.ink,
    onSecondary: Colors.white,
    secondaryContainer: RallyColors.accentSoft,
    onSecondaryContainer: Color(0xff143aa8),
    surface: RallyColors.surface,
    onSurface: RallyColors.ink,
    onSurfaceVariant: RallyColors.muted,
    surfaceContainerLowest: RallyColors.surface,
    surfaceContainerLow: RallyColors.surface,
    surfaceContainer: RallyColors.surface,
    surfaceContainerHigh: RallyColors.surface,
    surfaceContainerHighest: RallyColors.ground,
    outline: Color(0xff8b8d92),
    outlineVariant: RallyColors.line,
    error: Color(0xffc62f2f),
  ),
  ground: RallyColors.ground,
  chosen: RallyColors.ink,
  onChosen: Colors.white,
);

final ThemeData rallyNightTheme = _theme(
  const ColorScheme.dark(
    primary: RallyNight.ink,
    onPrimary: Color(0xff14201a),
    primaryContainer: RallyNight.raised,
    onPrimaryContainer: RallyNight.ink,
    secondary: RallyNight.accent,
    onSecondary: Color(0xff0b1a13),
    secondaryContainer: RallyNight.raised,
    onSecondaryContainer: RallyNight.ink,
    surface: RallyNight.surface,
    onSurface: RallyNight.ink,
    onSurfaceVariant: RallyNight.muted,
    surfaceContainerLowest: RallyNight.ground,
    surfaceContainerLow: RallyNight.surface,
    surfaceContainer: RallyNight.surface,
    surfaceContainerHigh: RallyNight.surface,
    surfaceContainerHighest: RallyNight.raised,
    outline: Color(0xff7d8a83),
    outlineVariant: RallyNight.raised,
    error: Color(0xffff8f85),
    onError: Color(0xff3b0907),
  ),
  ground: RallyNight.ground,
  chosen: RallyNight.ink,
  onChosen: const Color(0xff14201a),
);

ThemeData _theme(
  ColorScheme colors, {
  required Color ground,
  required Color chosen,
  required Color onChosen,
}) {
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
  );
  return ThemeData(
    colorScheme: colors,
    brightness: colors.brightness,
    scaffoldBackgroundColor: ground,
    dividerTheme: DividerThemeData(color: colors.outlineVariant),
    appBarTheme: AppBarTheme(
      backgroundColor: ground,
      foregroundColor: colors.onSurface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
    ),
    cardTheme: CardThemeData(
      color: colors.surface,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: buttonShape),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: buttonShape,
        foregroundColor: colors.onSurface,
        side: BorderSide(color: colors.outlineVariant),
      ),
    ),
    expansionTileTheme: const ExpansionTileThemeData(
      shape: Border(),
      collapsedShape: Border(),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: colors.surface,
      selectedColor: chosen,
      checkmarkColor: onChosen,
      side: BorderSide(color: colors.outlineVariant),
      shape: const StadiumBorder(),
      labelStyle: TextStyle(
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? onChosen
              : colors.onSurface,
        ),
      ),
    ),
  );
}

/// 영상분석에서 새로 여는 화면도 어두운 테마를 이어받게 합니다.
MaterialPageRoute<T> rallyNightRoute<T>(WidgetBuilder builder) =>
    MaterialPageRoute<T>(
      builder: (_) => Theme(
        data: rallyNightTheme,
        child: Builder(builder: builder),
      ),
    );
