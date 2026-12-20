import 'package:web/web.dart' as web;

Future<String?> readDays(String key) async =>
    web.window.localStorage.getItem(key);

Future<void> writeDays(String key, String value) async {
  web.window.localStorage.setItem(key, value);
}

Future<bool> openArticle(Uri uri) async {
  web.window.open(uri.toString(), '_blank', 'noopener,noreferrer');
  return true;
}
