import 'package:hive_flutter/hive_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

Future<Box<String>>? _opening;

Future<Box<String>> _attendance() {
  const name = 'rally_attendance_v1';
  if (Hive.isBoxOpen(name)) return Future.value(Hive.box<String>(name));
  return _opening ??= _openAttendance(name);
}

Future<Box<String>> _openAttendance(String name) async {
  try {
    await Hive.initFlutter();
    return await Hive.openBox<String>(name);
  } finally {
    _opening = null;
  }
}

Future<String?> readDays(String key) async => (await _attendance()).get(key);
Future<void> writeDays(String key, String value) async {
  await (await _attendance()).put(key, value);
}

Future<bool> openArticle(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);
