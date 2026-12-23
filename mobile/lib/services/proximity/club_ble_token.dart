import 'dart:typed_data';

/// 5차 실습: 회원 정보 대신 서버가 발급한 8바이트 임시 토큰만 송수신한다.
class ClubBleToken {
  static const version = 1;
  static const payloadLength = 9;
  static final _format = RegExp(r'^[0-9a-f]{16}$');

  static bool isValid(String token) => _format.hasMatch(token);

  static Uint8List encode(String token) {
    if (!isValid(token)) throw const FormatException('잘못된 근접 토큰');
    final payload = Uint8List(payloadLength);
    payload[0] = version;
    for (var i = 0; i < 8; i++) {
      payload[i + 1] = int.parse(token.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return payload;
  }

  static String? decode(Uint8List? payload) {
    if (payload == null ||
        payload.length != payloadLength ||
        payload[0] != version) {
      return null;
    }
    return payload
        .skip(1)
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
  }
}
