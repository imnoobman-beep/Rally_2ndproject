import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rally_mobile/services/proximity/ble_identity.dart';
import 'package:rally_mobile/services/proximity/ble_service.dart';
import 'package:rally_mobile/services/proximity/club_ble_token.dart';
import 'package:rally_mobile/services/proximity/proximity_tracker.dart';

void main() {
  final local = BleIdentity.fromId(101)!;
  final peer = BleIdentity.fromId(102)!;
  final serviceUuid = Uuid.parse(BleService.serviceUuid);
  final otherUuid = Uuid.parse('00000000-0000-0000-0000-000000000001');

  DiscoveredDevice device(
    String deviceId,
    Map<Uuid, Uint8List> data, {
    int rssi = -60,
  }) => DiscoveredDevice(
    id: deviceId,
    name: '',
    serviceData: data,
    manufacturerData: Uint8List(0),
    serviceUuids: const [],
    rssi: rssi,
  );

  test('서비스 데이터 UUID와 참가자 정보가 일치할 때만 관측값을 생성한다', () {
    final result = BleService.parseObservation(
      device('A', {serviceUuid: peer.encode()}, rssi: -68),
      local: local,
    );
    expect(result?.peer, same(peer));
    expect(result?.rssi, -68);

    expect(
      BleService.parseObservation(
        device('B', {otherUuid: peer.encode()}),
        local: local,
      ),
      isNull,
    );
    expect(BleService.parseObservation(device('B', {}), local: local), isNull);
  });

  test('자신과 잘못된 식별 데이터는 근접 판정에 전달하지 않는다', () {
    for (final payload in [
      local.encode(),
      Uint8List.fromList([1, 0, 103]),
      Uint8List.fromList([2, 0, 102]),
      Uint8List.fromList([1, 102]),
    ]) {
      expect(
        BleService.parseObservation(
          device('A', {serviceUuid: payload}),
          local: local,
        ),
        isNull,
      );
    }
  });

  test('기기 주소가 바뀌어도 동일 참가자의 근접 활동으로 처리한다', () {
    var now = DateTime.utc(2026, 1, 1);
    final tracker = ProximityTracker<int>(now: () => now);

    ProximityState? observe(String address, int elapsed) {
      now = now.add(Duration(seconds: elapsed));
      final observation = BleService.parseObservation(
        device(address, {serviceUuid: peer.encode()}),
        local: local,
      )!;
      return tracker.observe(observation.peer.participantId, observation.rssi);
    }

    expect(observe('73:C9:1E:BC:53:EC', 0), ProximityState.candidate);
    expect(observe('73:C9:1E:BC:53:EC', 4), isNull);
    expect(observe('6A:E3:1F:D0:70:88', 4), isNull);
    expect(observe('6A:E3:1F:D0:70:88', 2), ProximityState.confirmed);
    expect(tracker.activeParticipants, {102: ProximityState.confirmed});

    tracker.finishAll();
    expect(tracker.sessions.single.participantId, 102);
    expect(tracker.sessions.single.duration.inSeconds, 10);
  });

  test('다른 회원의 신호가 더 오지 않아도 동호회 탐색을 바로 중지한다', () async {
    final devices = StreamController<DiscoveredDevice>();
    final received = <String>[];
    final subscription = BleService.clubObservations(
      devices.stream,
      '1111111111111111',
    ).listen((signal) => received.add(signal.token));
    final clubUuid = Uuid.parse(BleService.clubServiceUuid);
    for (final token in ['2222222222222222', '1111111111111111']) {
      devices.add(device(token, {clubUuid: ClubBleToken.encode(token)}));
    }
    devices.add(device('other', {}));
    await pumpEventQueue();
    expect(received, ['2222222222222222']);
    await subscription.cancel().timeout(const Duration(seconds: 1));
    expect(devices.hasListener, isFalse);
  });
}
