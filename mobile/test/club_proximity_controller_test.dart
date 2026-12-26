import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rally_mobile/screens/club_proximity_feedback.dart';
import 'package:rally_mobile/screens/club_proximity_screen.dart';
import 'package:rally_mobile/screens/club_proximity_widgets.dart';
import 'package:rally_mobile/services/auth_service.dart';
import 'package:rally_mobile/services/group_client.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart'
    show DiscoveredDevice, Uuid;
import 'package:rally_mobile/services/proximity/ble_service.dart';
import 'package:rally_mobile/services/proximity/club_ble_token.dart';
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
  final statuses = StreamController<ClubBleReadiness>.broadcast();
  int starts = 0, stops = 0;
  bool failStop = false;
  ClubBleReadiness readiness = ClubBleReadiness.ready;
  Completer<void>? advertisingGate;
  @override
  Future<ClubBleReadiness> clubReadiness({
    bool requestPermission = false,
  }) async => readiness;
  @override
  Stream<ClubBleReadiness> get clubReadinessChanges => statuses.stream;
  @override
  Future<bool> requestPermissions() async => true;
  @override
  Future<void> startClubAdvertising(String token) async {
    starts++;
    await advertisingGate?.future;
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
  bool denyHistory = false, failPeer = false;
  ClubProximityDayHistory result = const ClubProximityDayHistory([], 0, 0);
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
  Future<ClubPeerEligibility> checkPeer(
    String ownToken,
    String peerToken,
  ) async {
    if (failPeer) throw const GroupRequestException('network');
    return ClubPeerEligibility(
      true,
      DateTime.now().millisecondsSinceEpoch + 20000,
    );
  }

  @override
  Future<ClubObservationResult> observe(
    String ownToken,
    ProximitySession<String> session,
  ) async => const ClubObservationResult(1, true);
  @override
  Future<ClubProximityDayHistory> dayHistory(DateTime day) async {
    if (denyHistory) {
      throw const GroupRequestException('forbidden', statusCode: 403);
    }
    return result;
  }
}

class _RecordingApi extends TestApi {
  _RecordingApi(super.club);
  final observed = <ProximitySession<String>>[];
  @override
  Future<ClubObservationResult> observe(
    String ownToken,
    ProximitySession<String> session,
  ) async {
    observed.add(session);
    return const ClubObservationResult(1, true);
  }
}

/// Uses the production scan stream on top of raw advertisements.
class _RawBle extends TestBle {
  _RawBle({required this.frozen});
  final bool frozen;
  final gate = Completer<void>();
  late final _devices = StreamController<DiscoveredDevice>(
    onCancel: () => frozen ? gate.future : null,
  );
  void send(String token) => _devices.add(
    DiscoveredDevice(
      id: token,
      name: '',
      serviceData: {
        Uuid.parse(BleService.clubServiceUuid): ClubBleToken.encode(token),
      },
      manufacturerData: Uint8List(0),
      serviceUuids: const [],
      rssi: -55,
    ),
  );
  @override
  Stream<ClubBleObservation> scanClub(String token) =>
      BleService.clubObservations(_devices.stream, token);
}

// A platform stream cancellation can complete outside the widget test's
// virtual clock. Wait for the actual transition, rather than assuming that
// a single frame completes the asynchronous operation.
Future<void> waitForTransition(
  WidgetTester tester,
  bool Function() complete,
) async {
  for (var i = 0; i < 100 && !complete(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  expect(complete(), isTrue);
  await tester.pump();
}

void main() {
  test('day history requests date bounds and keeps peer identity separate from label', () async {
    final date = DateTime(2026, 12, 23);
    final api = ClubProximityApi(
      GroupClient(
        baseUrl: 'http://test.invalid/api',
        client: MockClient((request) async {
          expect(request.method, 'GET');
          expect(
            request.url.path,
            '/api/groups/clubs/7/proximity/history/summary',
          );
          expect(
            request.url.queryParameters['fromMs'],
            '${date.millisecondsSinceEpoch}',
          );
          expect(
            request.url.queryParameters['toMs'],
            '${DateTime(2026, 12, 24).millisecondsSinceEpoch}',
          );
          return http.Response(
            jsonEncode({
              'records': [
                {
                  'id': 1,
                  'peerKey': 'a',
                  'peerName': 'same name',
                  'startedAtMs': 1000,
                  'endedAtMs': 12000,
                },
                {
                  'id': 2,
                  'peerKey': 'b',
                  'peerName': 'same name',
                  'startedAtMs': 1000,
                  'endedAtMs': 16000,
                },
              ],
              'observations': {'matched': 2, 'unmatched': 3},
            }),
            200,
          );
        }),
      ),
      7,
    );
    final history = await api.dayHistory(date);
    expect(history.records.map((r) => r.peerKey), ['a', 'b']);
    expect(history.records.map((r) => r.peerName), ['same name', 'same name']);
    expect(history.matchedObservations, 2);
    expect(history.unmatchedObservations, 3);
  });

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
    expect(controller.phase, ClubActivityPhase.active);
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
    expect(controller.confirmedCount, 1);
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

    // A lost signal can become confirmed again, but the same participation
    // token must not trigger another full-screen success during this activity.
    var replayCount = 0;
    void countConfirmation() => replayCount++;
    ClubProximityController.confirmations.addListener(countConfirmation);
    now = now.add(const Duration(seconds: 10));
    ble.signals.add(peer);
    await tester.pump();
    now = now.add(const Duration(seconds: 5));
    ble.signals.add(peer);
    await tester.pump();
    now = now.add(const Duration(seconds: 5));
    ble.signals.add(peer);
    await tester.pump();
    expect(controller.confirmedCount, 1);
    expect(replayCount, 0);
    ClubProximityController.confirmations.removeListener(countConfirmation);
    // Stop persists the completed observations and awaits stream cancellation.
    // Let those futures finish outside the widget test's fake clock.
    await tester.runAsync(controller.stop);
    expect(controller.phase, ClubActivityPhase.idle);
    controller.releaseView();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await ble.signals.close();
    await ble.statuses.close();
    AuthService.currentUser = null;
  });

  testWidgets(
    'resume entry follows radio owner without exposing other clubs or accounts',
    (tester) async {
      AuthService.currentUser = {'id': 'resume-entry-test'};
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final api = TestApi(23);
      final ble = TestBle();
      final controller = ClubProximityController.acquire(
        api,
        clubName: 'RALLY 동호회',
        ble: ble,
        openStore: () async => MemoryStore(),
      );
      ClubProximityController? opened;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                ClubProximityEntry(
                  api: api,
                  onlyRunning: true,
                  onOpen: () {},
                  title: '동호회 활동',
                ),
                ClubProximityEntry(
                  api: TestApi(24),
                  onlyRunning: true,
                  onOpen: () {},
                  title: '다른 동호회',
                ),
                ClubActivityResumeBanner(
                  transport: api.transport,
                  onOpen: (owner) => opened = owner,
                ),
                ClubActivityResumeBanner(
                  transport: const GroupClient(
                    baseUrl: 'http://elsewhere.invalid/api',
                  ),
                  onOpen: (_) {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('동호회 활동'), findsNothing);
      await controller.start();
      await tester.pump();
      expect(find.text('동호회 활동'), findsOneWidget);
      expect(find.text('다른 동호회'), findsNothing);
      expect(find.text('RALLY 동호회'), findsOneWidget);
      expect(find.text('활동 경과'), findsNWidgets(2));
      await tester.tap(find.text('RALLY 동호회'));
      expect(opened, same(controller));
      expect(controller.claimCelebration(), isTrue);
      expect(controller.claimCelebration(), isFalse);
      AuthService.currentUser = {'id': 'different-account'};
      expect(ClubProximityController.ownerForTransport(api.transport), isNull);
      AuthService.currentUser = {'id': 'resume-entry-test'};
      await tester.runAsync(controller.stop);
      await tester.pump();
      expect(find.text('동호회 활동'), findsNothing);
      expect(find.text('RALLY 동호회'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.releaseView();
      await tester.pump();
      await ble.signals.close();
      await ble.statuses.close();
      AuthService.currentUser = null;
    },
  );

  testWidgets(
    'activity screen keeps start and stop visible on a narrow device',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      AuthService.currentUser = {'id': 'activity-screen-test'};
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final api = TestApi(25);
      final ble = TestBle();
      final controller = ClubProximityController.acquire(
        api,
        ble: ble,
        openStore: () async => MemoryStore(),
      );
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: const TextScaler.linear(1.3),
            ),
            child: child!,
          ),
          home: ClubProximityScreen(api: api, clubName: '테스트 동호회'),
        ),
      );
      await tester.pump();
      expect(find.text('동의하고 활동 시작'), findsOneWidget);
      await tester.tap(find.text('동의하고 활동 시작'));
      await tester.pump();
      expect(controller.phase, ClubActivityPhase.active);
      expect(find.text('활동 종료'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('활동 종료'));
      await waitForTransition(
        tester,
        () => controller.phase == ClubActivityPhase.idle,
      );
      expect(controller.phase, ClubActivityPhase.idle);
      expect(find.text('동의하고 활동 시작'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.releaseView();
      await tester.pump();
      await ble.signals.close();
      await ble.statuses.close();
      AuthService.currentUser = null;
    },
  );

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
    await tester.runAsync(a.stop);
    expect(a.active, isFalse);
    expect(a.cleanupPending, isTrue);
    expect(a.canStart, isFalse);
    expect(b.canStart, isFalse);
    expect(ClubProximityController.isParticipating(api), isTrue);
    expect(
      ClubProximityController.phaseFor(api),
      ClubActivityPhase.cleanupRequired,
    );
    expect(ClubProximityController.isActiveFor(api), isFalse);
    ble.failStop = false;
    await tester.runAsync(a.stop);
    expect(a.cleanupPending, isFalse);
    expect(b.canStart, isTrue);
    a.releaseView();
    b.releaseView();
    await tester.pump();
    await ble.signals.close();
    await ble.statuses.close();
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
      await waitForTransition(tester, () => a.phase == ClubActivityPhase.idle);
      expect(a.active, isFalse);
      expect(a.endReason, ClubActivityEndReason.background);
      expect(ble.stops, 1);
      expect(api.stops, 1);
      expect(ClubProximityController.isParticipating(api), isFalse);
      reopened.releaseView();
      b.releaseView();
      await tester.pump();
      await ble.signals.close();
      await otherBle.signals.close();
      await ble.statuses.close();
      await otherBle.statuses.close();
      AuthService.currentUser = null;
    },
  );

  testWidgets(
    'blocked permission and disabled Bluetooth issue no server lease',
    (tester) async {
      AuthService.currentUser = {'id': 'preflight-test'};
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final api = TestApi(10);
      final ble = TestBle()..readiness = ClubBleReadiness.permissionBlocked;
      final a = ClubProximityController.acquire(
        api,
        ble: ble,
        openStore: () async => MemoryStore(),
      );
      await tester.pump();
      expect(a.canStart, isFalse);
      await a.start();
      expect(api.starts, 0);
      ble.readiness = ClubBleReadiness.bluetoothOff;
      await a.refreshReadiness();
      expect(a.readiness, ClubBleReadiness.bluetoothOff);
      expect(a.canStart, isFalse);
      ble.readiness = ClubBleReadiness.permissionRequired;
      await a.refreshReadiness();
      await a.start(); // user declines the requested permission
      expect(api.starts, 0);
      ble.readiness = ClubBleReadiness.ready;
      await a.refreshReadiness();
      await waitForTransition(tester, () => a.canStart);
      await a.start();
      expect(a.active, isTrue);
      ble.readiness = ClubBleReadiness.bluetoothOff;
      ble.statuses.add(ble.readiness);
      await waitForTransition(tester, () => a.phase == ClubActivityPhase.idle);
      expect(a.active, isFalse);
      expect(a.endReason, ClubActivityEndReason.bluetoothUnavailable);
      a.releaseView();
      await tester.pump();
      await ble.signals.close();
      await ble.statuses.close();
      AuthService.currentUser = null;
    },
  );

  testWidgets(
    'activity never becomes active while BLE start is pending or interrupted',
    (tester) async {
      AuthService.currentUser = {'id': 'start-race-test'};
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final ble = TestBle()..advertisingGate = Completer<void>();
      final api = TestApi(11);
      final a = ClubProximityController.acquire(
        api,
        ble: ble,
        openStore: () async => MemoryStore(),
      );
      await tester.pump();
      final starting = a.start();
      await tester.pump();
      expect(a.phase, ClubActivityPhase.starting);
      expect(a.active, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      ble.advertisingGate!.complete();
      await waitForTransition(tester, () => a.phase == ClubActivityPhase.idle);
      await starting;
      expect(a.active, isFalse);
      expect(a.endReason, ClubActivityEndReason.startInterrupted);
      expect(ble.stops, 1);
      expect(api.stops, 1);
      a.releaseView();
      await tester.pump();
      await ble.signals.close();
      await ble.statuses.close();
      AuthService.currentUser = null;
    },
  );

  testWidgets(
    'history distinguishes observations, removes cached data on membership loss',
    (tester) async {
      AuthService.currentUser = {'id': 'history-auth-test'};
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final api = TestApi(12)
        ..result = const ClubProximityDayHistory(
          [
            ClubProximityActivity(
              1,
              'peer-key',
              'member nickname',
              1000,
              20000,
            ),
          ],
          1,
          2,
        );
      final ble = TestBle();
      final a = ClubProximityController.acquire(
        api,
        ble: ble,
        openStore: () async => MemoryStore(),
      );
      await tester.pump();
      expect(a.history.single.peerName, 'member nickname');
      expect(a.matchedObservations, 1);
      expect(a.unmatchedObservations, 2);
      await a.start();
      api.failPeer = true;
      ble.signals.add(const ClubBleObservation('2222222222222222', -55));
      await tester.pump();
      expect(a.connectionError, isNotNull);
      expect(a.active, isTrue);
      api.denyHistory = true;
      await tester.runAsync(a.refreshHistory);
      await waitForTransition(tester, () => a.phase == ClubActivityPhase.idle);
      expect(a.history, isEmpty);
      expect(a.matchedObservations, isNull);
      expect(a.accessDenied, isTrue);
      expect(a.active, isFalse);
      expect(a.canStart, isFalse);
      expect(a.endReason, ClubActivityEndReason.authorizationLost);
      api.denyHistory = false;
      await a.refreshHistory();
      expect(a.accessDenied, isFalse);
      a.releaseView();
      await tester.pump();
      await ble.signals.close();
      await ble.statuses.close();
      AuthService.currentUser = null;
    },
  );

  // 두 번째로 종료하는 휴대전화는 상대의 신호가 이미 끊긴 상태입니다.
  for (final frozen in [false, true]) {
    testWidgets(
      frozen
          ? 'a radio that never confirms the stop cannot hold back the record'
          : 'the last phone to stop still ends and sends its observation',
      (tester) async {
        AuthService.currentUser = {'id': 'proximity-last-stop-$frozen'};
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        final api = _RecordingApi(frozen ? 12 : 11);
        final ble = _RawBle(frozen: frozen);
        var now = DateTime.now().subtract(const Duration(seconds: 40));
        final controller = ClubProximityController.acquire(
          api,
          ble: ble,
          openStore: () async => MemoryStore(),
          trackerNow: () => now,
        );
        await tester.pump();
        await controller.start();
        for (var i = 0; i < 8; i++) {
          ble.send('2222222222222222');
          await tester.pump();
          now = now.add(const Duration(seconds: 5));
        }
        expect(controller.confirmedCount, 1);

        final stopping = controller.stop();
        expect(controller.phase, ClubActivityPhase.stopping);
        if (frozen) await tester.pump(const Duration(seconds: 6));
        await tester.runAsync(
          () => stopping.timeout(const Duration(seconds: 2)),
        );
        expect(api.stops, 1);
        expect(api.observed.single.participantId, '2222222222222222');
        expect(
          api.observed.single.endedAt.difference(api.observed.single.startedAt),
          greaterThanOrEqualTo(const Duration(seconds: 10)),
        );
        expect(controller.pending, 0);
        expect(
          controller.phase,
          frozen ? ClubActivityPhase.cleanupRequired : ClubActivityPhase.idle,
        );
        if (frozen) {
          ble.gate.complete();
          await tester.runAsync(controller.stop);
          expect(controller.phase, ClubActivityPhase.idle);
        }
        controller.releaseView();
        await tester.pump();
        AuthService.currentUser = null;
      },
    );
  }
}
