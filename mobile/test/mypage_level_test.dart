import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/screens/mypage_tab.dart';
import 'package:rally_mobile/services/auth_service.dart';
import 'package:rally_mobile/services/mypage_store.dart';
import 'package:rally_mobile/services/session_client.dart';

void main() {
  testWidgets('소셜 회원도 급수와 시작 연도를 회원 정보에 저장한다', (t) async {
    final thisYear = DateTime.now().year;
    Map<String, Object?> level = {
      'localGrade': 'C',
      'nationalGrade': null,
      'playingSince': null,
    };
    final writes = <Object?>[];
    // 앱 전체가 함께 쓰는 연결을 처음 만들 때 가짜 서버로 바꿉니다.
    http.runWithClient(
      () => sessionClient,
      () => MockClient((request) async {
        expect(request.url.path, endsWith('/groups/mine/level'));
        if (request.method == 'PUT') {
          level = jsonDecode(request.body) as Map<String, Object?>;
          writes.add(level);
        }
        return http.Response.bytes(utf8.encode(jsonEncode(level)), 200);
      }),
    );
    AuthService.currentUser = {
      'id': 'kakao_1',
      'name': '회원',
      'provider': 'KAKAO',
    };
    late Directory folder;
    await t.runAsync(() async {
      folder = await Directory.systemTemp.createTemp('rally-level-test-');
    });
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => folder.path,
    );
    // 저장 파일은 실제 비동기 환경에서 미리 열어 둡니다.
    await t.runAsync(() => openMyPageStore('kakao_1'));

    Future<void> until(Finder finder) async {
      for (var i = 0; i < 40 && finder.evaluate().isEmpty; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(finder, findsWidgets);
    }

    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: MyPageTab())),
      ),
    );
    await until(find.text('지역 급수 (구) · C'));
    await t.tap(find.text('프로필 관리'));
    await until(find.text('배드민턴 시작 연도 (모임에 구력으로 표시)'));
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('배드민턴 시작 연도 (모임에 구력으로 표시)'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('${thisYear - 1}').last);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.scrollUntilVisible(
      find.text('저장하기'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    // 파일 저장이 실제로 끝나도록 버튼도 실제 비동기 환경에서 누릅니다.
    await t.runAsync(() => t.tap(find.text('저장하기')));
    await until(find.text('내 사진과 영상'));
    expect(writes, [
      {'localGrade': 'C', 'nationalGrade': null, 'playingSince': thisYear - 1},
    ]);

    await t.pumpWidget(const SizedBox());
    AuthService.currentUser = null;
    await t.runAsync(() async {
      await Hive.close();
      await folder.delete(recursive: true);
    });
  });
}
