import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:rally_mobile/services/court_tracking.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final map = CourtMap.fit(const [
    Offset(0.206, 0.493),
    Offset(0.80, 0.493),
    Offset(1.23, 0.728),
    Offset(-0.23, 0.728),
  ])!;
  final t = await trackVideo(
    '/data/user/0/com.example.rally_mobile/cache/rally_test.mp4',
    18885,
    map,
    1,
    () => false,
    (_) {},
  );
  debugPrint(
    'RALLY_TRACK frames=${t.frames.length} pairs=${t.frames.where((f) => f.length == 2).length}',
  );
  final data = await const MethodChannel('rally/pose')
      .invokeMapMethod<String, dynamic>('frame', {
        'path': '/data/user/0/com.example.rally_mobile/cache/rally_test.mp4',
        'ms': 1000,
      });
  debugPrint(
    'RALLY_SMOKE count=${data?["count"]} bytes=${data?["image"].length}',
  );
}
