import 'dart:typed_data';

/// 실제 회원 계정 대신 사용하는 실습 참가자 데이터.
class BleIdentity {
  static const int protocolVersion = 1;
  static const int payloadLength = 3;

  static const participants = [
    BleIdentity._(101, '참가자 A'),
    BleIdentity._(102, '참가자 B'),
  ];

  final int participantId;
  final String displayName;

  const BleIdentity._(this.participantId, this.displayName);

  static BleIdentity? fromId(int participantId) {
    for (final participant in participants) {
      if (participant.participantId == participantId) return participant;
    }
    return null;
  }

  // 1바이트 버전 + 2바이트 참가자 ID (큰 자리부터 전송).
  Uint8List encode() {
    final data = ByteData(payloadLength);
    data.setUint8(0, protocolVersion);
    data.setUint16(1, participantId, Endian.big);
    return data.buffer.asUint8List();
  }

  // 길이, 버전, 참가자 목록을 검증하고 바이트를 참가자로 복원한다.
  static BleIdentity? decode(Uint8List? payload) {
    if (payload == null || payload.length != payloadLength) return null;

    final data = ByteData.sublistView(payload);
    if (data.getUint8(0) != protocolVersion) return null;

    final participantId = data.getUint16(1, Endian.big);
    return fromId(participantId);
  }

  static BleIdentity? decodePeer(
    Uint8List? payload, {
    required BleIdentity local,
  }) {
    final peer = decode(payload);
    if (peer == null || peer.participantId == local.participantId) return null;
    return peer;
  }
}
