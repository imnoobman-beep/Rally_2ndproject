import 'package:flutter/foundation.dart';

String get rallyApi {
  const configured = String.fromEnvironment('RALLY_API_BASE_URL');
  if (configured.isNotEmpty) return configured;
  final emulator =
      !kIsWeb && kDebugMode && defaultTargetPlatform == TargetPlatform.android;
  final host = emulator ? '10.0.2.2' : 'localhost';
  return 'http://$host:8080/rally-mvc/api';
}
