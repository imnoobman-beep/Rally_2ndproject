import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/screens/analysis_tab.dart';
import 'package:rally_mobile/widgets/guest_history.dart';
import 'package:rally_mobile/widgets/background_status.dart';

void main() {
  testWidgets('Android members default to the existing on-device analysis', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await t.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: AnalysisTab(
            forest: Colors.green,
            lime: Colors.lime,
            sand: Colors.white,
          ),
        ),
      ),
    ));

    final local = t.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, '휴대폰 분석'),
    );
    expect(local.selected, isTrue);
    expect(find.text('서버 분석'), findsOneWidget);
    expect(find.text('영상 선택'), findsOneWidget);
    expect(find.byType(GuestHistory), findsOneWidget);
    expect(find.byType(BackgroundStatus), findsOneWidget);
    expect(find.text('이 기기의 분석 기록'), findsOneWidget);
    expect(find.text('최근 분석'), findsNothing);
  });
}
