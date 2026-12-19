import 'package:flutter/widgets.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rally_mobile/services/background_analysis.dart';
import 'package:rally_mobile/services/court_tracking.dart';
import 'package:rally_mobile/services/guest_records.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: Text('RALLY background test')),
    ),
  );
  final cache = (await getTemporaryDirectory()).path;
  Hive.init(cache);
  final box = await Hive.openLazyBox<String>('rally_background_test');
  final map = CourtMap.fit(const [
    Offset(.206, .493),
    Offset(.80, .493),
    Offset(1.23, .728),
    Offset(-.23, .728),
  ])!;
  const channel = BackgroundAnalysis.channel;
  await Future<void>.delayed(const Duration(seconds: 2));
  await channel.invokeMethod('start');
  debugPrint('RALLY_BG start');
  try {
    final t = await trackVideo(
      '$cache/rally_test.mp4',
      18885,
      map,
      1,
      () => false,
      (p) {
        channel.invokeMethod('progress', (p * 100).floor());
        if (p > 0.49 && p < 0.51) {
          debugPrint(
            'RALLY_BG halfway ${WidgetsBinding.instance.lifecycleState}',
          );
        }
      },
    );
    final key = await GuestRecords.save(box, t, 18885, 'test');
    final r = await GuestRecords.read(box, key);
    debugPrint(
      'RALLY_BG saved ${r.frames.length} detected ${r.frames.where((f) => f.isNotEmpty).length} ${WidgetsBinding.instance.lifecycleState}',
    );
  } finally {
    await channel.invokeMethod('finish');
    await box.deleteFromDisk();
  }
}
