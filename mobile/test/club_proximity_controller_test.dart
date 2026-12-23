import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rally_mobile/screens/club_proximity_feedback.dart';
import 'package:rally_mobile/services/auth_service.dart';
import 'package:rally_mobile/services/group_client.dart';
import 'package:rally_mobile/services/proximity/ble_service.dart';
import 'package:rally_mobile/services/proximity/club_proximity_api.dart';
import 'package:rally_mobile/services/proximity/club_proximity_controller.dart';
import 'package:rally_mobile/services/proximity/club_proximity_outbox.dart';
import 'package:rally_mobile/services/proximity/proximity_session.dart';

class MemoryStore implements ClubOutboxStore {
  final data = <String, String>{};
  @override
  Future<Map<String, String>> readAll() async => Map.of(data);
  @override
  Future<void> put(String key, String value) async {
    data[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    data.remove(key);
  }
}

class TestBle extends BleService {
  final signals = StreamController<ClubBleObservation>.broadcast();
  int starts = 0, stops = 0;
  bool failStop = false;
  @override
  Future<bool> requestPermissions() async => true;
  @override
  Future<void> startClubAdvertising(String token) async {
    starts++;
  }

  @override
  Stream<ClubBleObservation> scanClub(String token) => signals.stream;
  @override
  Future<void> stopAdvertising() async {
    stops++;
    if (failStop) throw StateError('platform stop failed');
  }
}

class TestApi extends ClubProximityApi {
  TestApi(int club)
    : super(const GroupClient(baseUrl: 'http://test.invalid/api'), club);
  int starts = 0, stops = 0;
  @override
  Future<ClubProximityLease> start() async {
    starts++;
    final now = DateTime.now().millisecondsSinceEpoch;
    return ClubProximityLease('1111111111111111', now, now + 7200000);
  }

  @override
  Future<void> stop(String token) async {
    stops++;
  }

  @override
  Future<void> requireActive(String token) async {}

  @override
  Future<ClubPeerEligibility> checkPeer(String ownToken, String peerToken) async =>
      ClubPeerEligibility(true, DateTime.now().millisecondsSinceEpoch + 20000);

  @override
  Future<ClubObservationResult> observe(
    String ownToken,
    ProximitySession<String> session,
  ) async => const ClubObservationResult(1, true);
  @override
  Future<List<ClubProximityActivity>> history({DateTime? day}) async => [];
}

void main() {
  testWidgets('confirmation feedback appears only on a new confirmed peer', (
    tester,
  ) async {
    AuthService.currentUser = {'id': 'proximity-feedback-test'};
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final api = TestApi(9);
    final ble = TestBle();
    var now = DateTime(2026, 1, 1);
    final controller = ClubProximityController.acquire(
      api,
      ble: ble,
      openStore: () async => MemoryStore(),
      trackerNow: () => now,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ClubProximityFeedback(
          api: api,
          child: const Scaffold(body: Text('activity')),
        ),
      ),
    );
    await tester.pump();
    await controller.start();
    final peer = ClubBleObservation('2222222222222222', -55);
    // First packet requests eligibility, next qualified packet starts the candidate.
    ble.signals.add(peer);
    await tester.pump();
    ble.signals.add(peer);
    await tester.pump();
    expect(find.text('근접 인식 성공!'), findsNothing);
    now = now.add(const Duration(seconds: 5));
    ble.signals.add(peer);
    await tester.pump();
    expect(find.text('근접 인식 성공!'), findsNothing);
    now = now.add(const Duration(seconds: 5));
    ble.signals.add(peer);
    await tester.pump();
    expect(find.text('근접 인식 성공!'), findsOneWidget);
    expect(find.text('동호회원 1명과 근접 확인'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2500));
    expect(find.text('근접 인식 성공!'), findsNothing);

    // Repeated packets from the same confirmed peer do not replay feedback.
    now = now.add(const Duration(seconds: 1));
    ble.signals.add(peer);
    await tester.pump();
    expect(find.text('근접 인식 성공!'), findsNothing);
    await controller.stop();
    controller.releaseView();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await ble.signals.close();
    AuthService.currentUser = null;
  });

  testWidgets('failed BLE stop reserves the radio until retry succeeds', (
    tester,
  ) async {
    AuthService.currentUser = {'id': 'proximity-test'};
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final ble = TestBle();
    final api = TestApi(1), otherApi = TestApi(2);
    final store = MemoryStore();
    final a = ClubProximityController.acquire(
      api,
      ble: ble,
      openStore: () async => store,
    );
    final b = ClubProximityController.acquire(
      otherApi,
      ble: TestBle(),
      openStore: () async => store,
    );
    await tester.pump();
    await a.start();
    ble.failStop = true;
    await a.stop();
    expect(a.active, isFalse);
    expect(a.cleanupPending, isTrue);
    expect(a.canStart, isFalse);
    expect(b.canStart, isFalse);
    expect(ClubProximityController.isParticipating(api), isTrue);
    ble.failStop = false;
    await a.stop();
    expect(a.cleanupPending, isFalse);
    expect(b.canStart, isTrue);
    a.releaseView();
    b.releaseView();
    await tester.pump();
    await ble.signals.close();
    AuthService.currentUser = null;
  });

  testWidgets(
    'activity survives route detach, excludes another club, stops on background',
    (tester) async {
      AuthService.currentUser = {'id': 'proximity-test'};
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final api = TestApi(1), otherApi = TestApi(2);
      final ble = TestBle(), otherBle = TestBle();
      final store = MemoryStore();
      final a = ClubProximityController.acquire(
        api,
        ble: ble,
        openStore: () async => store,
      );
      await tester.pump();
      expect(a.canStart, isTrue);
      await a.start();
      expect(a.active, isTrue);
      expect(ble.starts, 1);
      a.releaseView();
      await tester.pump();
      expect(ClubProximityController.isParticipating(api), isTrue);
      expect(ble.stops, 0);
      final reopened = ClubProximityController.acquire(api);
      expect(identical(a, reopened), isTrue);
      final b = ClubProximityController.acquire(
        otherApi,
        ble: otherBle,
        openStore: () async => store,
      );
      await tester.pump();
      expect(b.anotherActivity, isTrue);
      expect(b.canStart, isFalse);
      await b.start();
      expect(otherApi.starts, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(a.active, isFalse);
      expect(ble.stops, 1);
      expect(api.stops, 1);
      expect(ClubProximityController.isParticipating(api), isFalse);
      reopened.releaseView();
      b.releaseView();
      await tester.pump();
      await ble.signals.close();
      await otherBle.signals.close();
      AuthService.currentUser = null;
    },
  );
}
