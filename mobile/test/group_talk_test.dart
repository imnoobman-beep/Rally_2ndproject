import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/screens/club_detail.dart';
import 'package:rally_mobile/screens/group_tab.dart';
import 'package:rally_mobile/screens/recruitment_activity.dart';
import 'package:rally_mobile/screens/recruitment_talk_screen.dart';
import 'package:rally_mobile/services/recruitment_api.dart';
import 'package:rally_mobile/services/recruitment_talk_api.dart';

http.Response _json(Object value, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(value)), status);

RecruitmentApi _api(MockClientHandler handler) => RecruitmentApi(
  client: MockClient(handler),
  baseUrl: 'http://rally.test/api',
);

Map<String, Object?> _message(int id, String body, {bool mine = false}) => {
  'id': id,
  'author': mine ? '내 닉네임' : '주최자',
  'body': body,
  'createdAt': '2099-01-02T03:00:00Z',
  'mine': mine,
};

Map<String, Object?> _activity({
  bool owner = false,
  String? status,
  bool canTalk = false,
  List<Object> applicants = const [],
}) => {
  'post': {
    'id': 1,
    'title': '토요일 번개',
    'type': 'PICKUP',
    'startsAt': '2099-12-12T10:00:00Z',
    'location': '체육관',
    'capacity': 4,
    'description': '',
  },
  'owner': owner,
  'open': true,
  'remaining': 3,
  'myStatus': status,
  'canApply': !owner && status == null,
  'canCancel': status != null,
  'canTalk': canTalk,
  'applicants': applicants,
};

void main() {
  testWidgets('신청 메시지를 함께 보내고 확정 전에는 대화가 보이지 않는다', (t) async {
    Object? sent;
    final api = _api((request) async {
      if (request.url.path.contains('favorites')) {
        return _json({'signedIn': true, 'saved': false});
      }
      if (request.method == 'POST') {
        sent = jsonDecode(request.body);
        return _json(_activity(status: 'PENDING'));
      }
      return _json(_activity());
    });
    await t.pumpWidget(
      MaterialApp(home: RecruitmentActivityScreen(api: api, id: 1)),
    );
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), ' 구력 2년이에요 ');
    await t.tap(find.text('참가 신청'));
    await t.pumpAndSettle();
    expect(sent, {'message': '구력 2년이에요'});
    expect(find.text('승인 대기'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('확정자 대화'), findsNothing);
  });

  testWidgets('작성자는 신청 메시지를 보고 확정자 대화를 연다', (t) async {
    final api = _api((request) async {
      if (request.url.path.contains('favorites')) {
        return _json({'signedIn': true, 'saved': false});
      }
      if (request.url.path.endsWith('/talk')) {
        return _json({
          'participants': ['주최자', '하나'],
          'messages': [],
          'canWrite': true,
        });
      }
      return _json(
        _activity(
          owner: true,
          canTalk: true,
          applicants: [
            {'id': 3, 'name': '하나', 'status': 'APPROVED', 'message': '잘 부탁드려요'},
            {'id': 4, 'name': '둘', 'status': 'PENDING', 'message': null},
          ],
        ),
      );
    });
    await t.pumpWidget(
      MaterialApp(home: RecruitmentActivityScreen(api: api, id: 1)),
    );
    await t.pumpAndSettle();
    expect(find.text('참가 확정\n잘 부탁드려요'), findsOneWidget);
    expect(find.text('승인 대기'), findsOneWidget);
    await t.tap(find.text('확정자 대화'));
    await t.pumpAndSettle();
    expect(find.text('참가자 · 주최자, 하나'), findsOneWidget);
    expect(find.textContaining('아직 대화가 없습니다'), findsOneWidget);
  });

  testWidgets('대화를 보내고 지우며 새 메시지를 자동으로 받는다', (t) async {
    final messages = [_message(1, '정문에서 만나요')];
    var status = 200;
    final api = _api((request) async {
      if (status != 200) return _json({'message': '확정된 참가자만'}, status);
      if (request.method == 'POST') {
        final body = (jsonDecode(request.body) as Map)['body'] as String;
        messages.add(_message(messages.length + 1, body, mine: true));
      }
      if (request.method == 'DELETE') {
        final id = int.parse(request.url.pathSegments.last);
        messages.removeWhere((message) => message['id'] == id);
      }
      return _json({
        'participants': ['주최자', '내 닉네임'],
        'messages': messages,
        'canWrite': true,
      });
    });
    await t.pumpWidget(
      MaterialApp(
        home: RecruitmentTalkScreen(
          api: RecruitmentTalkApi(api.transport, 1),
          title: '토요일 번개',
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byTooltip('메시지 삭제'), findsNothing);
    await t.enterText(find.byType(TextField), '네, 알겠어요');
    await t.tap(find.byTooltip('보내기'));
    await t.pumpAndSettle();
    expect(find.text('네, 알겠어요'), findsOneWidget);
    expect(find.textContaining('나 · 2099년'), findsOneWidget);
    await t.tap(find.byTooltip('메시지 삭제'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, '삭제'));
    await t.pumpAndSettle();
    expect(find.text('네, 알겠어요'), findsNothing);

    messages.add(_message(9, '조금 늦어요'));
    await t.pump(const Duration(seconds: 10));
    await t.pumpAndSettle();
    expect(find.text('조금 늦어요'), findsOneWidget);

    status = 503;
    await t.pump(const Duration(seconds: 10));
    await t.pumpAndSettle();
    expect(find.text('조금 늦어요'), findsOneWidget);

    status = 403;
    await t.pump(const Duration(seconds: 10));
    await t.pumpAndSettle();
    expect(find.text('조금 늦어요'), findsNothing);
    expect(find.text('확정된 참가자만'), findsOneWidget);
  });

  testWidgets('이전 대화를 불러온 뒤 새로 확인해도 유지한다', (t) async {
    final all = [for (var id = 1; id <= 60; id++) _message(id, '메시지 $id')];
    final api = _api((request) async {
      final before = int.tryParse(request.url.queryParameters['before'] ?? '');
      final rows = all
          .where((m) => before == null || (m['id'] as int) < before)
          .toList();
      return _json({
        'participants': ['주최자'],
        'messages': rows.skip(rows.length > 50 ? rows.length - 50 : 0).toList(),
        'canWrite': false,
      });
    });
    await t.pumpWidget(
      MaterialApp(
        home: RecruitmentTalkScreen(
          api: RecruitmentTalkApi(api.transport, 1),
          title: '토요일 번개',
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('메시지 60'), findsOneWidget);
    expect(find.byTooltip('보내기'), findsNothing);
    final list = find.byType(Scrollable).first;
    await t.scrollUntilVisible(find.text('이전 대화 더 보기'), 400, scrollable: list);
    await t.tap(find.text('이전 대화 더 보기'));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 10));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('메시지 1'), 400, scrollable: list);
    expect(find.text('이전 대화 더 보기'), findsNothing);
  });

  testWidgets('알림 버튼에 안 읽은 개수를 표시하고 돌아오면 갱신한다', (t) async {
    var unread = 3;
    final api = _api((request) async {
      final path = request.url.path;
      if (path.endsWith('/alerts/unread')) return _json({'count': unread});
      return _json([]);
    });
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: GroupTab(api: api, forest: Colors.black, sand: Colors.white),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('3'), findsOneWidget);
    await t.tap(find.text('알림'));
    await t.pumpAndSettle();
    unread = 0;
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('3'), findsNothing);
    expect(find.text('0'), findsNothing);
  });

  testWidgets('동호회 가입 신청에도 메시지를 남긴다', (t) async {
    Object? sent;
    var membership = 'NONE';
    final api = _api((request) async {
      final path = request.url.path;
      if (path.contains('favorites')) {
        return _json({'signedIn': true, 'saved': false});
      }
      if (request.method == 'POST') {
        sent = jsonDecode(request.body);
        membership = 'PENDING';
      }
      if (path.endsWith('/clubs/1')) {
        return _json({
          'club': {
            'id': 1,
            'name': '랠리',
            'region': '서울',
            'venue': '체육관',
            'schedule': '토요일',
            'description': '',
          },
          'manager': false,
          'recruitments': [],
        });
      }
      return _json({
        'signedIn': true,
        'membership': membership,
        'requests': [],
        'notices': [],
        'events': [],
        'members': [],
      });
    });
    await t.pumpWidget(
      MaterialApp(home: ClubDetailScreen(id: 1, recruitmentApi: api)),
    );
    await t.pumpAndSettle();
    await t.ensureVisible(find.byType(TextField));
    await t.enterText(find.byType(TextField), '주말에 가능해요');
    await t.ensureVisible(find.text('가입 신청'));
    await t.pumpAndSettle();
    await t.tap(find.text('가입 신청'));
    await t.pumpAndSettle();
    expect(sent, {'message': '주말에 가능해요'});
    expect(find.text('가입 신청 취소'), findsOneWidget);
  });
}
