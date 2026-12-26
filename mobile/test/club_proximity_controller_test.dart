import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rally_mobile/screens/club_proximity_celebration.dart';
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
import 'package:rally_mobile/services/proximity/club_proximity_mock.dart';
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
  TestApi() : super(const GroupClient(baseUrl: 'http://test.invalid/api'));
  int starts = 0, stops = 0;

  /// The account's setting on the server, and every change sent to it.
  bool on = false, offline = false;
  final changes = <bool>[];

  /// Set when another phone or the server ended this phone's token.
  bool refuseToken = false;
  Duration leaseTime = const Duration(hours: 2);

  @override
  Future<bool> enabled() async {
    if (offline) throw const GroupRequestException('network');
    return on;
  }

  @override
  Future<void> setEnabled(bool value) async {
    if (offline) throw const GroupRequestException('network');
    changes.add(value);
    on = value;
  }

  bool denyHistory = false, failPeer = false;

  /// Who the server says a participation token belongs to.
  final members = <String, ClubPeer>{};
  ClubProximityDayHistory result = const ClubProximityDayHistory([], 0, 0);
  @override
  Future<ClubProximityLease> start() async {
    if (offline) throw const GroupRequestException('network');
    if (!on) throw const GroupRequestException('off', statusCode: 409);
    starts++;
    final now = DateTime.now().millisecondsSinceEpoch;
    return ClubProximityLease(
      '1111111111111111',
      now,
      now + leaseTime.inMilliseconds,
    );
  }

  @override
  Future<void> stop(String token) async {
    stops++;
  }

  @override
  Future<void> requireActive(String token) async {
    if (refuseToken) throw const GroupRequestException('end', statusCode: 409);
  }

  @override
  Future<ClubPeerEligibility> checkPeer(
    String ownToken,
    String peerToken,
  ) async {
    if (failPeer) throw const GroupRequestException('network');
    return ClubPeerEligibility(
      true,
      DateTime.now().millisecondsSinceEpoch + 20000,
      members[peerToken],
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
          expect(request.url.path, '/api/groups/proximity/history/summary');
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
    final api = TestApi();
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
        builder: (_, child) => ProximityCelebrationLayer(child: child!),
        home: const Scaffold(body: Text('activity')),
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
    expect(find.text('RALLY 회원을 만났어요'), findsNothing);
    now = now.add(const Duration(seconds: 5));
    ble.signals.add(peer);
    await tester.pump();
    expect(find.text('RALLY 회원을 만났어요'), findsNothing);
    now = now.add(const Duration(seconds: 5));
    ble.signals.add(peer);
    await tester.pump();
    expect(controller.confirmedCount, 1);
    await tester.pump();
    expect(find.text('RALLY 회원을 만났어요'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 3300));
    expect(find.text('RALLY 회원을 만났어요'), findsNothing);

    // Repeated packets from the same confirmed peer do not replay feedback.
    now = now.add(const Duration(seconds: 1));
    ble.signals.add(peer);
    await tester.pump();
    expect(find.text('RALLY 회원을 만났어요'), findsNothing);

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

  testWidgets('the running banner follows the signed-in account and server', (
    tester,
  ) async {
    AuthService.currentUser = {'id': 'resume-entry-test'};
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final api = TestApi();
    final ble = TestBle();
    final controller = ClubProximityController.acquire(
      api,
      ble: ble,
      openStore: () async => MemoryStore(),
    );
    ClubProximityController? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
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
    expect(find.text('함께 운동하기'), findsNothing);
    await controller.start();
    await tester.pump();
    expect(find.text('함께 운동하기'), findsOneWidget);
    expect(find.text('활동 경과'), findsOneWidget);
    // Turned on and off in the header only.
    expect(find.byType(Switch), findsNothing);
    await tester.tap(find.text('함께 운동하기'));
    expect(opened, same(controller));
    AuthService.currentUser = {'id': 'different-account'};
    expect(ClubProximityController.ownerForTransport(api.transport), isNull);
    AuthService.currentUser = {'id': 'resume-entry-test'};
    await tester.runAsync(controller.stop);
    await tester.pump();
    expect(find.text('함께 운동하기'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.releaseView();
    await tester.pump();
    await ble.signals.close();
    await ble.statuses.close();
    AuthService.currentUser = null;
  });

  testWidgets(
    'activity screen keeps start and stop visible on a narrow device',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      AuthService.currentUser = {'id': 'activity-screen-test'};
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final api = TestApi();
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
          home: ClubProximityScreen(api: api),
        ),
      );
      await tester.pump();
      expect(find.text('동의하고 켜기'), findsOneWidget);
      await tester.tap(find.text('동의하고 켜기'));
      await tester.pump();
      expect(controller.phase, ClubActivityPhase.active);
      expect(find.text('함께 운동하기 끄기'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('함께 운동하기 끄기'));
      await waitForTransition(
        tester,
        () => controller.phase == ClubActivityPhase.idle,
      );
      expect(controller.phase, ClubActivityPhase.idle);
      expect(find.text('동의하고 켜기'), findsOneWidget);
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
    final api = TestApi();
    final store = MemoryStore();
    final a = ClubProximityController.acquire(
      api,
      ble: ble,
      openStore: () async => store,
    );
    await tester.pump();
    await a.start();
    ble.failStop = true;
    await tester.runAsync(a.stop);
    expect(a.active, isFalse);
    expect(a.cleanupPending, isTrue);
    expect(a.canStart, isFalse);
    expect(ClubProximityController.isParticipating(api), isTrue);
    expect(
      ClubProximityController.phaseFor(api),
      ClubActivityPhase.cleanupRequired,
    );
    expect(ClubProximityController.isActiveFor(api), isFalse);
    ble.failStop = false;
    await tester.runAsync(a.stop);
    expect(a.cleanupPending, isFalse);
    await waitForTransition(tester, () => a.canStart);
    a.releaseView();
    await tester.pump();
    await ble.signals.close();
    await ble.statuses.close();
    AuthService.currentUser = null;
  });

  testWidgets('activity survives route detach and pauses in the background', (
    tester,
  ) async {
    AuthService.currentUser = {'id': 'proximity-test'};
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final api = TestApi();
    final ble = TestBle();
    final store = MemoryStore();
    final a = ClubProximityController.acquire(
      api,
      ble: ble,
      openStore: () async => store,
    );
    await tester.pump();
    await waitForTransition(tester, () => a.canStart);
    await a.start();
    expect(a.active, isTrue);
    expect(ble.starts, 1);
    a.releaseView();
    await tester.pump();
    expect(ClubProximityController.isParticipating(api), isTrue);
    expect(ble.stops, 0);
    final reopened = ClubProximityController.acquire(api);
    expect(identical(a, reopened), isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await waitForTransition(tester, () => a.phase == ClubActivityPhase.paused);
    expect(a.active, isFalse);
    expect(a.endReason, ClubActivityEndReason.background);
    expect(ble.stops, 1);
    expect(api.stops, 1);
    expect(ClubProximityController.isParticipating(api), isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await waitForTransition(tester, () => a.active);
    expect(api.starts, 2);
    expect(api.changes, [true], reason: 'an interruption is not a choice');
    await tester.runAsync(a.stop);
    expect(ClubProximityController.isParticipating(api), isFalse);
    expect(a.phase, ClubActivityPhase.idle);
    reopened.releaseView();
    await tester.pump();
    await ble.signals.close();
    await ble.statuses.close();
    AuthService.currentUser = null;
  });

  testWidgets(
    'blocked permission and disabled Bluetooth issue no server lease',
    (tester) async {
      AuthService.currentUser = {'id': 'preflight-test'};
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final api = TestApi();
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
      expect(a.canStart, isTrue, reason: 'the setting can wait for Bluetooth');
      ble.readiness = ClubBleReadiness.permissionRequired;
      await a.refreshReadiness();
      await a.start(); // user declines the requested permission
      expect(api.starts, 0);
      expect(api.changes, isEmpty);
      ble.readiness = ClubBleReadiness.ready;
      await a.refreshReadiness();
      await waitForTransition(tester, () => a.canStart);
      await a.start();
      expect(a.active, isTrue);
      ble.readiness = ClubBleReadiness.bluetoothOff;
      ble.statuses.add(ble.readiness);
      await waitForTransition(
        tester,
        () => a.phase == ClubActivityPhase.paused,
      );
      expect(a.active, isFalse);
      expect(a.endReason, ClubActivityEndReason.bluetoothUnavailable);
      // Turned off while waiting: Bluetooth coming back must not restart it.
      await a.stop();
      expect(a.phase, ClubActivityPhase.idle);
      expect(a.endReason, ClubActivityEndReason.manual);
      final starts = api.starts;
      ble.readiness = ClubBleReadiness.ready;
      ble.statuses.add(ble.readiness);
      await tester.pump(const Duration(seconds: 2));
      expect(api.starts, starts);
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
      final api = TestApi();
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
      // The interrupted attempt is undone, then a new one continues by itself.
      await waitForTransition(tester, () => a.active);
      await starting;
      expect(ble.starts, 2);
      expect(ble.stops, 1);
      expect(api.stops, 1);
      await tester.runAsync(a.stop);
      expect(a.phase, ClubActivityPhase.idle);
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
      final api = TestApi()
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

  Future<ClubProximityController> enable(
    WidgetTester tester,
    ClubProximityApi api, {
    required TestBle ble,
    required Future<ClubOutboxStore> Function() openStore,
    required DateTime Function() trackerNow,
  }) async {
    final starting = ClubProximityController.enable(
      api,
      ble: ble,
      openStore: openStore,
      trackerNow: trackerNow,
    );
    await tester.pump();
    return starting;
  }

  Future<void> confirm(
    WidgetTester tester,
    TestBle ble,
    List<String> tokens,
    void Function(Duration) advance,
  ) async {
    for (var i = 0; i < 4; i++) {
      for (final token in tokens) {
        ble.signals.add(ClubBleObservation(token, -55));
      }
      await tester.pump();
      if (i > 0) advance(const Duration(seconds: 5));
    }
  }

  testWidgets(
    'a member is announced once across a new token, a reconnection and a pause',
    (tester) async {
      AuthService.currentUser = {'id': 'member-dedupe-test'};
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final api = TestApi()
        ..members['2222222222222222'] = const ClubPeer('m1', '하린', days: 3)
        ..members['3333333333333333'] = const ClubPeer('m1', '하린', days: 3)
        ..members['4444444444444444'] = const ClubPeer('m2', '유나');
      final ble = TestBle();
      var now = DateTime(2026, 1, 1);
      final seen = <String?>[];
      void listen() =>
          seen.add(ClubProximityController.confirmations.value?.peer?.name);
      ClubProximityController.confirmations.addListener(listen);
      // Turned on without any proximity screen being open.
      final a = await enable(
        tester,
        api,
        ble: ble,
        openStore: () async => MemoryStore(),
        trackerNow: () => now,
      );
      expect(a.active, isTrue);
      void advance(Duration by) => now = now.add(by);
      await confirm(tester, ble, ['2222222222222222'], advance);
      expect(seen, ['하린']);
      expect(a.recognized.single.near, isTrue);
      expect(a.recognized.single.peer.days, 3);

      // The same phone restarted: old and new token overlap for a moment.
      await confirm(tester, ble, [
        '2222222222222222',
        '3333333333333333',
      ], advance);
      expect(seen, ['하린']);
      expect(a.confirmedCount, 1);
      expect(a.recognized, hasLength(1));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await waitForTransition(
        tester,
        () => a.phase == ClubActivityPhase.paused,
      );
      expect(a.recognized.single.near, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await waitForTransition(tester, () => a.active);
      now = now.add(const Duration(minutes: 1));
      await confirm(tester, ble, [
        '3333333333333333',
        '4444444444444444',
      ], advance);
      expect(seen, ['하린', '유나']);
      expect(a.recognized, hasLength(2));
      expect(
        a.recognized.firstWhere((m) => m.peer.key == 'm1').total,
        lessThan(const Duration(minutes: 1)),
        reason: 'the gap while the signal was lost is not exercise time',
      );

      // Logging out ends it, and nothing of the member stays visible.
      AuthService.currentUser = {'id': 'someone-else'};
      expect(a.recognized, isEmpty);
      await waitForTransition(tester, () {
        if (a.active) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.paused,
          );
        }
        return !a.active && !a.busy;
      });
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 2));
      expect(a.enabled, isFalse);
      ClubProximityController.confirmations.removeListener(listen);
      await tester.pump();
      await ble.signals.close();
      await ble.statuses.close();
      AuthService.currentUser = null;
    },
  );

  testWidgets(
    'the header button asks for consent, then stays on until tapped',
    (tester) async {
      AuthService.currentUser = {'id': 'header-test'};
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final api = TestApi();
      final ble = TestBle()..readiness = ClubBleReadiness.unsupported;
      // Prepared first so that the button uses the test radio.
      final a = ClubProximityController.attach(
        api,
        ble: ble,
        openStore: () async => MemoryStore(),
      );
      var opened = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              actions: [
                ProximityHeaderButton(api: api, onOpen: () => opened++),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      final button = find.byType(ProximityHeaderButton);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.textContaining('Android 12'), findsOneWidget);
      await tester.tap(find.text('상태 보기'));
      expect(opened, 1);

      ble.readiness = ClubBleReadiness.ready;
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('함께 운동하기를 켤까요?'), findsOneWidget);
      await tester.tap(find.text('돌아가기'));
      await tester.pumpAndSettle();
      expect(api.changes, isEmpty);
      expect(find.byIcon(Icons.bluetooth_disabled), findsOneWidget);

      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text('동의하고 켜기'));
      await waitForTransition(tester, () => a.active);
      expect(api.changes, [true]);
      expect(find.byIcon(Icons.bluetooth_searching), findsOneWidget);
      ble.readiness = ClubBleReadiness.bluetoothOff;
      ble.statuses.add(ble.readiness);
      await waitForTransition(
        tester,
        () => a.phase == ClubActivityPhase.paused,
      );
      expect(find.byTooltip('함께 운동하기 켜짐, 잠시 멈춤'), findsOneWidget);
      expect(api.on, isTrue);

      await tester.tap(button);
      await waitForTransition(tester, () => a.phase == ClubActivityPhase.idle);
      expect(api.changes, [true, false]);
      expect(find.byIcon(Icons.bluetooth_disabled), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      a.detach();
      await tester.pump();
      await ble.signals.close();
      await ble.statuses.close();
      AuthService.currentUser = null;
    },
  );

  Future<void> tick(WidgetTester tester, int seconds) async {
    for (var i = 0; i < seconds; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  testWidgets('the saved setting continues after a restart, per account', (
    tester,
  ) async {
    AuthService.currentUser = {'id': 'restore-test'};
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final api = TestApi()
      ..on = true
      ..offline = true;
    final ble = TestBle();
    final a = ClubProximityController.attach(
      api,
      ble: ble,
      openStore: () async => MemoryStore(),
    );
    await tester.pump();
    expect(a.enabled, isFalse);
    // The server was unreachable at first: unknown is not off.
    api.offline = false;
    await tick(tester, 61);
    await waitForTransition(tester, () => a.active);
    expect(api.changes, isEmpty, reason: 'restoring must not write');

    // Another account on this phone starts with its own setting.
    AuthService.currentUser = {'id': 'restore-test-2'};
    final other = TestApi();
    final otherBle = TestBle();
    final b = ClubProximityController.attach(
      other,
      ble: otherBle,
      openStore: () async => MemoryStore(),
    );
    a.detach();
    await tick(tester, 2);
    await waitForTransition(tester, () => !a.active && !a.busy);
    expect(b.enabled, isFalse);
    expect(otherBle.starts, 0);
    expect(api.on, isTrue, reason: 'logging out does not change the setting');
    b.detach();
    await tester.pump();
    for (final radio in [ble, otherBle]) {
      await radio.signals.close();
      await radio.statuses.close();
    }
    AuthService.currentUser = null;
  });

  testWidgets('turning off without a connection survives a restart', (
    tester,
  ) async {
    AuthService.currentUser = {'id': 'off-test'};
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final api = TestApi();
    final store = MemoryStore();
    final ble = TestBle();
    ClubProximityController open() => ClubProximityController.attach(
      api,
      ble: ble,
      openStore: () async => store,
    );
    final a = open();
    await tester.pump();
    await a.refreshReadiness();
    await a.start();
    expect(a.active, isTrue);
    api.offline = true;
    await tester.runAsync(a.stop);
    expect(a.enabled, isFalse);
    expect(a.error, isNotNull);
    expect(api.on, isTrue);
    a.detach();
    await tester.pump();

    final b = open();
    expect(identical(a, b), isFalse);
    api.offline = false;
    await tick(tester, 16);
    expect(b.enabled, isFalse);
    expect(b.active, isFalse);
    expect(api.changes, [true, false]);
    expect(store.data, isEmpty);
    b.detach();
    await tester.pump();
    await ble.signals.close();
    await ble.statuses.close();
    AuthService.currentUser = null;
  });

  testWidgets('turning off while still connecting wins', (tester) async {
    AuthService.currentUser = {'id': 'off-while-starting-test'};
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final api = TestApi()..on = true;
    final ble = TestBle()..advertisingGate = Completer<void>();
    final a = ClubProximityController.attach(
      api,
      ble: ble,
      openStore: () async => MemoryStore(),
    );
    await waitForTransition(tester, () => ble.starts == 1);
    expect(a.phase, ClubActivityPhase.starting);
    final stopping = a.stop();
    await tester.pump();
    ble.advertisingGate!.complete();
    await stopping;
    await waitForTransition(tester, () => a.phase == ClubActivityPhase.idle);
    await tick(tester, 16);
    expect(a.active, isFalse);
    expect(a.endReason, ClubActivityEndReason.manual);
    expect(ble.stops, 1);
    expect(api.starts, 1);
    expect(api.changes, [false]);
    a.detach();
    await tester.pump();
    await ble.signals.close();
    await ble.statuses.close();
    AuthService.currentUser = null;
  });

  testWidgets('another phone takes over or turns off without a tug of war', (
    tester,
  ) async {
    AuthService.currentUser = {'id': 'two-phones-test'};
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final api = TestApi()..on = true;
    final ble = TestBle();
    final a = ClubProximityController.attach(
      api,
      ble: ble,
      openStore: () async => MemoryStore(),
    );
    await waitForTransition(tester, () => a.active);
    api.refuseToken = true;
    await a.checkToken();
    await waitForTransition(tester, () => a.phase == ClubActivityPhase.paused);
    expect(a.endReason, ClubActivityEndReason.replaced);
    await tick(tester, 40);
    expect(api.starts, 1, reason: 'the other phone keeps it');
    api.refuseToken = false;
    await a.continueHere();
    await waitForTransition(tester, () => a.active);
    expect(api.starts, 2);

    // Turned off on the other phone.
    api
      ..refuseToken = true
      ..on = false;
    await a.checkToken();
    await waitForTransition(tester, () => a.phase == ClubActivityPhase.idle);
    expect(a.enabled, isFalse);
    expect(a.endReason, ClubActivityEndReason.disabledElsewhere);
    expect(api.changes, isEmpty);
    a.detach();
    await tester.pump();
    await ble.signals.close();
    await ble.statuses.close();
    AuthService.currentUser = null;
  });

  testWidgets('an expiring token is renewed while the setting stays on', (
    tester,
  ) async {
    AuthService.currentUser = {'id': 'renew-test'};
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final api = TestApi()
      ..on = true
      ..leaseTime = const Duration(seconds: 30);
    final ble = TestBle();
    final a = ClubProximityController.attach(
      api,
      ble: ble,
      openStore: () async => MemoryStore(),
    );
    await waitForTransition(tester, () => a.active);
    api.leaseTime = const Duration(hours: 2);
    await tick(tester, 1);
    await waitForTransition(tester, () => a.phase == ClubActivityPhase.paused);
    expect(a.enabled, isTrue);
    expect(api.stops, 1);
    // A token that ended at once is not replaced in a tight loop.
    await tick(tester, 1);
    expect(api.starts, 1);
    await tick(tester, 15);
    await waitForTransition(tester, () => a.active);
    expect(api.starts, 2);
    expect(api.changes, isEmpty);
    await tester.runAsync(a.stop);
    a.detach();
    await tester.pump();
    await ble.signals.close();
    await ble.statuses.close();
    AuthService.currentUser = null;
  });

  testWidgets(
    'several members at once share one label and never block the screen',
    (tester) async {
      AuthService.currentUser = {'id': 'overlay-test'};
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final api = TestApi();
      for (var i = 2; i <= 6; i++) {
        api.members['$i' * 16] = ClubPeer('m$i', '회원$i', level: 'C');
      }
      final ble = TestBle();
      var now = DateTime(2026, 1, 1);
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          builder: (_, child) => ProximityCelebrationLayer(child: child!),
          home: Scaffold(
            body: SizedBox.expand(
              child: TextButton(
                onPressed: () => taps++,
                child: const Text('다른 화면'),
              ),
            ),
          ),
        ),
      );
      final a = await enable(
        tester,
        api,
        ble: ble,
        openStore: () async => MemoryStore(),
        trackerNow: () => now,
      );
      await confirm(tester, ble, [
        for (var i = 2; i <= 6; i++) '$i' * 16,
      ], (by) => now = now.add(by));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('회원2님 외 4명을 만났어요'), findsOneWidget);
      expect(tester.takeException(), isNull);
      // On the star, on the label and in a corner: the page below gets every tap.
      await tester.tapAt(tester.getCenter(find.text('회원2님 외 4명을 만났어요')));
      await tester.tapAt(const Offset(400, 215));
      await tester.tapAt(const Offset(20, 580));
      expect(taps, 3);
      expect(find.text('다른 화면'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 3300));
      expect(find.textContaining('만났어요'), findsNothing);
      // Times out if the star keeps drawing after it has gone.
      await tester.pumpAndSettle();
      await tester.runAsync(a.stop);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await ble.signals.close();
      await ble.statuses.close();
      AuthService.currentUser = null;
    },
  );

  testWidgets('the fake radio is off by default and never reaches the server', (
    tester,
  ) async {
    expect(clubProximityMock, isFalse);
    AuthService.currentUser = {'id': 'mock-test'};
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final requests = <String>[];
    final api = MockClubApi(
      ClubProximityApi(
        GroupClient(
          baseUrl: 'http://test.invalid/api',
          client: MockClient((request) async {
            requests.add(request.method);
            return http.Response('{}', 500);
          }),
        ),
      ),
    );
    final ble = TestBle();
    var now = DateTime(2026, 1, 1);
    final events = <ClubProximityConfirmation?>[];
    void listen() => events.add(ClubProximityController.confirmations.value);
    ClubProximityController.confirmations.addListener(listen);
    final a = await enable(
      tester,
      api,
      ble: ble,
      openStore: MemoryClubOutboxStore.open,
      trackerNow: () => now,
    );
    expect(a.mock, isTrue);
    for (var second = 0; second < 80; second++) {
      MockClubBle.signalsAt(second).forEach(ble.signals.add);
      await tester.pump();
      now = now.add(const Duration(seconds: 1));
    }
    // Returned with another token, passed by, or stayed far away: no new name.
    expect(events.map((e) => e?.peer?.name), [
      '모의 회원 1',
      '모의 회원 2',
      '모의 회원 3',
      '모의 회원 4',
    ]);
    expect(events.every((e) => e!.mock), isTrue);
    await tester.runAsync(a.stop);
    expect(requests.toSet().difference({'GET'}), isEmpty);
    ClubProximityController.confirmations.removeListener(listen);
    await tester.pump();
    await ble.signals.close();
    await ble.statuses.close();
    AuthService.currentUser = null;
  });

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
        final api = _RecordingApi();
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
