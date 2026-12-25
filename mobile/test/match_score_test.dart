import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/screens/match_tab.dart';
import 'package:rally_mobile/services/match_score.dart';
import 'package:rally_mobile/widgets/home_news.dart';

http.Response _json(Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  test('score counts points, sets and corrections like the board', () {
    var score = const MatchScore(left: 20, right: 19);
    expect(score.add(left: 1).setWon, isTrue);
    expect(const MatchScore(left: 21, right: 20).setWon, isFalse);
    expect(const MatchScore(left: 30, right: 29).setWon, isTrue);
    expect(const MatchScore().add(left: -1).left, 0);
    score = score.add(left: 1).endSet();
    expect((score.left, score.right, score.setText), (0, 0, '21:19'));
    score = score.add(right: 21).endSet();
    expect((score.leftSets, score.rightSets, score.winner), (1, 1, 0));
    expect(score.changeSet(1, (21, 10)).winner, 1);
    expect(score.changeSet(0, null).setText, '0:21');
    // 한 세트만 했으면 점수를 그대로 두고, 여러 세트면 마지막 세트를 합칩니다.
    expect(const MatchScore(left: 21, right: 9).finish().summary, '21 : 9');
    expect(score.add(left: 21).finish().summary, '2 : 1');
    expect(
      MatchScore.fromMatch({'setScores': '21:15,18:21', 'myScore': 3}).sets,
      [(21, 15), (18, 21)],
    );
  });

  test('singles opponent sees the result from their own side', () {
    final singles = {
      'matchType': '단식',
      'hostId': 'a',
      'joined': true,
      'participantCount': 2,
    };
    expect(matchSideLabels(singles, 'a'), ('나', '상대'));
    expect(matchSideLabels(singles, 'b'), ('상대', '나'));
    final doubles = {...singles, 'matchType': '복식', 'participantCount': 4};
    expect(matchSideLabels(doubles, 'b'), ('등록자 팀', '상대 팀'));
    expect(matchViewerSide(doubles, 'b'), 0);
  });

  testWidgets('a joined player scores, finishes, corrects and writes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
    addTearDown(tester.view.reset);
    final match = <String, dynamic>{
      'id': 7,
      'title': '저녁 복식',
      'matchDate': '2999-01-01 19:00 ~ 21:00',
      'matchType': '복식',
      'hostId': 'host',
      'joined': true,
      'participantCount': 4,
      'status': 'SCHEDULED',
      'myScore': 0,
      'opponentScore': 0,
      'setScores': '',
      'scoreVersion': 0,
    };
    final saved = <String, Map>{};
    var fail = false;
    final client = MockClient((request) async {
      final path = request.url.path;
      if (request.method == 'PUT') {
        if (fail) return http.Response('', 500);
        final body = jsonDecode(request.body) as Map;
        saved[path.split('/').last] = body;
        if (path.endsWith('/result')) {
          if (body['version'] != match['scoreVersion']) {
            return http.Response('', 409);
          }
          match
            ..['myScore'] = body['myScore']
            ..['opponentScore'] = body['opponentScore']
            ..['setScores'] = body['setScores']
            ..['scoreVersion'] = (match['scoreVersion'] as int) + 1;
          if (body['finish'] == true) match['status'] = 'COMPLETED';
          return _json({'ok': true, 'version': match['scoreVersion']});
        }
        return _json({'ok': true});
      }
      if (path.endsWith('/matches')) return _json([match]);
      if (path.endsWith('/activities')) {
        return _json([
          {'matchId': 7, 'mine': false, 'authorName': '친구', 'content': '재밌었다'},
        ]);
      }
      return _json([]);
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: MatchTab(currentUserId: 'me')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap(find.text('경기 참가'));
      expect(find.text('활동 쓰기'), findsNothing);
      await tap(find.text('점수판'));
      final left = find.byKey(const ValueKey('score-left'));
      for (var i = 0; i < 3; i++) {
        await tap(left);
      }
      await tap(find.byKey(const ValueKey('score-right')));
      await tap(find.byKey(const ValueKey('minus-left')));

      // 실패한 저장은 성공처럼 보이지 않고 점수도 남아 있습니다.
      fail = true;
      await tap(find.text('지금 점수 저장 (경기 계속)'));
      expect(find.textContaining('저장하지 못했어요'), findsOneWidget);
      fail = false;
      await tap(find.text('지금 점수 저장 (경기 계속)'));
      expect(saved['result'], {
        'myScore': 2,
        'opponentScore': 1,
        'setScores': '',
        'version': 0,
        'finish': false,
      });

      // 다른 참여자가 먼저 저장하면 덮어쓰지 않고 물어봅니다.
      match['scoreVersion'] = 5;
      match['myScore'] = 20;
      await tap(left);
      await tap(find.text('지금 점수 저장 (경기 계속)'));
      expect(find.text('다른 참여자가 먼저 점수를 저장했어요'), findsOneWidget);
      await tap(find.text('저장된 점수 불러오기'));
      await tap(left);
      await tap(find.text('점수 저장하고 경기 완료'));
      expect(saved['result']!['myScore'], 21);
      expect(saved['result']!['finish'], isTrue);

      expect(find.text('저녁 복식  (21 : 1)'), findsOneWidget);
      await tap(find.text('점수 수정'));
      await tap(find.byKey(const ValueKey('minus-left')));
      await tap(find.text('수정한 점수 저장'));
      expect(find.text('저녁 복식  (20 : 1)'), findsOneWidget);

      await tap(find.text('활동 쓰기'));
      expect(find.text('재밌었다'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '잘 쳤다');
      await tap(find.text('저장하기'));
      expect(saved['activities'], {'content': '잘 쳤다'});
      await tap(find.text('자기 리뷰'));
      await tester.enterText(find.byType(TextField).last, '수비 연습');
      await tap(find.byTooltip('4점'));
      await tap(find.text('저장하기'));
      expect(saved['self-review'], {'rating': 4, 'content': '수비 연습'});

      await tap(find.text('저녁 복식  (20 : 1)'));
      expect(find.text('점수 수정하기'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  for (final width in [320.0, 412.0]) {
    testWidgets('news cards are half as tall as wide at $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 780);
      addTearDown(tester.view.reset);
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            const MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  padding: EdgeInsets.all(18),
                  child: HomeNews(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final size = tester.getSize(find.byType(AspectRatio).first);
          expect(size.height, closeTo(size.width / 2, .1));
          expect(tester.takeException(), isNull);
        },
        () => MockClient(
          (_) async => _json([
            {
              'title': '아주 긴 배드민턴 대회 소식 제목이 두 줄을 넘어가도 카드 안에 잘 들어가는지 확인합니다',
              'category': '대회',
            },
          ]),
        ),
      );
    });
  }
}
