import 'dart:io';

import 'package:rally_mobile/widgets/guest_history.dart';

import 'package:rally_mobile/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:rally_mobile/services/guest_records.dart';
import 'package:rally_mobile/services/court_tracking.dart';
import 'package:rally_mobile/widgets/player_report_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('singles selects only near player', () {
    final single = CourtTracker(1)..add([const Offset(1, 1)]);
    expect(single.myPlayer, isNull);
    single.add([const Offset(1, 8)]);
    expect(single.myPlayer, 2);
    expect(
      (CourtTracker(1, nearOnly: true)..add([const Offset(1, 8)])).myPlayer,
      1,
    );
  });
  test(
    'record specific selection survives reopening, switching and clearing',
    () async {
      final dir = await Directory.systemTemp.createTemp('rally_me_');
      Hive.init(dir.path);
      var b = await Hive.openLazyBox<String>('mine');
      addTearDown(() async {
        await b.close();
        await dir.delete(recursive: true);
      });
      final t = CourtTracker(2, nearOnly: true)
        ..add([const Offset(1, 8), const Offset(4, 9)]);
      final old = await GuestRecords.save(b, t, 250, 'legacy');
      final legacy = await GuestRecords.read(b, old);
      await legacy.choosePlayer(1);
      final key = await GuestRecords.save(b, t, 250, 'new');
      await t.choosePlayer(2);
      await b.close();
      b = await Hive.openLazyBox<String>('mine');
      final saved = await GuestRecords.read(b, key);
      expect(saved.myPlayer, 2);
      expect(await GuestRecords.mine(b, 'guest'), {old: 1, key: 2});
      AuthService.currentUser = {'id': 'other'};
      try {
        expect(await GuestRecords.mine(b, GuestRecords.owner), isEmpty);
        final other = await GuestRecords.read(b, key);
        expect(other.myPlayer, isNull);
        await other.choosePlayer(1);
      } finally {
        AuthService.currentUser = null;
      }
      await saved.choosePlayer(1);
      expect((await GuestRecords.read(b, key)).myPlayer, 1);
      await saved.choosePlayer(null);
      expect((await GuestRecords.read(b, key)).myPlayer, isNull);
      expect((await GuestRecords.read(b, old)).myPlayer, 1);
      expect(await GuestRecords.mine(b, 'guest'), {old: 1});
      expect(await GuestRecords.mine(b, 'member:other'), {key: 1});
      expect(b.length, 2);
    },
  );
  testWidgets('browsing partner does not change my player', (tester) async {
    final t = CourtTracker(2, nearOnly: true)
      ..add([const Offset(1, 8), const Offset(4, 9)]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: PlayerReportCard(tracker: t)),
        ),
      ),
    );
    await tester.tap(find.text('P2 나로 지정'));
    await tester.pumpAndSettle();
    expect(t.myPlayer, 2);
    await tester.tap(find.text('P1'));
    await tester.pumpAndSettle();
    expect(t.myPlayer, 2);
    await tester.tap(find.text('본인 지정 해제'));
    await tester.pumpAndSettle();
    expect(t.myPlayer, isNull);
  });

  testWidgets('my page shows singles and only selected doubles', (
    tester,
  ) async {
    final box = _ListBox();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: GuestHistory(box: box, mineOnly: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('single match'), findsOneWidget);
    expect(find.text('selected match'), findsOneWidget);
    expect(find.text('P2 · 나'), findsOneWidget);
    expect(find.text('unselected'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _ListBox extends Fake implements LazyBox<String> {
  final records = <String, String>{
    '[1234,1,250,"c2luZ2xlIG1hdGNo","near"]': '{"players":{"guest":1}}',
    '[1235,2,250,"c2VsZWN0ZWQgbWF0Y2g=","near"]': '{"players":{"guest":2}}',
    '[1236,2,250,"dW5zZWxlY3RlZA==","near"]': '{"players":{"member:X":1}}',
  };
  @override
  Iterable<String> get keys => records.keys;
  @override
  Future<String?> get(dynamic key, {String? defaultValue}) async =>
      records[key];
  @override
  Stream<BoxEvent> watch({dynamic key}) => const Stream.empty();
}
