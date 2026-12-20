import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:rally_mobile/services/home_platform.dart';

void main() {
  test(
    'guest attendance survives reopening without mixing with member days',
    () async {
      final dir = await Directory.systemTemp.createTemp('rally_home_');
      Hive.init(dir.path);
      const name = 'rally_attendance_v1';
      addTearDown(() async {
        await Hive.close();
        await dir.delete(recursive: true);
      });
      final box = await Hive.openBox<String>(name);
      await writeDays('rally.guest.attendance', '["2026-01-01"]');
      await writeDays('rally.attendance.member', '["2026-01-02"]');
      await box.close();
      await Hive.openBox<String>(name);
      expect(await readDays('rally.guest.attendance'), '["2026-01-01"]');
      expect(await readDays('rally.attendance.member'), '["2026-01-02"]');
    },
  );
}
