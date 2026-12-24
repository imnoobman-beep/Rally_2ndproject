import 'dart:convert';
import 'dart:ui';

import 'package:hive_flutter/hive_flutter.dart';

import 'court_tracking.dart';
import 'auth_service.dart';
import 'guest_video_stub.dart' if (dart.library.io) 'guest_video.dart';

class GuestRecords {
  static String get owner => AuthService.currentId.isEmpty
      ? 'guest'
      : 'member:${AuthService.currentId}';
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

  static Future<bool> saveWithVideo(
    LazyBox<String> box,
    CourtTracker tracker,
    int duration,
    String path,
  ) async {
    final id = DateTime.now().microsecondsSinceEpoch;
    var copied = false;
    try {
      await saveVideo(box.path!, id, path);
      copied = true;
    } on Exception {
      // Keep the analysis even when the device cannot store the clip.
    }
    try {
      await save(box, tracker, duration, '', timestamp: id, video: copied);
      return copied;
    } catch (_) {
      if (copied) await deleteVideo(box.path!, id);
      rethrow;
    }
  }

  static Future<String?> videoPath(LazyBox<String> box, String key) async {
    final meta = jsonDecode(key) as List;
    if (meta.length < 6 || meta[5] != 'video') return null;
    return findVideo(box.path!, meta[0] as int);
  }

  static Future<void> remove(LazyBox<String> box, String key) async {
    if (await videoPath(box, key) != null) {
      await deleteVideo(box.path!, jsonDecode(key)[0] as int);
    }
    await box.delete(key);
  }

  static Future<String> save(
    LazyBox<String> box,
    CourtTracker tracker,
    int duration,
    String title, {
    int? timestamp,
    bool video = false,
  }) async {
    final key = jsonEncode([
      timestamp ?? DateTime.now().microsecondsSinceEpoch,
      tracker.perSide,
      duration,
      base64Url.encode(utf8.encode(title)),
      if (tracker.nearOnly) 'near' else if (video) 'full',
      if (video) 'video',
    ]);
    final rows = [
      stepMs,
      for (final (index, frame) in tracker.frames.indexed)
        [
          for (final e in frame.entries)
            [e.key, e.value.dx, e.value.dy, ?tracker.poses[index]?[e.key]],
        ],
    ];
    final payload = jsonEncode(
      tracker.shuttle.sampled ||
              tracker.myPlayer != null ||
              tracker.overheadSwing.counts.isNotEmpty
          ? {
              'frames': rows,
              if (tracker.attackAttempts.isNotEmpty)
                'attackAttempts': {
                  for (final e in tracker.attackAttempts.entries)
                    '${e.key}': [
                      for (final a in e.value) [a.ms, a.distance, a.speed],
                    ],
                },
              if (tracker.overheadSwing.counts.isNotEmpty)
                'overheadSwings': {
                  for (final e in tracker.overheadSwing.counts.entries)
                    '${e.key}': e.value,
                },
              if (tracker.myPlayer != null)
                'players': {owner: tracker.myPlayer},
              if (tracker.shuttle.sampled) 'shuttle': tracker.shuttle.encode(),
              'courtFiltered': tracker.shuttle.courtFiltered,
            }
          : rows,
    );
    await box.put(key, payload);
    _bind(box, key, tracker);
    return key;
  }

  static void _bind(LazyBox<String> box, String key, CourtTracker tracker) {
    final account = owner;
    tracker.persistPlayer = (id) async {
      final raw = await box.get(key);
      if (raw == null || !box.containsKey(key) || account != owner) {
        throw StateError('Missing record');
      }
      final data = jsonDecode(raw);
      final updated = data is Map ? data : {'frames': data};
      final players = updated['players'] ??= <String, dynamic>{};
      if (id == null) {
        players.remove(account);
      } else {
        players[account] = id;
      }
      await box.put(key, jsonEncode(updated));
    };
  }

  static Future<Map<String, int>> mine(
    LazyBox<String> box,
    String account,
  ) async {
    final result = <String, int>{};
    final keys = box.keys.cast<String>().toList()
      ..sort((a, b) => b.compareTo(a));
    for (final key in keys) {
      final raw = await box.get(key);
      if (raw == null || !raw.contains('"players"')) continue;
      try {
        final data = jsonDecode(raw);
        if (data is Map &&
            data['players'] is Map &&
            data['players'][account] is int) {
          result[key] = data['players'][account];
        }
      } on FormatException {
        continue;
      }
    }
    return result;
  }

  static Future<CourtTracker> read(LazyBox<String> box, String key) async {
    final meta = jsonDecode(key) as List;
    final raw = await box.get(key);
    if (raw == null) throw const FormatException();
    final decoded = jsonDecode(raw);
    final rows = (decoded is Map ? decoded['frames'] : decoded) as List;
    if (rows.first != stepMs || rows.length < 2 || ![1, 2].contains(meta[1])) {
      throw const FormatException();
    }
    final tracker = CourtTracker(
      meta[1],
      nearOnly: meta.length > 4 && meta[4] == 'near',
    );
    if (decoded is Map && decoded['shuttle'] is List) {
      tracker.shuttle.add(decoded['shuttle']);
      tracker.shuttle.courtFiltered = decoded['courtFiltered'] == true;
    }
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
        if (point.length > 3 && point[3] is List && point[3].length == 3) {
          (tracker.poses[tracker.frames.length] ??= {})[id] = [
            for (final v in point[3])
              v is num && v.isFinite ? v.toDouble() : null,
          ];
        }
      }
      tracker.frames.add(frame);
    }
    if (decoded is Map &&
        decoded['players'] is Map &&
        decoded['players'][owner] is int) {
      tracker.restorePlayer(decoded['players'][owner]);
    }
    _bind(box, key, tracker);
    if (decoded is Map && decoded['overheadSwings'] is Map) {
      for (final entry in (decoded['overheadSwings'] as Map).entries) {
        final id = int.tryParse(entry.key.toString());
        final count = entry.value;
        if (id != null &&
            id >= 1 &&
            id <= tracker.playerCount &&
            count is int &&
            count >= 0) {
          tracker.overheadSwing.counts[id] = count;
        }
      }
    }
    if (decoded is Map && decoded['attackAttempts'] is Map) {
      for (final entry in (decoded['attackAttempts'] as Map).entries) {
        final id = int.tryParse(entry.key.toString());
        final rows = entry.value;
        if (id == null || id < 1 || id > tracker.playerCount || rows is! List) {
          continue;
        }
        tracker.attackAttempts[id] = [
          for (final row in rows)
            if (row is List &&
                row.length == 3 &&
                row[0] is int &&
                row[1] is num &&
                row[2] is num)
              (
                ms: row[0] as int,
                distance: (row[1] as num).toDouble(),
                speed: (row[2] as num).toDouble(),
              ),
        ];
      }
    }
    return tracker;
  }
}
