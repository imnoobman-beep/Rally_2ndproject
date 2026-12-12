import 'package:flutter_test/flutter_test.dart';
import 'package:rally_mobile/main.dart';

void main() {
  testWidgets('RALLY opens every tab from its bottom bar', (tester) async {
    await tester.pumpWidget(const MyApp());
    expect(find.text('내 경기, 다시보기'), findsOneWidget);
    for (final entry in {
      '경기': '새 경기 등록',
      '영상분석': '경기 영상 분석',
      '모임': '파트너 모집',
      '마이페이지': '내 기록',
      '홈': '내 경기, 다시보기',
    }.entries) {
      await tester.tap(find.text(entry.key).last);
      await tester.pumpAndSettle();
      expect(find.text(entry.value), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
