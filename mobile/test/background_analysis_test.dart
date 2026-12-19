import 'package:flutter_test/flutter_test.dart';
import 'package:rally_mobile/services/background_analysis.dart';
import 'package:rally_mobile/services/court_tracking.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final map = CourtMap.fit(CourtMap.referencePoints(false))!;
  for (final cancel in [true, false]) {
    test(
      'background releases video and service on ${cancel ? "cancel" : "no players"}',
      () async {
        final job = BackgroundAnalysis();
        final calls = <String>[];
        messenger.setMockMethodCallHandler(BackgroundAnalysis.channel, (
          call,
        ) async {
          calls.add(call.method);
          return call.method == 'permission' ? false : null;
        });
        messenger.setMockMethodCallHandler(poseChannel, (call) async {
          calls.add(call.method);
          if (cancel) job.cancel();
          return call.method == 'sample' ? {'feet': []} : null;
        });
        final result = await job.run('sample', 500, map, 2);
        expect(result, isNull);
        expect(job.saved, false);
        expect(job.running, false);
        expect(job.notifications, false);
        expect(calls.where((s) => s == 'sample').length, cancel ? 1 : 2);
        expect(
          calls,
          containsAllInOrder(['start', 'sample', 'release', 'finish']),
        );
      },
    );
  }
}
