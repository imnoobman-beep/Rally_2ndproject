import 'dart:convert';
import 'dart:ui';

import 'package:hive_flutter/hive_flutter.dart';

import 'court_tracking.dart';

class GuestRecords {
  static const boxName = 'rally_guest_tracks_v1';
  static final shared = GuestRecords();
  Future<LazyBox<String>>? _pending;

  Future<LazyBox<String>> open() async {
    try {
      return await (_pending ??= _open());
    } catch (_) {
      _pending = null;
      rethrow;
    }
  }

  Future<LazyBox<String>> _open() async {
    await Hive.initFlutter();
    return Hive.openLazyBox<String>(boxName);
  }

  static Future<String> save(
    LazyBox<String> box,
    CourtTracker tracker,
    int duration,
    String title,
  ) async {
    final key = jsonEncode([
      DateTime.now().microsecondsSinceEpoch,
      tracker.perSide,
      duration,
      base64Url.encode(utf8.encode(title)),
      if (tracker.nearOnly) 'near',
    ]);
    final payload = jsonEncode([
      stepMs,
      for (final frame in tracker.frames)
        [
          for (final e in frame.entries) [e.key, e.value.dx, e.value.dy],
        ],
    ]);
    await box.put(key, payload);
    return key;
  }

  static Future<CourtTracker> read(LazyBox<String> box, String key) async {
    final meta = jsonDecode(key) as List;
    final raw = await box.get(key);
    if (raw == null) throw const FormatException();
    final rows = jsonDecode(raw) as List;
    if (rows.first != stepMs || rows.length < 2 || ![1, 2].contains(meta[1])) {
      throw const FormatException();
    }
    final tracker = CourtTracker(
      meta[1],
      nearOnly: meta.length > 4 && meta[4] == 'near',
    );
    for (final row in rows.skip(1)) {
      final frame = <int, Offset>{};
      for (final point in row as List) {
        final int id = point[0];
        final p = Offset(
          (point[1] as num).toDouble(),
          (point[2] as num).toDouble(),
        );
        if (id < 1 || id > tracker.playerCount || !p.isFinite) {
          throw const FormatException();
        }
        frame[id] = p;
      }
      tracker.frames.add(frame);
    }
    return tracker;
  }
}
