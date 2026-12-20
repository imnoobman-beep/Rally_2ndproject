import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/services/local_coach.dart';
import 'package:rally_mobile/services/movement_coach.dart';
import 'package:rally_mobile/services/court_tracking.dart';
import 'package:rally_mobile/services/player_report.dart';
import 'package:rally_mobile/widgets/coach_panel.dart';

void main() {
  final t = CourtTracker(2, nearOnly: true);
  for (int i = 0; i < 30; i++) {
    t.frames.add({1: const Offset(1, 8), 2: const Offset(2, 8)});
  }
  final m = MovementCoach(t, PlayerReport(t, 1));
  test('select a drill and reject unsupported claims', () {
    expect(LocalCoach.prompt(m), contains('가운데 공'));
    expect(LocalCoach.accept('승률이 90%입니다.'), false);
    expect(LocalCoach.accept('<think>'), false);
    expect(LocalCoach.accept('관찰: 전위에 자주 머물렀어요.'), false);
    expect(LocalCoach.accept('파트너와 함께 옆으로 이동하세요.'), true);
  });
  testWidgets('generate offline, or decline the optional download', (
    tester,
  ) async {
    const answer = '파트너와 함께 옆으로 이동하세요.';
    var status = 'download';
    var count = 0;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(LocalCoach.channel, (call) async {
      if (call.method == 'status') return status;
      count++;
      expect(call.arguments['install'], false);
      return answer;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(LocalCoach.channel, null),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: CoachPanel(coach: m)),
      ),
    );
    await tester.tap(find.text('AI 코치에게 연습 방법 받기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(count, 0);
    status = 'ready';
    await tester.tap(find.text('AI 코치에게 연습 방법 받기'));
    await tester.pumpAndSettle();
    expect(count, 1);
    expect(find.text(answer), findsOneWidget);
  });
}
