import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rally_mobile/services/court_tracking.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final label = ValueNotifier('RALLY benchmark');
  runApp(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: ValueListenableBuilder<String>(
          valueListenable: label,
          builder: (_, s, child) => Text(s),
        ),
      ),
    ),
  );
  final path =
      '${(await getTemporaryDirectory()).path}/rally_segment_check.mp4';
  // Calibration for the 300-frame 20261209_195505 doubles test clip only.
  final map = CourtMap.fit(const [
    Offset(.5740401, .54056662),
    Offset(.86187394, .57596995),
    Offset(.82519563, .68102513),
    Offset(.44250679, .58815279),
  ], inner: true)!;

  await poseChannel.invokeMethod('backend', {
    'accelerated': false,
    'lite': true,
    'parallel': true,
    'sequential': true,
  });
  final t = await trackVideo(
    path,
    90000,
    map,
    2,
    () => false,
    (p) => label.value = '랠리 분석 ${(p * 100).round()}%',
  );
  await File('${(await getTemporaryDirectory()).path}/rally_segment_check.json')
      .writeAsString(
        jsonEncode([
          for (final f in t.frames)
            [
              for (final e in f.entries) [e.key, e.value.dx, e.value.dy],
            ],
        ]),
      );
  label.value = 'Done';
  debugPrint('SEGMENT_CHECK ${t.frames.length}');
}
