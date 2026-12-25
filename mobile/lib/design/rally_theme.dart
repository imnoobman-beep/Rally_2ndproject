import 'package:material_ui/material_ui.dart';

abstract final class RallyDesign {
  static const background = Color(0xff101c17);
  static const bar = Color(0xff10271f);
  static const surface = Color(0xff182b22);
  static const raised = Color(0xff21382c);
  static const stroke = Color(0xff3b5949);
  static const text = Color(0xffeff7ef);
  static const muted = Color(0xffb2c7b8);
  static const lime = Color(0xffd5f347);
  static const ink = Color(0xff162413);
  static const green = Color(0xff92d4ae);
  static const court = 'assets/rally-design-court.webp';
  static const analysis = 'assets/rally-design-analysis.webp';

  static ThemeData theme() {
    final colors = ColorScheme.fromSeed(
      seedColor: green,
      brightness: Brightness.dark,
      primary: lime,
      onPrimary: ink,
      primaryContainer: raised,
      onPrimaryContainer: text,
      secondary: green,
      onSecondary: ink,
      secondaryContainer: surface,
      onSecondaryContainer: text,
      surface: background,
      onSurface: text,
      onSurfaceVariant: muted,
      outline: stroke,
      outlineVariant: stroke,
    );
    final base = ThemeData(
      colorScheme: colors,
      scaffoldBackgroundColor: background,
    );
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: const BorderSide(color: stroke),
    );
    return base.copyWith(
      appBarTheme: const AppBarThemeData(
        backgroundColor: bar,
        foregroundColor: text,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
          side: const BorderSide(color: stroke),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: surface,
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: lime),
        ),
        labelStyle: const TextStyle(color: muted),
        hintStyle: const TextStyle(color: muted),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: surface,
        selectedColor: raised,
        checkmarkColor: lime,
        labelStyle: const TextStyle(color: text),
        side: const BorderSide(color: stroke),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: lime,
          foregroundColor: ink,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          side: const BorderSide(color: stroke),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      dividerColor: stroke,
    );
  }
}

class RallyGlass extends StatelessWidget {
  const RallyGlass({super.key, required this.child, this.radius = 13});
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        border: Border.all(color: RallyDesign.stroke),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff294538), Color(0xff1a3026), Color(0xff172b23)],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x5508110c),
            offset: Offset(0, 4),
            blurRadius: 9,
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

class RallyArtwork extends StatelessWidget {
  const RallyArtwork({
    super.key,
    required this.asset,
    required this.height,
    this.child,
  });
  final String asset;
  final double height;
  final Widget? child;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(asset, fit: BoxFit.cover, excludeFromSemantics: true),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Color(0xbf0d2117)],
                stops: [0.32, 1],
              ),
            ),
          ),
          if (child != null)
            Align(alignment: Alignment.bottomLeft, child: child),
        ],
      ),
    ),
  );
}
