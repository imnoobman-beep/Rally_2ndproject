import 'dart:async';

import 'package:flutter/foundation.dart';

import 'ble_service.dart';
import 'club_proximity_api.dart';
import 'club_proximity_outbox.dart';
import 'proximity_session.dart';

/// 개발용 모의 인식. 블루투스와 두 번째 기기 없이 화면과 애니메이션을 확인합니다.
/// `flutter run --dart-define=RALLY_MOCK_BLE=true`로만 켜지며 출시 빌드에서는 항상 꺼집니다.
/// 신호, 참여 토큰, 상대 회원이 모두 가짜이고 서버와 기기에 아무 기록도 남기지 않습니다.
const clubProximityMock =
    !kReleaseMode && bool.fromEnvironment('RALLY_MOCK_BLE');

/// 신호가 다시 잡히는 회원, 앱을 다시 켜 토큰이 바뀐 회원, 여러 명이 한꺼번에 인식되는 경우를 만듭니다.
class MockClubBle extends BleService {
  static const _again = 'aaaaaaaaaaaaaaa1', _restarted = 'aaaaaaaaaaaaaaa2';

  static List<ClubBleObservation> signalsAt(int second) => [
    // 1번: 40초에 끊겼다가 60초에 같은 사람이 다시 나타난다.
    if (second < 40) const ClubBleObservation(_again, -55),
    if (second >= 60) const ClubBleObservation(_restarted, -58),
    // 2~4번: 동시에 인식된다.
    if (second >= 15) ...const [
      ClubBleObservation('bbbbbbbbbbbbbbb1', -60),
      ClubBleObservation('ccccccccccccccc1', -62),
      ClubBleObservation('ddddddddddddddd1', -64),
    ],
    // 멀리 있어 후보도 되지 않는다.
    const ClubBleObservation('eeeeeeeeeeeeeee1', -90),
    // 잠깐 스쳐 후보에서 끝난다.
    if (second >= 20 && second < 26)
      const ClubBleObservation('fffffffffffffff1', -65),
  ];

  @override
  Future<ClubBleReadiness> clubReadiness({
    bool requestPermission = false,
  }) async => ClubBleReadiness.ready;

  @override
  Stream<ClubBleReadiness> get clubReadinessChanges => const Stream.empty();

  @override
  Future<bool> openClubSettings(ClubBleReadiness readiness) async => false;

  @override
  Future<void> startClubAdvertising(String token) async {}

  @override
  Future<void> stopAdvertising() async {}

  @override
  Stream<ClubBleObservation> scanClub(String ownToken) => Stream.periodic(
    const Duration(seconds: 1),
    signalsAt,
  ).expand((signals) => signals);
}

/// 참여와 상대 확인은 이 기기 안에서만 답하고, 지난 이력은 서버의 실제 기록을 읽습니다.
class MockClubApi extends ClubProximityApi {
  MockClubApi(ClubProximityApi real) : super(real.transport);

  /// 앱을 다시 시작하기 전까지만 기억합니다. 실제 계정 설정은 바꾸지 않습니다.
  static bool _on = false;

  @override
  Future<bool> enabled() async => _on;

  @override
  Future<void> setEnabled(bool value) async => _on = value;

  static const _peers = {
    'a': ClubPeer('mock-1', '모의 회원 1', level: '지역 C · 구력 3년', days: 4),
    'b': ClubPeer('mock-2', '모의 회원 2', level: '지역 B'),
    'c': ClubPeer('mock-3', '모의 회원 3', days: 1),
    'd': ClubPeer('mock-4', '모의 회원 4', level: '전국 D', days: 12),
    'f': ClubPeer('mock-5', '모의 회원 5'),
  };

  @override
  Future<ClubProximityLease> start() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    return ClubProximityLease('0123456789abcdef', now, now + 7200000);
  }

  @override
  Future<void> stop(String ownToken) async {}

  @override
  Future<void> requireActive(String ownToken) async {}

  @override
  Future<ClubPeerEligibility> checkPeer(
    String ownToken,
    String peerToken,
  ) async {
    final peer = _peers[peerToken[0]];
    return ClubPeerEligibility(
      peer != null,
      DateTime.now().millisecondsSinceEpoch + 20000,
      peer,
    );
  }

  @override
  Future<ClubObservationResult> observe(
    String ownToken,
    ProximitySession<String> session,
  ) async => const ClubObservationResult(0, false);
}

class MemoryClubOutboxStore implements ClubOutboxStore {
  final _data = <String, String>{};
  static Future<ClubOutboxStore> open() async => MemoryClubOutboxStore();

  @override
  Future<Map<String, String>> readAll() async => Map.of(_data);
  @override
  Future<void> put(String key, String value) async => _data[key] = value;
  @override
  Future<void> remove(String key) async => _data.remove(key);
}
