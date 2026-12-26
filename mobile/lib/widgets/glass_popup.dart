import 'dart:ui' show ImageFilter;

import '../design/rally_theme.dart';
import '../theme/app_text.dart';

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
  return _RallySheetRoute<T>(
    builder: (_) => _RallySheet(builder: builder),
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    isDismissible: false,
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
  child: Text(label, style: AppText.item.copyWith(color: RallyDesign.green)),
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
  if (!isInGlassPopup(context)) {
    return showDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      builder: builder,
    );
  }
  return Navigator.of(context, rootNavigator: true).push<T>(
    _RallySheetRoute<T>(
      builder: (_) => _RallySheet(builder: builder),
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      isDismissible: barrierDismissible,
    ),
  );
}

class _RallySheetRoute<T> extends ModalBottomSheetRoute<T> {
  _RallySheetRoute({
    required super.builder,
    required super.barrierLabel,
    required super.isDismissible,
  }) : super(
         isScrollControlled: true,
         useSafeArea: true,
         enableDrag: false,
         showDragHandle: false,
         constraints: const BoxConstraints(maxWidth: 560),
         backgroundColor: RallyDesign.background,
         modalBarrierColor: const Color(0x5508120d),
         shape: const RoundedRectangleBorder(
           borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
         ),
         clipBehavior: Clip.antiAlias,
       );

  @override
  Widget buildModalBarrier() =>
      _BlurredBackdrop(child: super.buildModalBarrier());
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
          colors: [Color(0x0092d4ae), Color(0x2592d4ae)],
        ).createShader(bottom),
    );
    canvas.restore();
  }
}

class _RallySheet extends StatelessWidget {
  const _RallySheet({required this.builder});

  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final base = RallyDesign.theme();
    const border = _InsetInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(12)),
      borderSide: BorderSide(color: RallyDesign.stroke),
    );
    final theme = base.copyWith(
      appBarTheme: base.appBarTheme.copyWith(
        backgroundColor: RallyDesign.background,
        foregroundColor: RallyDesign.green,
        scrolledUnderElevation: 0,
      ),
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: const BorderSide(color: RallyDesign.lime),
        ),
      ),
      dialogTheme: base.dialogTheme.copyWith(
        alignment: Alignment.bottomCenter,
        insetPadding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 560),
        backgroundColor: RallyDesign.background,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(),
      ),
    );
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: MediaQuery.removeViewInsets(
        context: context,
        removeBottom: true,
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .92,
            ),
            child: Theme(
              data: theme,
              child: _GlassPopupScope(child: Builder(builder: builder)),
            ),
          ),
        ),
      ),
    );
  }
}
