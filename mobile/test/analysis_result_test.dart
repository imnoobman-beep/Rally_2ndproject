import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rally_mobile/services/result_source.dart';
import 'package:rally_mobile/screens/analysis_result_screen.dart';

class FakeResults implements ResultSource {
  int calls = 0;
  @override
  Future<Report> load(String id) async {
    if (++calls == 1) throw const ResultIssue('연결 오류');
    return {
      'statistics': {
        'durationSeconds': 10,
        'players': {
          'near': {'totalDistance': 15},
          'far': {'totalDistance': 22},
        },
      },
    };
  }
}

void main() {
  testWidgets('retry and switch players on narrow display', (tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: AnalysisResultScreen(
          videoId: 'test',
          title: '경기',
          forest: Colors.green,
          lime: Colors.lime,
          sand: Colors.grey,
          source: FakeResults(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(find.text('15.0 m'), findsOneWidget);
    await tester.tap(find.text('먼 쪽'));
    await tester.pumpAndSettle();
    expect(find.text('22.0 m'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
