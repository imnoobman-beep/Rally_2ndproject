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
  final path = '${(await getTemporaryDirectory()).path}/rally_speed.mp4';
  // Calibration for the 300-frame 20261209_195505 doubles test clip only.
  final map = CourtMap.fit(const [
    Offset(.5740401, .54056662),
    Offset(.86187394, .57596995),
    Offset(.82519563, .68102513),
    Offset(.44250679, .58815279),
  ], inner: true)!;
  CourtTracker? reference;
  const compareGpu = bool.fromEnvironment('COMPARE_GPU');
  const compareReader = bool.fromEnvironment('COMPARE_READER');
  const comparePipeline = bool.fromEnvironment('COMPARE_PIPELINE');
  for (final mode
      in compareGpu
          ? ['cpu', 'vulkan', 'vulkan', 'cpu']
          : compareReader
          ? ['retriever', 'codec', 'codec', 'retriever']
          : comparePipeline
          ? ['codec', 'parallel', 'parallel', 'codec']
          : ['parallel', 'lite', 'lite', 'parallel']) {
    label.value = 'RALLY · $mode';
    try {
      final init = Stopwatch()..start();
      await poseChannel.invokeMethod('backend', {
        'accelerated': mode == 'vulkan',
        'sequential': ['codec', 'parallel', 'lite'].contains(mode),
        'lite': mode == 'lite',
        'parallel': mode == 'parallel' || mode == 'lite',
      });
      init.stop();
      await trackVideo(path, 500, map, 2, () => false, (_) {});
      await poseChannel.invokeMethod('timing');
      final timer = Stopwatch()..start();
      final t = await trackVideo(path, 9997, map, 2, () => false, (_) {});
      timer.stop();
      final read = await poseChannel.invokeMethod<int>('readTiming');
      final infer = await poseChannel.invokeMethod<int>('timing');
      reference ??= t;
      var matches = 0, missing = 0;
      final errors = <double>[];
      var distance = 0.0;
      for (var i = 0; i < t.frames.length; i++) {
        for (final id in [1, 2]) {
          final a = reference.frames[i][id], b = t.frames[i][id];
          if (a == null || b == null) {
            missing++;
            continue;
          }
          matches++;
          errors.add((a - b).distance);
          distance += errors.last;
          if (i % 4 == 0) {
            debugPrint('RALLY_POINT $mode $i $id ${b.dx} ${b.dy}');
          }
        }
      }
      errors.sort();
      debugPrint(
        'RALLY_SPEED $mode init=${init.elapsedMilliseconds} total=${timer.elapsedMilliseconds} readWait=${read! / 1e6} infer=${infer! / 1e6} both=${t.frames.where((f) => f.length == 2).length} missing=$missing diff=${distance / matches} p95=${errors.isEmpty ? -1 : errors[(matches * .95).ceil() - 1]} max=${errors.lastOrNull}',
      );
    } catch (e) {
      debugPrint('RALLY_SPEED $mode ERROR $e');
    }
  }
  label.value = 'Done';
  debugPrint('RALLY_SPEED done');
}
