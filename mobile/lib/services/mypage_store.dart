import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:hive_flutter/hive_flutter.dart';

Future<void>? _hiveInit;

Future<Box<dynamic>> openMyPageStore(String memberId) async {
  try {
    await (_hiveInit ??= Hive.initFlutter());
  } catch (_) {
    _hiveInit = null;
    rethrow;
  }
  final key = memberId.isEmpty
      ? 'demo'
      : sha256.convert(utf8.encode(memberId)).toString();
  final name = 'rally_mypage_v2_$key';
  return Hive.isBoxOpen(name)
      ? Hive.box<dynamic>(name)
      : await Hive.openBox<dynamic>(name);
}
