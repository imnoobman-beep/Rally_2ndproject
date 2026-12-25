import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/screens/group_tab.dart';
import 'package:rally_mobile/services/recruitment_api.dart';

void main() {
  testWidgets('화면 스크롤 위치를 기억하는 앱에서도 모집 메뉴가 열린다', (t) async {
    final api = RecruitmentApi(
      client: MockClient((_) async => http.Response('[]', 200)),
      baseUrl: 'http://rally.test/api',
    );
    // main.dart의 탭 화면과 같은 구조입니다.
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            key: const PageStorageKey('rally-scroll-2'),
            primary: false,
            children: [
              GroupTab(api: api, forest: Colors.black, sand: Colors.white),
              const SizedBox(height: 600),
            ],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    // 스크롤하면 바깥 목록이 위치(숫자)를 저장합니다.
    await t.drag(find.byType(ListView), const Offset(0, -25));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('모집'));
    await t.pumpAndSettle();
    await t.tap(find.text('모집'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.tap(find.text('일정 및 참가비 필터'));
    await t.pumpAndSettle();
    expect(find.text('활동 날짜 선택'), findsOneWidget);
    await t.tap(find.text('동호회 찾기'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('모집'));
    await t.pumpAndSettle();
    await t.tap(find.text('모집'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
}
