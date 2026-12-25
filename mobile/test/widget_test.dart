import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/main.dart';
import 'package:rally_mobile/screens/mypage_tab.dart' show MyPageTab;
import 'package:rally_mobile/theme.dart';

void main() {
  testWidgets('RALLY opens every tab from its bottom bar', (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: rallyTheme, home: const RallyScreen()),
    );
    expect(find.text('지금 모집 중'), findsOneWidget);
    for (final entry in {
      '경기': find.text('새 경기 등록'),
      '영상분석': find.text('경기 영상 분석'),
      '모임': find.text('MY 동호회'),
      '마이페이지': find.byType(MyPageTab),
      '홈': find.text('지금 모집 중'),
    }.entries) {
      await tester.tap(find.text(entry.key).last);
      // 마이페이지는 저장소를 읽는 동안 진행 표시가 계속 돌아 settle 대신 시간을 넘깁니다.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(entry.value, findsOneWidget);
      if (entry.key == '모임') {
        expect(find.text('파트너 찾기'), findsOneWidget);
      } else {
        expect(find.text('내 모임 활동'), findsNothing);
        expect(find.text('파트너 찾기'), findsNothing);
      }
      expect(tester.takeException(), isNull);
    }
  });
}
