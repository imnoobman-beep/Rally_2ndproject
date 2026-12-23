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
  final int sent, matched, stopped, rejected, pending;
  const ClubOutboxReport({
    this.sent = 0,
    this.matched = 0,
    this.stopped = 0,
    this.rejected = 0,
    this.pending = 0,
  });
}

/// A durable outbox: persist first, delete only after acknowledgment or a
/// terminal rejection. The server's unique key makes lost responses retry-safe.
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
    required int clubId,
    int Function()? now,
  }) : scope = jsonEncode([server, account, clubId]),
       now = now ?? (() => DateTime.now().millisecondsSinceEpoch) {
    if (account.trim().isEmpty) throw ArgumentError('account required');
  }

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

  Future<List<ClubOutboxItem>> _load() async {
    final own = <ClubOutboxItem>[];
    for (final entry in (await store.readAll()).entries) {
      ClubOutboxItem? item;
      try {
        item = ClubOutboxItem.decode(entry.value);
      } catch (_) {
        /* corrupt */
      }
      if (item == null || item.key != entry.key || item.deadlineMs <= now()) {
        await store.remove(entry.key);
      } else if (item.scope == scope) {
        own.add(item);
      }
    }
    return own;
  }

  Future<int> pending({String? activeToken}) async => (await _load())
      .where((item) => item.session != null || item.ownToken != activeToken)
      .length;

  Future<void> forgetLease(String token) =>
      store.remove(ClubOutboxItem(scope, token, 0).key);

  Future<ClubOutboxReport> drain({
    String? activeToken,
    required bool Function() canSend,
  }) async {
    if (_draining) {
      return ClubOutboxReport(pending: await pending(activeToken: activeToken));
    }
    _draining = true;
    int sent = 0, matched = 0, stopped = 0, rejected = 0;
    try {
      final items = await _load();
      // Revoke abandoned leases before retrying past, valid observations.
      items.sort(
        (a, b) =>
            (a.session == null ? 0 : 1).compareTo(b.session == null ? 0 : 1),
      );
      for (final item in items) {
        if (!canSend()) break;
        if (item.session == null && item.ownToken == activeToken) continue;
        if (item.deadlineMs <= now()) {
          await store.remove(item.key);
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
          if (![400, 403, 409, 422].contains(error.statusCode)) break;
          rejected++;
        }
        await store.remove(item.key);
      }
      return ClubOutboxReport(
        sent: sent,
        matched: matched,
        stopped: stopped,
        rejected: rejected,
        pending: await pending(activeToken: activeToken),
      );
    } finally {
      _draining = false;
    }
  }
}
