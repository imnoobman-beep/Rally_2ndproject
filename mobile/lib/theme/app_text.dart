import 'package:material_ui/material_ui.dart';

/// Four roles shared by pages, dialogs, and custom-painted labels.
abstract final class AppText {
  static const family = 'Pretendard';

  static const titleSize = 22.0;
  static const subtitleSize = 17.0;
  static const itemSize = 16.0;
  static const detailSize = 14.0;

  static const titleWeight = FontWeight.w700;
  static const subtitleWeight = FontWeight.w700;
  static const itemWeight = FontWeight.w600;
  static const detailWeight = FontWeight.w500;

  static const title = TextStyle(
    fontFamily: family,
    fontSize: titleSize,
    fontWeight: titleWeight,
  );
  static const subtitle = TextStyle(
    fontFamily: family,
    fontSize: subtitleSize,
    fontWeight: subtitleWeight,
  );
  static const item = TextStyle(
    fontFamily: family,
    fontSize: itemSize,
    fontWeight: itemWeight,
  );
  static const detail = TextStyle(
    fontFamily: family,
    fontSize: detailSize,
    fontWeight: detailWeight,
  );

  static TextTheme _roles(TextTheme text) => text.copyWith(
    displayLarge: text.displayLarge?.merge(title),
    displayMedium: text.displayMedium?.merge(title),
    displaySmall: text.displaySmall?.merge(title),
    headlineLarge: text.headlineLarge?.merge(title),
    headlineMedium: text.headlineMedium?.merge(title),
    headlineSmall: text.headlineSmall?.merge(title),
    titleLarge: text.titleLarge?.merge(title),
    titleMedium: text.titleMedium?.merge(subtitle),
    titleSmall: text.titleSmall?.merge(item),
    bodyLarge: text.bodyLarge?.merge(item),
    bodyMedium: text.bodyMedium?.merge(detail),
    bodySmall: text.bodySmall?.merge(detail),
    labelLarge: text.labelLarge?.merge(item),
    labelMedium: text.labelMedium?.merge(item),
    labelSmall: text.labelSmall?.merge(detail),
  );

  static ThemeData theme(ThemeData base) => base.copyWith(
    textTheme: _roles(base.textTheme),
    primaryTextTheme: _roles(base.primaryTextTheme),
    listTileTheme: base.listTileTheme.copyWith(
      titleTextStyle:
          (base.listTileTheme.titleTextStyle ??
                  item.copyWith(color: base.colorScheme.onSurface))
              .merge(item),
      subtitleTextStyle:
          (base.listTileTheme.subtitleTextStyle ??
                  detail.copyWith(color: base.colorScheme.onSurfaceVariant))
              .merge(detail),
      leadingAndTrailingTextStyle:
          (base.listTileTheme.leadingAndTrailingTextStyle ??
                  detail.copyWith(color: base.colorScheme.onSurfaceVariant))
              .merge(detail),
    ),
    navigationBarTheme: base.navigationBarTheme.copyWith(
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) =>
            (base.navigationBarTheme.labelTextStyle?.resolve(states) ??
                    const TextStyle())
                .merge(item),
      ),
    ),
    tabBarTheme: base.tabBarTheme.copyWith(
      labelStyle: (base.tabBarTheme.labelStyle ?? const TextStyle()).merge(
        item,
      ),
      unselectedLabelStyle:
          (base.tabBarTheme.unselectedLabelStyle ?? const TextStyle()).merge(
            item,
          ),
    ),
  );
}
