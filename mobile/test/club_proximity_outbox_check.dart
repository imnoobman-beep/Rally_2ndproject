import 'dart:io';

// This standalone VM check opens the same Hive box format without Flutter.
// ignore: depend_on_referenced_packages
import 'package:hive/hive.dart';

import 'package:rally_mobile/services/proximity/club_proximity_outbox.dart';
import 'package:rally_mobile/services/proximity/proximity_session.dart';

const own = '1111111111111111', peer = '2222222222222222';
const base = 1800000000000;
int checks = 0;
void equal(Object? expected, Object? actual) {
  if (expected != actual) throw StateError('Expected $expected, got $actual');
  checks++;
}

class TestStore implements ClubOutboxStore {
  final Box<String> box;
  TestStore(this.box);
  @override
  Future<Map<String, String>> readAll() async =>
      Map<String, String>.from(box.toMap());
  @override
  Future<void> put(String key, String value) => box.put(key, value);
  @override
  Future<void> remove(String key) => box.delete(key);
}

class FakeServer implements ClubOutboxTransport {
  final events = <String>[];
  final records = <String>{};
  int? failure;
  bool loseResponse = false;
  @override
  Future<void> stop(String token) async {
    events.add('stop');
    if (failure != null) throw ClubOutboxFailure(failure);
  }

  @override
  Future<bool> observe(String token, ProximitySession<String> session) async {
    events.add('observe');
    if (failure != null) throw ClubOutboxFailure(failure);
    records.add(
      '$token/${session.participantId}/${session.startedAt}/${session.endedAt}',
    );
    if (loseResponse) throw const ClubOutboxFailure(null);
    return true;
  }
}

Future<void> main() async {
  final folder = await Directory.systemTemp.createTemp('rally-outbox-check-');
  Hive.init(folder.path);
  try {
    var box = await Hive.openBox<String>('outbox');
    final server = FakeServer();
    var clock = base + 20000;
    ClubProximityOutbox queue({String account = 'a', String url = 'server'}) =>
        ClubProximityOutbox(
          TestStore(box),
          server,
          account: account,
          server: url,
          now: () => clock,
        );
    final session = ProximitySession<String>(
      participantId: peer,
      startedAt: DateTime.fromMillisecondsSinceEpoch(base),
      endedAt: DateTime.fromMillisecondsSinceEpoch(base + 15000),
    );
    var outbox = queue();
    await outbox.rememberLease(own, base + 900000);
    await outbox.record(own, session);
    await outbox.record(own, session);
    equal(2, await outbox.pending());
    equal(1, await outbox.pending(activeToken: own));
    server.failure = 503;
    final blocked = await outbox.drain(activeToken: own, canSend: () => true);
    equal(1, blocked.pending);
    equal(1, blocked.pendingRecords);
    equal(0, blocked.pendingStops);
    equal(true, blocked.blocked);
    equal('observe', server.events.last);
    // Closing and reopening Hive simulates a process restart, not just a new object.
    await box.close();
    box = await Hive.openBox<String>('outbox');
    outbox = queue();
    equal(2, await outbox.pending());
    equal(0, await queue(account: 'b').pending());
    // The "turned off" marker is not a queued record and survives every read.
    await outbox.rememberOff();
    equal(true, await queue().offPending());
    equal(false, await queue(account: 'b').offPending());
    equal(2, await outbox.pending());
    equal(true, await queue().offPending());
    await outbox.forgetOff();
    equal(false, await queue().offPending());
    equal(0, await queue(url: 'other').pending());
    equal(2, (await outbox.drain(canSend: () => false)).pending);
    server.failure = null;
    server.loseResponse = true;
    server.events.clear();
    final lost = await outbox.drain(canSend: () => true);
    equal('stop,observe', server.events.join(','));
    equal(1, lost.stopped);
    equal(1, lost.pending);
    equal(1, server.records.length);
    server.loseResponse = false;
    final recovered = await outbox.drain(canSend: () => true);
    equal(0, recovered.pending);
    equal(1, recovered.sent);
    equal(1, recovered.matched);
    equal(1, server.records.length);
    await outbox.record(own, session);
    server.failure = 401;
    equal(1, (await outbox.drain(canSend: () => true)).pending);
    server.failure = 409;
    final denied = await outbox.drain(canSend: () => true);
    equal(1, denied.rejected);
    equal(0, denied.pending);
    // The terminal notice survives reopening and is not counted repeatedly.
    await box.close();
    box = await Hive.openBox<String>('outbox');
    outbox = queue();
    equal(1, (await outbox.snapshot()).rejected);
    equal(1, (await outbox.drain(canSend: () => true)).rejected);
    equal(0, (await queue(account: 'b').snapshot()).rejected);
    await outbox.acknowledgeOutcomes();
    equal(0, (await outbox.snapshot()).rejected);
    await outbox.record(own, session);
    await queue(account: 'b').record(own, session);
    await outbox.rememberLease(own, base + 900000);
    await box.put('bad', 'corrupt');
    clock = base + 615000;
    equal(1, await outbox.pending());
    equal(1, (await outbox.snapshot()).expired);
    equal(1, (await queue(account: 'b').snapshot()).expired);
    equal(false, box.containsKey('bad'));
    clock = base + 900000;
    equal(0, await outbox.pending());
    equal(2, box.length); // only scoped terminal notices remain
    equal(1, (await outbox.snapshot()).expired);
    await outbox.acknowledgeOutcomes();
    equal(1, box.length);
    equal(1, (await queue(account: 'b').snapshot()).expired);
    await queue(account: 'b').acknowledgeOutcomes();
    equal(0, box.length);
    // Acknowledge a notice without silently dismissing a newly expired record.
    clock = base + 20_000;
    await outbox.record(own, session);
    clock = base + 615_000;
    await outbox.acknowledgeOutcomes();
    equal(1, (await outbox.snapshot()).expired);
    await outbox.acknowledgeOutcomes();
    equal(0, box.length);
    stdout.writeln(
      'PASS: $checks durable outbox / recovery / scope / expiry checks',
    );
  } finally {
    await Hive.close();
    await folder.delete(recursive: true);
  }
}
