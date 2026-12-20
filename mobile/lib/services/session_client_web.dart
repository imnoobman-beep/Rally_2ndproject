import 'package:http/browser_client.dart';

// 웹 브라우저 세션 쿠키 유지
final BrowserClient sessionClient = BrowserClient()
  ..withCredentials = true;