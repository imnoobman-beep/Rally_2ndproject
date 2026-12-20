import 'package:hive_flutter/hive_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

Future<Box<String>> _attendance() async {
  const name = 'rally_attendance_v1';
  if (Hive.isBoxOpen(name)) return Hive.box<String>(name);
  await Hive.initFlutter();
  return Hive.openBox<String>(name);
}

Future<String?> readDays(String key) async => (await _attendance()).get(key);
Future<void> writeDays(String key, String value) async {
  await (await _attendance()).put(key, value);
}

Future<bool> openArticle(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);
