import 'dart:convert';

import 'club_ble_token.dart';
import 'proximity_session.dart';

/// Storage boundary: production uses Hive; the queue can be tested without Flutter.
abstract interface class ClubOutboxStore {
  Future<Map<String, String>> readAll();
  Future<void> put(String key, String value);
  Future<void> remove(String key);
}

abstract interface class ClubOutboxTransport {
  Future<void> stop(String token);
  Future<bool> observe(String token, ProximitySession<String> session);
}

class ClubOutboxFailure implements Exception {
  final int? statusCode;
  const ClubOutboxFailure(this.statusCode);
}

class ClubOutboxItem {
  final String scope, ownToken;
  final int deadlineMs;
  final ProximitySession<String>? session;

  const ClubOutboxItem(
    this.scope,
    this.ownToken,
    this.deadlineMs, [
    this.session,
  ]);

  String get key => jsonEncode([
    scope,
    ownToken,
    session?.participantId,
    session?.startedAt.millisecondsSinceEpoch,
    session?.endedAt.millisecondsSinceEpoch,
  ]);

  String encode() => jsonEncode({'key': key, 'deadline': deadlineMs});

  factory ClubOutboxItem.decode(String value) {
    final data = jsonDecode(value) as Map<String, dynamic>;
    final parts = jsonDecode(data['key'] as String) as List<dynamic>;
    final scope = parts[0] as String, own = parts[1] as String;
    final deadline = data['deadline'] as int;
    if (!ClubBleToken.isValid(own)) {
      throw const FormatException('invalid token');
    }
    if (parts[2] == null) return ClubOutboxItem(scope, own, deadline);
    final peer = parts[2] as String,
        start = parts[3] as int,
        end = parts[4] as int;
    if (!ClubBleToken.isValid(peer) ||
        peer == own ||
        start <= 0 ||
        end - start < 10000 ||
        deadline != end + ClubProximityOutbox.graceMs) {
      throw const FormatException('invalid observation');
    }
    return ClubOutboxItem(
      scope,
      own,
      deadline,
      ProximitySession<String>(
        participantId: peer,
        startedAt: DateTime.fromMillisecondsSinceEpoch(start),
        endedAt: DateTime.fromMillisecondsSinceEpoch(end),
      ),
    );
  }
}

class ClubOutboxReport {
  final int sent, matched, stopped, rejected, expired, stopRejected;
  final int pendingRecords, pendingStops;
  final bool blocked;
  int get pending => pendingRecords + pendingStops;
  const ClubOutboxReport({
    this.sent = 0,
    this.matched = 0,
    this.stopped = 0,
    this.rejected = 0,
    this.expired = 0,
    this.stopRejected = 0,
    this.pendingRecords = 0,
    this.pendingStops = 0,
    this.blocked = false,
  });
}

enum _Outcome { expired, rejected }

class _QueueSnapshot {
  final items = <ClubOutboxItem>[];
  final outcomes = <String, (_Outcome, bool)>{};

  ClubOutboxReport report({
    String? activeToken,
    int sent = 0,
    int matched = 0,
    int stopped = 0,
    bool blocked = false,
  }) => ClubOutboxReport(
    sent: sent,
    matched: matched,
    stopped: stopped,
    blocked: blocked,
    pendingRecords: items.where((i) => i.session != null).length,
    pendingStops: items
        .where((i) => i.session == null && i.ownToken != activeToken)
        .length,
    rejected: outcomes.values
        .where((o) => o.$1 == _Outcome.rejected && o.$2)
        .length,
    expired: outcomes.values
        .where((o) => o.$1 == _Outcome.expired && o.$2)
        .length,
    stopRejected: outcomes.values.where((o) => !o.$2).length,
  );
}

/// Persist first; remove sent items only after acknowledgement. Terminal failures
/// retain a scoped notice until the user acknowledges it. The server's unique
/// key makes lost responses retry-safe.
class ClubProximityOutbox {
  static const graceMs = 10 * 60 * 1000;
  final ClubOutboxStore store;
  final ClubOutboxTransport api;
  final String scope;
  final int Function() now;
  bool _draining = false;

  ClubProximityOutbox(
    this.store,
    this.api, {
    required String account,
    required String server,
    int Function()? now,
  }) : scope = jsonEncode([server, account]),
       now = now ?? (() => DateTime.now().millisecondsSinceEpoch) {
    if (account.trim().isEmpty) throw ArgumentError('account required');
  }

  static const _offPrefix = 'off:';
  String get _offKey => '$_offPrefix$scope';

  /// The member turned recognition off. Kept until the server has confirmed it, so
  /// a lost connection or a closed app can never turn it back on.
  Future<void> rememberOff() => store.put(_offKey, '1');
  Future<void> forgetOff() => store.remove(_offKey);
  Future<bool> offPending() async =>
      (await store.readAll()).containsKey(_offKey);

  Future<void> rememberLease(String token, int expiresAtMs) async {
    final item = ClubOutboxItem(scope, token, expiresAtMs);
    await store.put(item.key, item.encode());
  }

  Future<void> record(String token, ProximitySession<String> session) async {
    final item = ClubOutboxItem(
      scope,
      token,
      session.endedAt.millisecondsSinceEpoch + graceMs,
      session,
    );
    // Use the exact same validation for newly written and recovered records.
    ClubOutboxItem.decode(item.encode());
    await store.put(item.key, item.encode());
  }

  Future<void> _markOutcome(ClubOutboxItem item, _Outcome outcome) => store.put(
    item.key,
    jsonEncode({
      'key': item.key,
      'deadline': item.deadlineMs,
      'outcome': outcome.name,
    }),
  );

  Future<_QueueSnapshot> _load({bool expire = true}) async {
    final result = _QueueSnapshot();
    for (final entry in (await store.readAll()).entries) {
      if (entry.key.startsWith(_offPrefix)) continue;
      ClubOutboxItem? item;
      _Outcome? outcome;
      try {
        item = ClubOutboxItem.decode(entry.value);
        final data = jsonDecode(entry.value) as Map<String, dynamic>;
        if (data['outcome'] != null) {
          outcome = _Outcome.values.byName(data['outcome'] as String);
        }
      } catch (_) {
        item = null;
      }
      if (item == null || item.key != entry.key) {
        await store.remove(entry.key);
      } else if (item.scope != scope) {
        // Other signed-in accounts own their own expiry notifications.
        continue;
      } else if (outcome != null) {
        result.outcomes[item.key] = (outcome, item.session != null);
      } else if (expire && item.deadlineMs <= now()) {
        if (item.session == null) {
          // An expired lease cannot broadcast a valid identity any longer.
          await store.remove(item.key);
        } else {
          // Replace atomically under the same key: no silent data loss or double count.
          await _markOutcome(item, _Outcome.expired);
          result.outcomes[item.key] = (_Outcome.expired, true);
        }
      } else {
        result.items.add(item);
      }
    }
    return result;
  }

  Future<ClubOutboxReport> snapshot({String? activeToken}) async =>
      (await _load()).report(activeToken: activeToken);

  Future<int> pending({String? activeToken}) async =>
      (await snapshot(activeToken: activeToken)).pending;

  /// Remove terminal outcomes only after the user acknowledges the notice.
  Future<void> acknowledgeOutcomes() async {
    if (_draining) return;
    final snapshot = await _load(expire: false);
    for (final key in snapshot.outcomes.keys) {
      await store.remove(key);
    }
  }

  Future<void> forgetLease(String token) =>
      store.remove(ClubOutboxItem(scope, token, 0).key);

  Future<ClubOutboxReport> drain({
    String? activeToken,
    required bool Function() canSend,
  }) async {
    if (_draining) {
      return snapshot(activeToken: activeToken);
    }
    _draining = true;
    int sent = 0, matched = 0, stopped = 0;
    var blocked = false;
    try {
      final items = (await _load()).items;
      // Revoke abandoned leases before retrying past, valid observations.
      items.sort(
        (a, b) =>
            (a.session == null ? 0 : 1).compareTo(b.session == null ? 0 : 1),
      );
      for (final item in items) {
        if (!canSend()) break;
        if (item.session == null && item.ownToken == activeToken) continue;
        if (item.deadlineMs <= now()) {
          if (item.session == null) {
            await store.remove(item.key);
          } else {
            await _markOutcome(item, _Outcome.expired);
          }
          continue;
        }
        try {
          if (item.session == null) {
            await api.stop(item.ownToken);
            stopped++;
          } else {
            final wasMatched = await api.observe(item.ownToken, item.session!);
            sent++;
            if (wasMatched) matched++;
          }
        } on ClubOutboxFailure catch (error) {
          // Login/network/server errors may recover; invalid/forbidden requests
          // cannot be retried safely. Never transmit with another local account.
          if (![400, 403, 409, 422].contains(error.statusCode)) {
            blocked = true;
            break;
          }
          await _markOutcome(item, _Outcome.rejected);
          continue;
        }
        await store.remove(item.key);
      }
      return (await _load()).report(
        activeToken: activeToken,
        sent: sent,
        matched: matched,
        stopped: stopped,
        blocked: blocked,
      );
    } finally {
      _draining = false;
    }
  }
}
