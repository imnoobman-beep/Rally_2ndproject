import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

/// Keeps the popup presentation when a MyPage screen opens another page.
class _GlassPopupScope extends InheritedWidget {
  const _GlassPopupScope({required super.child});

  @override
  bool updateShouldNotify(_GlassPopupScope oldWidget) => false;
}

bool isInGlassPopup(BuildContext context) =>
    context.getInheritedWidgetOfExactType<_GlassPopupScope>() != null;

Route<T> glassPopupRoute<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool force = false,
}) {
  if (!force && !isInGlassPopup(context)) {
    return MaterialPageRoute<T>(builder: builder);
  }
  return PageRouteBuilder<T>(
    opaque: false,
    barrierColor: const Color(0x38121e16),
    barrierDismissible: false,
    fullscreenDialog: true,
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
    pageBuilder: (context, _, _) => _GlassPopup(builder: builder),
  );
}

/// Sizes short popup pages to their content and caps long, scrollable pages.
Widget glassPopupPage(
  BuildContext context, {
  required PreferredSizeWidget appBar,
  required Widget body,
  Widget? bottomNavigationBar,
}) {
  if (!isInGlassPopup(context)) {
    return Scaffold(
      appBar: appBar,
      body: body,
      bottomNavigationBar: bottomNavigationBar,
    );
  }
  return Material(
    type: MaterialType.transparency,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: appBar.preferredSize.height, child: appBar),
        Flexible(child: body),
        ?bottomNavigationBar,
      ],
    ),
  );
}

Widget glassFieldLabel(BuildContext context, String label) => Align(
  alignment: AlignmentDirectional.centerStart,
  child: DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xffeaf1e9),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: const Color(0xffa5b9aa)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      child: Text(label, style: Theme.of(context).textTheme.labelMedium),
    ),
  ),
);

Widget glassFormField(
  BuildContext context, {
  required String label,
  required Widget Function(String? inlineLabel) builder,
  double? maxWidth,
}) {
  if (!isInGlassPopup(context)) return builder(label);
  return Semantics(
    label: label,
    container: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(child: glassFieldLabel(context, label)),
        const SizedBox(height: 6),
        if (maxWidth == null)
          builder(null)
        else
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SizedBox(width: maxWidth, child: builder(null)),
          ),
      ],
    ),
  );
}

Future<T?> showGlassPopupDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final glass = isInGlassPopup(context);
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    useSafeArea: !glass,
    barrierColor: glass ? const Color(0x38121e16) : null,
    builder: glass
        ? (context) => _BlurredBackdrop(
            child: SafeArea(
              child: _GlassPopupScope(child: Builder(builder: builder)),
            ),
          )
        : builder,
  );
}

class _BlurredBackdrop extends StatelessWidget {
  const _BlurredBackdrop({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Positioned.fill(
        child: IgnorePointer(
          child: ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
              child: const ColoredBox(color: Color(0x22121e16)),
            ),
          ),
        ),
      ),
      child,
    ],
  );
}

class _InsetInputBorder extends OutlineInputBorder {
  const _InsetInputBorder({
    super.borderSide,
    super.borderRadius,
    super.gapPadding,
  });

  @override
  _InsetInputBorder copyWith({
    BorderSide? borderSide,
    BorderRadius? borderRadius,
    double? gapPadding,
  }) => _InsetInputBorder(
    borderSide: borderSide ?? this.borderSide,
    borderRadius: borderRadius ?? this.borderRadius,
    gapPadding: gapPadding ?? this.gapPadding,
  );

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) =>
      _keepInset(super.lerpFrom(a, t));

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) =>
      _keepInset(super.lerpTo(b, t));

  ShapeBorder? _keepInset(ShapeBorder? border) => border is OutlineInputBorder
      ? copyWith(
          borderSide: border.borderSide,
          borderRadius: border.borderRadius,
          gapPadding: border.gapPadding,
        )
      : border;

  @override
  void paintInterior(
    Canvas canvas,
    Rect rect,
    Paint paint, {
    TextDirection? textDirection,
  }) {
    super.paintInterior(canvas, rect, paint, textDirection: textDirection);
    if (rect.isEmpty) return;
    final interior = borderRadius.toRRect(rect);
    canvas.save();
    canvas.clipRRect(interior);

    final top = Rect.fromLTWH(rect.left, rect.top, rect.width, 12);
    canvas.drawRect(
      top,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x57213c2e), Color(0x20213c2e), Color(0x00213c2e)],
          stops: [0, .33, 1],
        ).createShader(top),
    );

    final side = Rect.fromLTWH(rect.left, rect.top, 7, rect.height);
    canvas.drawRect(
      side,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x30213c2e), Color(0x00213c2e)],
        ).createShader(side),
    );

    final bottom = Rect.fromLTWH(rect.left, rect.bottom - 5, rect.width, 5);
    canvas.drawRect(
      bottom,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00ffffff), Color(0xd9ffffff)],
        ).createShader(bottom),
    );
    canvas.restore();
  }
}

class _GlassPopup extends StatelessWidget {
  const _GlassPopup({required this.builder});

  final WidgetBuilder builder;

  static const _forest = Color(0xff213c2e);
  static const _rim = Color(0xffaab9aa);
  static const _radius = BorderRadius.all(Radius.circular(26));

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final scheme = ColorScheme.fromSeed(
      seedColor: _forest,
      primary: _forest,
      surface: const Color(0xfff3f5ef),
    );
    final border = _InsetInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0x8c607569), width: 0.8),
    );
    final theme = base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: scheme.surface,
      textTheme: base.textTheme.apply(
        bodyColor: _forest,
        displayColor: _forest,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0x80f3f5ef),
        foregroundColor: _forest,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 14,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xffe3ebe4),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        border: border,
        enabledBorder: border,
        disabledBorder: border,
        errorBorder: border.copyWith(
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: border.copyWith(
          borderSide: BorderSide(color: scheme.error, width: 1.2),
        ),
        focusedBorder: border.copyWith(
          borderSide: const BorderSide(color: _forest, width: 1.2),
        ),
        labelStyle: const TextStyle(color: _forest),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style:
            FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              backgroundColor: _forest,
              foregroundColor: Colors.white,
              elevation: 4,
              shadowColor: const Color(0x80213c2e),
            ).copyWith(
              backgroundBuilder: (context, states, child) =>
                  states.contains(WidgetState.disabled)
                  ? child ?? const SizedBox.shrink()
                  : DecoratedBox(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xff436b53), Color(0xff203d2e)],
                        ),
                      ),
                      child: child,
                    ),
            ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: _forest,
          backgroundColor: const Color(0xd9f8fbf7),
          side: const BorderSide(color: Color(0xd9ffffff), width: 0.8),
          elevation: 3,
          shadowColor: const Color(0x70213c2e),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        elevation: 3,
        pressElevation: 1,
        shadowColor: const Color(0x6e213c2e),
        backgroundColor: const Color(0xadffffff),
        selectedColor: const Color(0xffd4e6d2),
        secondarySelectedColor: const Color(0xffd4e6d2),
        side: const BorderSide(color: Color(0xbfffffff), width: 0.8),
      ),
      cardTheme: CardThemeData(
        elevation: 3,
        shadowColor: const Color(0x54213c2e),
        color: const Color(0xaff7faf4),
        surfaceTintColor: Colors.transparent,
        margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 3),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xc9ffffff), width: 0.8),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: const Color(0xd9edf2ea),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: _radius,
          side: const BorderSide(color: Color(0xeaffffff), width: 1),
        ),
        elevation: 16,
      ),
      dividerColor: const Color(0xffc9d4c8),
    );
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return _BlurredBackdrop(
      child: SafeArea(
        minimum: const EdgeInsets.fromLTRB(14, 12, 14, 18),
        child: Padding(
          padding: EdgeInsets.only(bottom: keyboard),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560, maxHeight: 860),
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  borderRadius: _radius,
                  boxShadow: [
                    BoxShadow(color: _rim, offset: Offset(0, 5)),
                    BoxShadow(
                      color: Color(0x75142118),
                      offset: Offset(0, 14),
                      blurRadius: 30,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: _radius,
                  child: Container(
                    foregroundDecoration: BoxDecoration(
                      borderRadius: _radius,
                      border: Border.all(
                        color: const Color(0xeaffffff),
                        width: 1,
                      ),
                    ),
                    decoration: const BoxDecoration(
                      borderRadius: _radius,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xfaf6f9f4),
                          Color(0xf5dce8de),
                          Color(0xfae8efe6),
                        ],
                        stops: [0, .46, 1],
                      ),
                    ),
                    child: MediaQuery.removeViewInsets(
                      context: context,
                      removeBottom: true,
                      child: Theme(
                        data: theme,
                        child: _GlassPopupScope(
                          child: Builder(builder: builder),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
