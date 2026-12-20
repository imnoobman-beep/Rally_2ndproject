import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:video_player/video_player.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rally_mobile/services/court_tracking.dart';
import 'package:rally_mobile/services/guest_records.dart';
import 'package:rally_mobile/services/player_report.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final status = ValueNotifier('Preparing local check');
  runApp(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: ValueListenableBuilder<String>(
          valueListenable: status,
          builder: (_, s, child) => Text(s),
        ),
      ),
    ),
  );
  final dir = (await getTemporaryDirectory()).path;
  final cases =
      jsonDecode(await File('$dir/rally_case6.json').readAsString()) as List;
  Hive.init(dir);
  const name = 'rally_case6_test';
  for (int i = 0; i < cases.length; i++) {
    status.value = 'Checking doubles ${i + 1} / ${cases.length}';
    final path = '$dir/rally_case6_$i.mp4';
    try {
      final player = VideoPlayerController.file(File(path));
      await player.initialize();
      final duration = player.value.duration.inMilliseconds;
      await player.play();
      await Future<void>.delayed(const Duration(milliseconds: 600));
      final played = (await player.position)?.inMilliseconds ?? 0;
      await player.dispose();
      final map = CourtMap.fit([
        for (final p in cases[i]['points']) Offset(p[0], p[1]),
      ], inner: true)!;
      final watch = Stopwatch()..start();
      final t = await trackVideo(path, duration, map, 2, () => false, (_) {});
      watch.stop();
      var box = await Hive.openLazyBox<String>(name);
      final key = await GuestRecords.save(box, t, duration, '복식 $i');
      await box.close();
      box = await Hive.openLazyBox<String>(name);
      final r = await GuestRecords.read(box, key);
      if (r.frames.length != t.frames.length ||
          r.perSide != t.perSide ||
          !r.nearOnly) {
        throw StateError('metadata');
      }
      for (int j = 0; j < t.frames.length; j++) {
        final a = t.frames[j], b = r.frames[j];
        if (a.length != b.length || a.keys.any((k) => a[k] != b[k])) {
          throw StateError('frame $j');
        }
      }
      final stats = [
        for (int k = 1; k <= r.playerCount; k++) PlayerReport(r, k),
      ];
      await File('$dir/rally_case6_$i.out')
          .writeAsString((await box.get(key))!);
      await box.delete(key);
      if (box.containsKey(key)) throw StateError('delete');
      await box.close();
      debugPrint(
        'RALLY_CASE $i play=$played duration=$duration time=${watch.elapsedMilliseconds} n=${r.frames.length} both=${r.frames.where((f) => f.length == 2).length} players=${stats.map((p) => [p.observed, p.meters.toStringAsFixed(1), p.eligible, p.jump])}',
      );
    } catch (e) {
      debugPrint('RALLY_CASE $i ERROR $e');
    }
  }
  await Hive.deleteBoxFromDisk(name);
  status.value = 'Check complete';
  debugPrint('RALLY_CASE done');
}
