import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/screens/group_tab.dart';
import 'package:rally_mobile/screens/group_widgets.dart';
import 'package:rally_mobile/services/recruitment_api.dart';

void main() {
  test('날짜와 시각을 한국어로 표시한다', () {
    final year = DateTime.now().year;
    expect(groupDay(DateTime(2099, 1, 2)), '2099년 1월 2일 (금)');
    expect(groupDay(DateTime(year, 3, 4)), startsWith('3월 4일 ('));
    expect(groupTime(DateTime(2099, 1, 2)), '오전 12:00');
    expect(groupTime(DateTime(2099, 1, 2, 12, 5)), '오후 12:05');
    expect(groupTime(DateTime(2099, 1, 2, 19)), '오후 7:00');
  });

  testWidgets('신청할 수 있는 모집을 먼저 보여준다', (t) async {
    Map<String, Object?> post(int id, String title, String day, String state) =>
        {
          'id': id,
          'title': title,
          'type': 'PICKUP',
          'startsAt': '2099-01-${day}T10:00:00Z',
          'location': '시민체육관',
          'capacity': 4,
          'description': '',
          'author': '스매시',
          'state': state,
        };
    final client = MockClient(
      (request) async => http.Response.bytes(
        utf8.encode(
          jsonEncode(
            request.url.path.endsWith('/recruitments')
                ? [
                    post(1, '마감 글', '02', 'CLOSED'),
                    post(2, '늦은 글', '09', 'OPEN'),
                    post(3, '빠른 글', '05', 'OPEN'),
                  ]
                : [],
          ),
        ),
        200,
      ),
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: GroupTab(
              api: RecruitmentApi(
                client: client,
                baseUrl: 'http://rally.test/api',
              ),
              forest: Colors.black,
              sand: Colors.white,
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('모집'));
    await t.pumpAndSettle();
    double top(String title) => t.getTopLeft(find.text(title)).dy;
    expect(top('빠른 글'), lessThan(top('늦은 글')));
    expect(top('늦은 글'), lessThan(top('마감 글')));
  });
}
