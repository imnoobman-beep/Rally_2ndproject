import 'package:hive_flutter/hive_flutter.dart';

import 'club_proximity_outbox.dart';

/// A dedicated local box; unrelated app data is not read or modified.
class HiveClubOutboxStore implements ClubOutboxStore {
  static const boxName = 'rally_club_proximity_outbox_v1';
  static Future<Box<String>>? _opening;
  final Box<String> _box;
  HiveClubOutboxStore._(this._box);

  static Future<HiveClubOutboxStore> open() async {
    try {
      final box = await (_opening ??= _open());
      return HiveClubOutboxStore._(box);
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  static Future<Box<String>> _open() async {
    await Hive.initFlutter();
    return Hive.openBox<String>(boxName);
  }

  @override
  Future<Map<String, String>> readAll() async =>
      Map<String, String>.from(_box.toMap());
  @override
  Future<void> put(String key, String value) => _box.put(key, value);
  @override
  Future<void> remove(String key) => _box.delete(key);
}
