import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/screens/match_tab.dart';
import 'package:rally_mobile/services/match_api.dart';

void main() {
  Future<void> open(WidgetTester t) async {
    t.view.physicalSize = const Size(375, 812);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: MatchTab(currentUserId: 'me')),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('blank or rejected registration explains itself in the sheet', (
    t,
  ) async {
    var posts = 0;
    final client = MockClient((request) async {
      if (request.method == 'POST') {
        posts++;
        return http.Response('{}', 500);
      }
      if (request.url.path.endsWith('/places')) {
        return http.Response(
          '[{"place_name":"Gym","address_name":"Seoul","venue_type":"체육관"}]',
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response('[]', 200);
    });
    MatchApi.testClient = client;
    addTearDown(() => MatchApi.testClient = null);
    await http.runWithClient(() async {
      await open(t);
      expect(find.text('아직 등록하거나 참가한 경기가 없어요.'), findsOneWidget);
      await t.tap(find.text('새 경기 등록'));
      await t.pumpAndSettle();
      await t.tap(find.text('경기 등록하기'));
      await t.pumpAndSettle();
      expect(find.text('경기 제목을 입력하고 장소를 골라 주세요.'), findsOneWidget);
      expect(posts, 0);

      await t.enterText(find.byType(TextField).first, 'Doubles');
      await t.tap(find.text('경기 등록하기'));
      await t.pumpAndSettle();
      expect(find.text('장소를 검색한 뒤 목록에서 골라 주세요.'), findsOneWidget);

      await t.ensureVisible(find.text('검색'));
      await t.tap(find.text('검색'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Gym (체육관)'));
      await t.tap(find.text('Gym (체육관)'));
      await t.pumpAndSettle();
      await t.tap(find.text('경기 등록하기'));
      await t.pumpAndSettle();
      expect(posts, 1);
      expect(find.textContaining('경기를 등록하지 못했어요.'), findsOneWidget);
      expect(find.byType(BottomSheet), findsOneWidget);
    }, () => client);
  });

  testWidgets('a failed list is not shown as an empty list', (t) async {
    final client = MockClient((_) async => http.Response('{}', 500));
    MatchApi.testClient = client;
    addTearDown(() => MatchApi.testClient = null);
    await http.runWithClient(() async {
      await open(t);
      expect(find.textContaining('경기 목록을 불러오지 못했어요.'), findsOneWidget);
      expect(find.text('다시 불러오기'), findsOneWidget);
      expect(find.text('아직 등록하거나 참가한 경기가 없어요.'), findsNothing);
    }, () => client);
  });
}
