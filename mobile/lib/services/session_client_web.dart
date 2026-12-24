import 'package:http/browser_client.dart';

// 웹 브라우저 세션 쿠키 유지
final BrowserClient sessionClient = BrowserClient()
  ..withCredentials = true;

// 브라우저가 세션 쿠키를 직접 보관한다.
Future<void> restoreSessionCookie() async {}
