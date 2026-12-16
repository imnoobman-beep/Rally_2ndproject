import 'package:flutter_test/flutter_test.dart';
import 'package:rally_mobile/main.dart';
import 'package:rally_mobile/screens/group_my_activity.dart';

void main() {
  testWidgets('RALLY opens every tab from its bottom bar', (tester) async {
    await tester.pumpWidget(const MyApp());
    expect(find.text('내 경기, 다시보기'), findsOneWidget);
    for (final entry in {
      '경기': '새 경기 등록',
      '영상분석': '경기 영상 분석',
      '모임': 'MY 동호회',
      '마이페이지': '내 기록',
      '홈': '내 경기, 다시보기',
    }.entries) {
      await tester.tap(find.text(entry.key).last);
      await tester.pumpAndSettle();
      expect(find.text(entry.value), findsOneWidget);
      if (entry.key == '모임') {
        expect(find.text('파트너 찾기'), findsOneWidget);
        expect(find.text('교류전·리그'), findsOneWidget);
        await tester.tap(find.text('내 모임 활동'));
        await tester.pumpAndSettle();
        expect(find.byType(GroupMyActivity), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
      } else {
        expect(find.text('내 모임 활동'), findsNothing);
        expect(find.text('파트너 찾기'), findsNothing);
        expect(find.text('교류전·리그'), findsNothing);
      }
      expect(tester.takeException(), isNull);
    }
  });
}
