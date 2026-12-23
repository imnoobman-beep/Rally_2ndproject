import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rally_mobile/services/proximity/ble_identity.dart';

void main() {
  final a = BleIdentity.fromId(101)!;
  final b = BleIdentity.fromId(102)!;

  test('두 참가자를 고정된 3바이트로 인코딩한다', () {
    expect(a.encode(), [1, 0, 101]);
    expect(b.encode(), [1, 0, 102]);
  });

  test('인코딩한 데이터를 원래 참가자로 복원한다', () {
    for (final participant in BleIdentity.participants) {
      expect(BleIdentity.decode(participant.encode()), same(participant));
    }
  });

  test('누락되거나 길이가 다른 데이터는 무시한다', () {
    expect(BleIdentity.decode(null), isNull);
    expect(BleIdentity.decode(Uint8List(0)), isNull);
    expect(BleIdentity.decode(Uint8List.fromList([1, 101])), isNull);
    expect(BleIdentity.decode(Uint8List.fromList([1, 0, 101, 0])), isNull);
  });

  test('다른 버전이나 실습 참가자 목록에 없는 번호를 무시한다', () {
    expect(BleIdentity.decode(Uint8List.fromList([2, 0, 101])), isNull);
    expect(BleIdentity.decode(Uint8List.fromList([1, 0, 103])), isNull);
    expect(BleIdentity.decode(Uint8List.fromList([1, 0, 0])), isNull);
    expect(BleIdentity.decode(Uint8List.fromList([1, 101, 0])), isNull);
  });

  test('자신의 광고는 제외하고 상대 참가자만 반환한다', () {
    expect(BleIdentity.decodePeer(a.encode(), local: a), isNull);
    expect(BleIdentity.decodePeer(b.encode(), local: b), isNull);
    expect(BleIdentity.decodePeer(b.encode(), local: a), same(b));
    expect(BleIdentity.decodePeer(a.encode(), local: b), same(a));
  });

  test('payload를 더 큰 버퍼의 일부로 받은 경우에도 정확히 복원한다', () {
    final raw = Uint8List.fromList([9, 1, 0, 102, 9]);
    final view = Uint8List.sublistView(raw, 1, 4);
    expect(BleIdentity.decode(view), same(b));
  });
}
