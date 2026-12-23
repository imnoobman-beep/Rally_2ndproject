import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:rally_mobile/services/guest_records.dart';
import 'package:rally_mobile/services/court_tracking.dart';
import 'package:rally_mobile/widgets/guest_history.dart';

void main() {
  test(
    'video survives reopen, removal keeps original, missing video keeps record',
    () async {
      final dir = await Directory.systemTemp.createTemp('guest_video_');
      Hive.init(dir.path);
      var box = await Hive.openLazyBox<String>('clips');
      addTearDown(() async {
        await box.close();
        await dir.delete(recursive: true);
      });
      final clip = await File('${dir.path}/sample.mp4').writeAsBytes([1, 2, 3]);
      final t = CourtTracker(1, nearOnly: true)..add(const [Offset(2, 10)]);
      t.shuttle.courtFiltered = true;
      t.shuttle.add([
        [10, .1, .3, 1],
        [43, .2, .4, 0],
        [76, .3, .4, 0],
        [110, .5, .5, 1],
        [144, .6, .4, 0],
      ]);
      t.attackAttempts[1] = [(ms: 110, distance: .7, speed: .9)];
      expect(await GuestRecords.saveWithVideo(box, t, 250, clip.path), isTrue);
      final key = box.keys.single as String;
      await box.close();
      box = await Hive.openLazyBox<String>('clips');
      final copy = File((await GuestRecords.videoPath(box, key))!);
      expect(await copy.readAsBytes(), [1, 2, 3]);
      final saved = await GuestRecords.read(box, key);
      expect(saved.nearOnly, true);
      expect(saved.attackAttempts[1], [(ms: 110, distance: .7, speed: .9)]);
      expect(saved.shuttle.courtFiltered, isTrue);
      expect(saved.shuttle.encode(), t.shuttle.encode());
      expect(saved.shuttle.trail(9), isEmpty);
      expect(saved.shuttle.trail(80), hasLength(3));
      expect(saved.shuttle.trail(111), [const Offset(.5, .5)]);
      expect(saved.shuttle.trail(240), isEmpty);
      await GuestRecords.remove(box, key);
      expect(await copy.exists(), false);
      expect(await clip.exists(), true);
      expect(
        await GuestRecords.saveWithVideo(box, t, 250, '${clip.path}.missing'),
        false,
      );
      expect(
        await GuestRecords.videoPath(box, box.keys.single as String),
        isNull,
      );
    },
  );
  testWidgets(
    'restores guest history after reopening storage and deletes only selected record',
    (t) async {
      late LazyBox<String> box;
      late Directory dir;
      await t.runAsync(() async {
        dir = await Directory.systemTemp.createTemp('rally_records_');
        Hive.init(dir.path);
        box = await Hive.openLazyBox<String>('test_records');
        final near = CourtTracker(2, nearOnly: true)
          ..add(const [Offset(1, 2), Offset(1, 8), Offset(4, 10)]);
        final nearKey = await GuestRecords.save(box, near, 750, '가까운 쪽');
        final tracker = CourtTracker(2);
        tracker.frames.addAll([
          {1: const Offset(1, 2), 4: const Offset(2, 8)},
          {},
          {4: const Offset(3, 9)},
        ]);
        await GuestRecords.save(box, tracker, 750, '이전 경기');
        final key = await GuestRecords.save(box, tracker, 750, '연습 경기');
        await box.close();
        box = await Hive.openLazyBox<String>('test_records');
        final restored = await GuestRecords.read(box, nearKey);
        expect(restored.nearOnly, true);
        expect(restored.frames, near.frames);
        await box.delete(nearKey);
        final result = await GuestRecords.read(box, key);
        expect(result.nearOnly, false);
        expect(result.perSide, 2);
        expect(result.frames, tracker.frames);
      });
      addTearDown(() async {
        await box.close();
        await dir.delete(recursive: true);
      });
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: GuestHistory(box: box)),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('연습 경기'), findsOneWidget);
      await t.runAsync(() async {
        await t.tap(find.text('연습 경기'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await t.pumpAndSettle();
      expect(find.text('선수별 분석'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('기록 삭제').first);
      await t.pumpAndSettle();
      await t.tap(find.text('취소'));
      await t.pumpAndSettle();
      expect(box.length, 2);
      await t.runAsync(() => t.tap(find.byTooltip('기록 삭제').first));
      await t.pumpAndSettle();
      await t.runAsync(() async {
        final deleted = box.watch().firstWhere((e) => e.deleted);
        await t.tap(find.text('삭제'));
        await deleted.timeout(const Duration(seconds: 3));
      });
      await t.pumpAndSettle();
      expect(find.text('연습 경기'), findsNothing);
      expect(find.text('이전 경기'), findsOneWidget);
      await t.runAsync(() async {
        final track = CourtTracker(1, nearOnly: true)
          ..add(const [Offset(2, 10)]);
        await GuestRecords.save(box, track, 250, '새로 완료된 경기');
      });
      await t.pumpAndSettle();
      expect(find.text('새로 완료된 경기'), findsOneWidget);
    },
  );
}
